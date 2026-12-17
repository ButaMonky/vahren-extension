# Reader と FFmpeg を一つの作業スレッドへ閉じ込める独立部品。製品画面には未接続。
extends RefCounted

const VideoReader := preload("cutscene_video_frame_reader.gd")
const MAX_MEDIA_US := 1000000000000000
const MAX_I64 := 0x7fffffffffffffff
const US_PER_SECOND := 1000000
const MAX_SEEK_FRAMES := 120
const MAX_SEEK_BYTES := 536870912
const MAX_SEEK_USEC := 3000000
const PIPE_IDLE_USEC := 350

var _lock := Mutex.new()
var _wake := Semaphore.new()
var _thread := Thread.new()
var _wake_pending := false
var _closing := false
var _serial := 0
var _request: Dictionary = {}
var _ready: Array[Dictionary] = []
var _lease := 0
var _lease_bytes := 0
var _lease_serial := 0
var _lease_counter := 0
var _view: Dictionary = {}


# UI相当の呼出し元はこのインスタンスを回収完了まで保持する。
func start() -> Error:
	if _closing:
		return ERR_UNAVAILABLE
	return ERR_ALREADY_IN_USE if _thread.is_started() else _thread.start(_work)


func request_mp4(source: String, executable: String, size: Vector2i, start_seconds: float) -> int:
	return _submit({"kind": &"mp4", "source": source, "executable": executable, "size": size,
		"start_seconds": start_seconds})


func request_alpha(source: String, executable: String, size: Vector2i, container_start_us: int,
		video_start_us: int, target_media_us: int, preroll_media_us: int, select_still := false) -> int:
	return _submit({"kind": &"alpha", "source": source, "executable": executable, "size": size,
		"container_start": container_start_us, "video_start": video_start_us, "target": target_media_us,
		"preroll": preroll_media_us, "select_still": select_still})


func request_stop() -> int:
	return _submit({})


func _submit(intent: Dictionary) -> int:
	_lock.lock()
	var submitted := 0
	if not _closing and _thread.is_started():
		_serial += 1
		_request = intent
		_ready.clear()
		_view = _initial_view(_serial, &"pending")
		submitted = _serial
		_signal_locked()
	_lock.unlock()
	return submitted


# 返却前の画素は呼出し元が保持できる。返却後は保持・変更しない。
# 透過の max_source_us は元時刻、通常は番号順のみで時刻を推測しない。
func acquire(max_source_us := MAX_MEDIA_US) -> Dictionary:
	_lock.lock()
	var out: Dictionary = {}
	if not _closing and _lease == 0 and not _ready.is_empty():
		var front: Dictionary = _ready.front()
		if front.request_id == _serial and int(front.get("source_us", -1)) <= max_source_us:
			out = _ready.pop_front()
			_lease_counter += 1
			_lease = _lease_counter
			_lease_serial = _serial
			_lease_bytes = out.pixels.size()
			out["lease_id"] = _lease
	_lock.unlock()
	return out


func release(lease_id: int) -> bool:
	_lock.lock()
	var valid := _lease != 0 and _lease == lease_id
	if valid:
		_lease = 0
		_lease_bytes = 0
		_lease_serial = 0
		if _closing and _view.get("state", &"") in [&"closed", &"stop_unconfirmed"]:
			_view["pixel_bytes"] = 0
		_signal_locked()
	_lock.unlock()
	return valid


func status() -> Dictionary:
	_lock.lock()
	var out := _view.duplicate()
	out["ready_frames"] = _ready.size()
	out["lease_request_id"] = _lease_serial
	_lock.unlock()
	return out


# 終了を伝えるだけ。実際に既に終了したスレッドだけ reclaim() で回収する。
func request_close() -> void:
	_lock.lock()
	if not _closing:
		_closing = true
		_request = {}
		_ready.clear()
		_view = _initial_view(_serial, &"closing")
		_signal_locked()
	_lock.unlock()


func reclaim() -> bool:
	if _thread.is_alive():
		return false
	if _thread.is_started():
		_thread.wait_to_finish()
	return true


func _signal_locked() -> void:
	if not _wake_pending:
		_wake_pending = true
		_wake.post()


func _wait_for_change() -> void:
	_wake.wait()
	_lock.lock()
	_wake_pending = false
	_lock.unlock()


func _initial_view(id: int, phase: StringName) -> Dictionary:
	return {"request_id": id, "state": phase, "failure": &"", "open_error": OK,
		"exit_code": -1, "reader_frames": 0, "pixel_bytes": 0, "peak_pixel_bytes": 0}


func _snapshot() -> Dictionary:
	_lock.lock()
	var stamp := {"id": _serial, "request": _request, "outstanding": _ready.size() + int(_lease != 0),
		"closing": _closing}
	_lock.unlock()
	return stamp


func _open(reader: RefCounted, task: Dictionary) -> Error:
	match task.get("kind", &""):
		&"alpha":
			return reader.open_alpha_webm_keyframe(task.source, task.size, task.executable, task.container_start,
				task.video_start, task.target, task.preroll)
		&"mp4":
			return reader.open(task.source, task.start_seconds, task.size, task.executable)
	return OK


@warning_ignore("integer_division")
func _frame_source_us(row: Dictionary, ceil := true) -> int:
	# 整数usの表示上限には切り上げ、再生開始下限の比較には切り捨てを使う。
	# ReaderのNUT検査で pts >= 0、1 <= num, den <= 10^9。巨大なPTS×numを先に作らない。
	var pts: int = row.pts
	var num: int = row.time_base_num
	var den: int = row.time_base_den
	var major := pts / den
	var remainder := (pts % den) * num
	var extra_seconds := remainder / den
	if major > (MAX_I64 / US_PER_SECOND - extra_seconds) / num:
		return MAX_I64
	var total := (major * num + extra_seconds) * US_PER_SECOND
	var fraction := (remainder % den) * US_PER_SECOND
	var partial := fraction / den + int(ceil and fraction % den != 0)
	return MAX_I64 if total > MAX_I64 - partial else total + partial


# 探索中は常に次の1枚分を確保してからReaderをpumpする。貸出待ちには呼ばない。
func _seek_read_allowed(scan: Dictionary, frame_bytes: int) -> bool:
	var now := Time.get_ticks_usec()
	if scan.started == -1:
		scan.started = now
	return frame_bytes > 0 and scan.frames < MAX_SEEK_FRAMES \
		and scan.bytes <= MAX_SEEK_BYTES - frame_bytes and now - int(scan.started) < MAX_SEEK_USEC


func _seek_received(scan: Dictionary, frame: Dictionary) -> void:
	scan.frames += 1
	scan.bytes += frame.pixels.size()


func _publish_ready(reader: RefCounted, count: int, active_id: int, cap: int, minimum_us: int, scan: Dictionary) -> bool:
	_lock.lock()
	var published := false
	if active_id == _serial and not _closing:
		for frame_index in count:
			if _ready.size() + int(_lease != 0) >= cap:
				break
			var frame: Dictionary = reader.take_frame()
			if frame.is_empty():
				break
			published = true
			if minimum_us >= 0 and not bool(scan.sealed):
				_seek_received(scan, frame)
				if _frame_source_us(frame, false) < minimum_us:
					continue
				scan.sealed = true
			frame["request_id"] = active_id
			if frame.has("pts"):
				frame["source_us"] = _frame_source_us(frame)
			_ready.push_back(frame)
	_lock.unlock()
	return published


func _publish_still(frame: Dictionary, next_source: int, reached_eof: bool, active_id: int) -> StringName:
	_lock.lock()
	var result := &""
	if active_id == _serial and not _closing:
		if frame.is_empty():
			result = &"no_frame_before_target"
		else:
			frame["request_id"] = active_id
			frame["following_source_us"] = next_source
			frame["source_eof"] = reached_eof
			_ready.push_back(frame)
			result = &"still_ready"
	_lock.unlock()
	return result


# 計上は画像データだけ。FFmpeg・OS・GPUのメモリをこの値で表さない。
func _record(active_id: int, reader_data: Dictionary, open_error: Error, selection: StringName,
		candidate_bytes: int, peak: int, idle_command: bool, scan: Dictionary) -> int:
	_lock.lock()
	var external_bytes := _lease_bytes
	for frame: Dictionary in _ready:
		external_bytes += frame.pixels.size()
	var bytes := int(reader_data.buffered_bytes) + candidate_bytes + external_bytes
	peak = maxi(peak, bytes)
	if active_id == _serial and not _closing:
		var phase: StringName = reader_data.state
		var reason: StringName = reader_data.failure
		var exit_code: int = reader_data.exit_code
		if open_error != OK and open_error != ERR_CANT_FORK:
			phase = &"open_rejected"
			reason = &"preflight"
			exit_code = -1
		elif phase == &"error" and reason == &"stop_unconfirmed":
			pass
		elif not selection.is_empty() and phase != &"stopping":
			phase = selection
			if selection == &"seek_budget":
				reason = &"seek_budget"
				exit_code = -1
		elif idle_command and phase != &"stopping":
			phase = &"stopped"
			reason = &""
			exit_code = -1
		elif phase == &"eof" and bytes > 0:
			phase = &"draining"
		_view = {"request_id": active_id, "state": phase, "failure": reason, "open_error": open_error,
			"exit_code": exit_code, "reader_frames": reader_data.queued_frames, "pixel_bytes": bytes,
			"peak_pixel_bytes": peak, "seek_frames": scan.frames, "seek_bytes": scan.bytes}
	_lock.unlock()
	return peak


func _report_unconfirmed(id: int) -> void:
	_lock.lock()
	if id == _serial and not _closing:
		_view = _initial_view(id, &"error")
		_view["failure"] = &"stop_unconfirmed"
		_view["open_error"] = ERR_BUSY
		_view["pixel_bytes"] = _lease_bytes
		_view["peak_pixel_bytes"] = _lease_bytes
	_lock.unlock()


func _new_reader() -> RefCounted:
	return VideoReader.new()


func _work() -> void:
	var reader := _new_reader()
	var active_id := 0
	var active_task: Dictionary = {}
	var open_error := OK
	var selection := &""
	var candidate: Dictionary = {}
	var peak := 0
	var unsafe_alpha_exit := false
	var scan := {"started": -1, "frames": 0, "bytes": 0, "sealed": false}
	while true:
		var request := _snapshot()
		var st: Dictionary = reader.stats()
		var replace: bool = request.closing or request.id != active_id
		if replace:
			candidate.clear()
			selection = &""
			if st.state == &"reading":
				reader.cancel()
				st = reader.stats()
		if st.state == &"stopping":
			reader.pump_with_slot_limit(0)
			st = reader.stats()
			if st.state == &"stopping":
				peak = _record(active_id, st, open_error, selection, 0, peak, active_task.is_empty(), scan)
				OS.delay_usec(PIPE_IDLE_USEC)
				continue
		unsafe_alpha_exit = unsafe_alpha_exit or st.failure == &"stop_unconfirmed"
		if request.closing:
			_lock.lock()
			_view = _initial_view(_serial, &"stop_unconfirmed" if unsafe_alpha_exit else &"closed")
			if unsafe_alpha_exit:
				_view["failure"] = &"stop_unconfirmed"
			_view["pixel_bytes"] = _lease_bytes
			_lock.unlock()
			return
		if unsafe_alpha_exit:
			# 旧透過子の終了を確認できない場合、新規MP4もWebMもこの所有者から開かない。
			_report_unconfirmed(request.id)
			_wait_for_change()
			continue
		if request.id != active_id:
			if st.state == &"eof":
				reader.cancel()
			active_id = request.id
			active_task = request.request
			scan = {"started": -1, "frames": 0, "bytes": 0, "sealed": false}
			open_error = _open(reader, active_task)
			st = reader.stats()
			peak = 0
		var new_work := false
		var alpha: bool = active_task.get("kind", &"") == &"alpha"
		var cap := 2 if alpha else 4
		var limit_hit := false
		var selecting: bool = active_task.get("select_still", false)
		var no_space: bool = request.outstanding + int(st.queued_frames) >= cap
		if not active_task.is_empty() and open_error == OK and selection.is_empty():
			if selecting and request.outstanding == 0:
				# 読み込み中の1枠と、現時点での最新候補の1枠だけ。
				if st.state == &"reading" and int(st.queued_frames) == 0:
					limit_hit = not _seek_read_allowed(scan, int(st.frame_bytes))
					if not limit_hit:
						reader.pump_with_slot_limit(1)
						st = reader.stats()
				var next_source := -1
				if int(st.queued_frames) > 0:
					var frame: Dictionary = reader.take_frame()
					_seek_received(scan, frame)
					var timestamp_us := _frame_source_us(frame)
					new_work = true
					if timestamp_us <= int(active_task.video_start) + int(active_task.target):
						frame["source_us"] = timestamp_us
						candidate = frame
					else:
						next_source = timestamp_us
					frame = {}
				if next_source >= 0 or (st.state == &"eof" and int(reader.stats().queued_frames) == 0):
					selection = _publish_still(candidate, next_source, next_source < 0, active_id)
					candidate = {}
					if st.state == &"reading":
						reader.cancel()
					new_work = true
			elif not selecting:
				var available := maxi(0, cap - int(request.outstanding))
				var seeking: bool = alpha and not bool(scan.sealed)
				if st.state == &"reading" and int(st.queued_frames) < available:
					limit_hit = seeking and not _seek_read_allowed(scan, int(st.frame_bytes))
					if not limit_hit:
						reader.pump_with_slot_limit(1 if seeking else available)
						st = reader.stats()
				var minimum_us: int = int(active_task.video_start) + int(active_task.preroll) if alpha else -1
				new_work = _publish_ready(reader, int(st.queued_frames), active_id, cap, minimum_us, scan)
		if limit_hit:
			selection = &"seek_budget"
			candidate.clear()
			reader.cancel()
		st = reader.stats()
		if st.state == &"error" and open_error == OK:
			candidate.clear()
			_lock.lock()
			if active_id == _serial:
				_ready.clear()
			_lock.unlock()
		var kept: int = 0 if candidate.is_empty() else candidate.pixels.size()
		peak = _record(active_id, st, open_error, selection, kept, peak, active_task.is_empty(), scan)
		if not new_work:
			var at_rest: bool = st.state not in [&"reading", &"stopping"] or active_task.is_empty() or open_error != OK
			if at_rest or (st.state != &"stopping" and (no_space or (selecting and request.outstanding > 0))):
				_wait_for_change()
			else:
				OS.delay_usec(PIPE_IDLE_USEC)
