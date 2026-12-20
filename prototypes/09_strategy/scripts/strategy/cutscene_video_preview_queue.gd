# Reader と FFmpeg を一つの作業スレッドへ閉じ込める独立部品。製品画面には未接続。
extends RefCounted

const VideoReader := preload("cutscene_video_frame_reader.gd")
const AlphaTailGuard := preload("cutscene_video_alpha_tail_guard.gd")
const MAX_MEDIA_US := 1000000000000000
const MAX_I64 := 0x7fffffffffffffff
const US_PER_SECOND := 1000000
const MAX_SEEK_FRAMES := 120
const MAX_SEEK_BYTES := 536870912
const MAX_SEEK_USEC := 3000000
const PIPE_IDLE_USEC := 350
const RETAINED_WINDOW_USEC := 750000
const RETAINED_WAIT_USEC := 250000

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
var _retained_owner: RefCounted
var _retained: Dictionary = {} # Pの保持画素。workerだけが操作する。
var _proof_stamp: Dictionary = {} # _lock配下。画素を入れない。
var _retained_pixels := 0
var _retained_copy_thread := 0
var _retained_copy_reserved := 0
var _retained_accepted_us := -1 # 表示が確定した要求だけが進める。_lock配下。
var _retained_worker_busy := false
var _verified_tail_owner: RefCounted
var _verified_tail_stamp: Dictionary = {}


# UI相当の呼出し元はこのインスタンスを回収完了まで保持する。
func start() -> Error:
	if _closing:
		return ERR_UNAVAILABLE
	if _thread.is_started():
		return ERR_ALREADY_IN_USE
	_retained_owner = _new_retained_still_owner()
	_verified_tail_owner = _new_verified_alpha_tail_owner()
	return _thread.start(_work)


func request_mp4(source: String, executable: String, size: Vector2i, start_seconds: float) -> int:
	return _submit({"kind": &"mp4", "source": source, "executable": executable, "size": size,
		"start_seconds": start_seconds})


func request_alpha(source: String, executable: String, size: Vector2i, container_start_us: int,
		video_start_us: int, target_media_us: int, preroll_media_us: int, select_still := false) -> int:
	return _submit({"kind": &"alpha", "source": source, "executable": executable, "size": size,
		"container_start": container_start_us, "video_start": video_start_us, "target": target_media_us,
		"preroll": preroll_media_us, "select_still": select_still})


# 現行Readerは真正な同じ開口につなぐ証明を持たず、この供給者は未配線。
func _new_retained_still_owner() -> RefCounted:
	return null


func supports_retained_still() -> bool:
	var owner := _retained_owner if _thread.is_started() else _new_retained_still_owner()
	return is_instance_valid(owner) and owner.has_method("retained_still_current") and owner.has_method("take_retained_still")


func _same_retained(stamp: Dictionary) -> bool:
	# 供給者の照合は読み取りだけ。UIからも使うためI/Oや待機を行わない契約。
	return not stamp.is_empty() and is_instance_valid(_retained_owner) and is_instance_valid(stamp.proof) \
		and _retained_owner.call("retained_still_current", stamp.proof, stamp.source, stamp.epoch, stamp.band) == true


# 論理期限だけを切る。既に手渡した画素、動作中のworkerや供給者は奪わない。
func _expire_retained_locked() -> void:
	if _closing or _request.get("kind") != &"retained_still" \
			or Time.get_ticks_usec() < int(_request.deadline):
		return
	_proof_stamp = {}
	_ready.clear()
	_view["state"] = &"retained_unavailable"
	_view["pixel_bytes"] = _retained_pixels + _retained_copy_reserved + _lease_bytes


func retained_still_is_current(id: int) -> bool:
	_lock.lock()
	_expire_retained_locked()
	var stamp := _proof_stamp if not _closing and _serial == id else {}
	_lock.unlock()
	if stamp.is_empty() or Time.get_ticks_usec() >= int(stamp.deadline) or not _same_retained(stamp):
		return false
	_lock.lock()
	_expire_retained_locked()
	var current := not _closing and _serial == id and is_same(_proof_stamp, stamp)
	_lock.unlock()
	return current


func request_retained_still(source: String, size: Vector2i, video_us: int, media_us: int,
		epoch: int, band: int, proof: RefCounted) -> int:
	if not supports_retained_still() or not is_instance_valid(proof) or epoch <= 0 or band <= 0 \
			or video_us < 0 or media_us < 0 or video_us > MAX_MEDIA_US - media_us \
			or size.x < 2 or size.y < 2 or size.x > VideoReader.MAX_SIZE.x or size.y > VideoReader.MAX_SIZE.y:
		return 0
	_lock.lock()
	_expire_retained_locked()
	var id := 0
	var phase: StringName = _view.get("state", &"")
	var idle := _request.is_empty() and (_serial == 0 or phase == &"stopped")
	var retained: bool = _request.get("kind") == &"retained_still" and phase in [&"still_ready", &"retained_unavailable"]
	# 再生中の既存Readerを止めない。公開済み枠/貸出枠を奪わない。
	if not _closing and _thread.is_started() and not _retained_worker_busy and _lease == 0 and _ready.is_empty() \
			and (idle or retained) and _view.get("failure") != &"stop_unconfirmed":
		_serial += 1
		_request = {"kind":&"retained_still", "source":source, "size":size, "video_us":video_us,
			"media_us":media_us, "epoch":epoch, "band":band, "proof":proof,
			"deadline":Time.get_ticks_usec()+RETAINED_WAIT_USEC}
		_proof_stamp = {}
		_view = _initial_view(_serial, &"pending")
		_view["pixel_bytes"] = _retained_pixels
		id = _serial
		_signal_locked()
	_lock.unlock()
	return id



# 同じ開口の本物の供給者は未配線。既定Readerにも専用入口を追加しない。
func _new_verified_alpha_tail_owner() -> RefCounted:
	return null


func supports_verified_alpha_tail() -> bool:
	var owner := _verified_tail_owner if _thread.is_started() else _new_verified_alpha_tail_owner()
	return is_instance_valid(owner) and owner.has_method("snapshot_alpha_tail") and owner.has_method("alpha_tail_current")


# 停止用の別入口。既存の再生や貸出を止めて無理に同じ所有枠を奪わない。
func request_verified_alpha_tail(source: String, executable: String, size: Vector2i, container_us: int,
		video_us: int, media_us: int, preroll_us: int, epoch: int, band: int, intent: int, ticket: RefCounted) -> int:
	if not supports_verified_alpha_tail() or not is_instance_valid(ticket) or source.is_empty() \
			or executable.is_empty() or epoch <= 0 or band <= 0 or intent <= 0 or container_us < 0 \
			or video_us < container_us or preroll_us < 0 or media_us < preroll_us or video_us > MAX_MEDIA_US - media_us \
			or size.x < 2 or size.y < 2 or size.x > VideoReader.MAX_SIZE.x or size.y > VideoReader.MAX_SIZE.y \
			or (size.x & 1) != 0 or (size.y & 1) != 0:
		return 0
	_lock.lock()
	_expire_verified_tail_locked()
	var id := 0
	var phase: StringName = _view.get("state", &"")
	var idle := _request.is_empty() and (_serial == 0 or phase == &"stopped")
	var own_settled: bool = _request.get("kind") == &"verified_alpha_tail" and phase in [
		&"still_ready", &"verified_tail_unavailable", &"open_rejected", &"no_frame_before_target", &"error"]
	if _thread.is_started() and not _closing and _lease == 0 and _ready.is_empty() \
			and (idle or own_settled) and _view.get("failure") != &"stop_unconfirmed":
		_serial += 1
		_request = {"kind": &"verified_alpha_tail", "source": source, "size": size, "executable": executable,
			"container_start": container_us, "video_start": video_us, "target": media_us,
			"preroll": preroll_us, "select_still": true, "epoch": epoch, "band": band,
			"intent": intent, "ticket": ticket, "deadline": Time.get_ticks_usec() + RETAINED_WAIT_USEC}
		_verified_tail_stamp = {}
		_proof_stamp = {}
		_view = _initial_view(_serial, &"pending")
		id = _serial
		_signal_locked()
	_lock.unlock()
	return id


# 供給者の短い読取専用照合をロックの外で行う。I/OやUIへの呼出しは契約外。
func _same_verified_tail(stamp: Dictionary) -> bool:
	if stamp.is_empty() or not is_instance_valid(_verified_tail_owner) or not is_instance_valid(stamp.ticket) \
			or not is_instance_valid(stamp.seal) or Time.get_ticks_usec() >= int(stamp.deadline):
		return false
	var same: Variant = _verified_tail_owner.call("alpha_tail_current", stamp.ticket, stamp.seal,
		stamp.source, stamp.epoch, stamp.band, stamp.intent)
	return same is bool and same


# 返却前の画素は奪わない。候補を公開したまま期限切れになった場合だけ枠を落とす。
func _expire_verified_tail_locked() -> void:
	if _closing or _request.get("kind") != &"verified_alpha_tail" \
			or Time.get_ticks_usec() < int(_request.deadline) or _view.get("failure") == &"stop_unconfirmed":
		return
	_verified_tail_stamp = {}
	var removed := 0
	for row: Dictionary in _ready:
		removed += row.pixels.size()
	_ready.clear()
	_view["state"] = &"verified_tail_unavailable"
	_view["failure"] = &"verified_tail_unavailable"
	_view["pixel_bytes"] = maxi(_lease_bytes, int(_view.get("pixel_bytes", 0)) - removed)


# 採用側の照合。別操作が同じ素材を要求しても古い貸出を有効にしない。
func _verified_tail_current(id: int) -> bool:
	_lock.lock()
	_expire_verified_tail_locked()
	var stamp := _verified_tail_stamp if id == _serial and not _closing else {}
	_lock.unlock()
	if not _same_verified_tail(stamp):
		return false
	_lock.lock()
	_expire_verified_tail_locked()
	var current := not _closing and id == _serial and is_same(stamp, _verified_tail_stamp)
	_lock.unlock()
	return current


# 表示の採用は同じ証拠が残る時だけ。拒否した古い貸出票も一度だけ返す。
func finish_verified_alpha_tail(lease_id: int, accepted: bool) -> bool:
	_lock.lock()
	_expire_verified_tail_locked()
	var stamp := _verified_tail_stamp if _lease == lease_id and _lease_serial == _serial else {}
	_lock.unlock()
	var same := accepted and _same_verified_tail(stamp)
	_lock.lock()
	_expire_verified_tail_locked()
	var adopted := same and not _closing and _lease == lease_id and _lease_serial == _serial \
		and is_same(stamp, _verified_tail_stamp)
	var returned := _release_locked(lease_id)
	_lock.unlock()
	return adopted and returned


# 旧開口に逃がさない。専用Reader能力か同じ版の確認が一つでも欠ければ開かない。
func _pin_verified_tail(reader: RefCounted, task: Dictionary) -> Dictionary:
	if not is_instance_valid(_verified_tail_owner) or not reader.has_method("open_verified_alpha_tail") \
			or not reader.has_method("verified_alpha_tail_exit_confirmed") or Time.get_ticks_usec() >= int(task.deadline):
		return {}
	var offered: Variant = _verified_tail_owner.call("snapshot_alpha_tail", task.ticket, task.source,
		task.epoch, task.band, task.intent)
	if not offered is Dictionary or not offered.get("seal") is RefCounted:
		return {}
	var stamp := {"ticket": task.ticket, "seal": offered.seal, "source": task.source,
		"epoch": task.epoch, "band": task.band, "intent": task.intent, "deadline": task.deadline}
	var check := AlphaTailGuard.new()
	if not _same_verified_tail(stamp) or not check.pin(offered, task):
		return {}
	return {"guard": check, "stamp": stamp}

# 形式上のEOFと分けて、専用開口と同じ子の物理退出を一度だけ照合する。
func _has_verified_tail_exit(reader: RefCounted, seal: RefCounted) -> bool:
	var confirmed: Variant = reader.call("verified_alpha_tail_exit_confirmed", seal)
	return confirmed is bool and confirmed


func request_stop() -> int:
	return _submit({})


func _submit(intent: Dictionary) -> int:
	_lock.lock()
	var submitted := 0
	if not _closing and _thread.is_started():
		_serial += 1
		_request = intent
		_proof_stamp = {}
		_verified_tail_stamp = {}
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
	_expire_retained_locked()
	_expire_verified_tail_locked()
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
	if out.get("verified_alpha_still", false) and not _verified_tail_current(out.request_id):
		release(out.lease_id)
		return {}
	if out.get("retained_still", false) and not retained_still_is_current(out.request_id):
		release(out.lease_id)
		return {}
	return out


func release(lease_id: int) -> bool:
	_lock.lock()
	_expire_retained_locked()
	var valid := _release_locked(lease_id)
	_lock.unlock()
	return valid


# Sourceが採用を確認した貸出だけ、操作時刻を進めて同じロックで返す。
# 不採用（証拠失効を含む）でも、真正な貸出票そのものは回収する。
func finish_retained_still(lease_id: int, accepted: bool) -> bool:
	_lock.lock()
	_expire_retained_locked()
	var stamp := _proof_stamp if _lease == lease_id and _lease_serial == _serial else {}
	_lock.unlock()
	var same := accepted and _same_retained(stamp)
	_lock.lock()
	_expire_retained_locked()
	var commit := same and not _closing and _lease == lease_id and _lease_serial == _serial \
		and is_same(_proof_stamp, stamp)
	if commit:
		_retained_accepted_us = int(_request.media_us)
	var returned := _release_locked(lease_id)
	_lock.unlock()
	return commit and returned


func _release_locked(lease_id: int) -> bool:
	var valid := _lease != 0 and _lease == lease_id
	if valid:
		if _lease_serial == _serial and _request.get("kind") == &"retained_still":
			_view["pixel_bytes"] = _retained_pixels
		elif _lease_serial == _serial and _request.get("kind") == &"verified_alpha_tail":
			_view["pixel_bytes"] = maxi(0, int(_view.get("pixel_bytes", 0)) - _lease_bytes)
		_lease = 0
		_lease_bytes = 0
		_lease_serial = 0
		if _closing and _view.get("state", &"") in [&"closed", &"stop_unconfirmed"]:
			_view["pixel_bytes"] = 0
		_signal_locked()
	return valid


func status() -> Dictionary:
	_lock.lock()
	_expire_retained_locked()
	_expire_verified_tail_locked()
	var out := _view.duplicate()
	out["ready_frames"] = _ready.size()
	out["lease_request_id"] = _lease_serial
	if _request.get("kind") == &"retained_still" or _retained_pixels > 0:
		out["retained_pixels"] = _retained_pixels
		out["retained_copy_thread"] = _retained_copy_thread
		var owned_bytes := _retained_pixels + _retained_copy_reserved + _lease_bytes
		for row: Dictionary in _ready:
			owned_bytes += row.pixels.size()
		out["pixel_bytes"] = maxi(int(out.get("pixel_bytes", 0)), owned_bytes)
		out["peak_pixel_bytes"] = maxi(int(out.get("peak_pixel_bytes", 0)), owned_bytes)
	_lock.unlock()
	return out


# 終了を伝えるだけ。実際に既に終了したスレッドだけ reclaim() で回収する。
func request_close() -> void:
	_lock.lock()
	if not _closing:
		_closing = true
		_request = {}
		_proof_stamp = {}
		_verified_tail_stamp = {}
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


func _publish_still(frame: Dictionary, next_source: int, reached_eof: bool, active_id: int,
		verified: Dictionary = {}, exclusive_end := -1) -> StringName:
	_lock.lock()
	var result := &""
	if active_id == _serial and not _closing:
		if not verified.is_empty() and Time.get_ticks_usec() >= int(verified.deadline):
			result = &"verified_tail_unavailable"
		elif frame.is_empty():
			result = &"no_frame_before_target"
		else:
			frame["request_id"] = active_id
			frame["following_source_us"] = next_source
			frame["source_eof"] = reached_eof
			if not verified.is_empty():
				frame["verified_alpha_still"] = true
				frame["verified_alpha_terminal"] = reached_eof
				if reached_eof:
					frame["hold_until_exclusive_us"] = exclusive_end
				_verified_tail_stamp = verified
			_ready.push_back(frame)
			result = &"still_ready"
	_lock.unlock()
	return result


func _strict_pts(frame: Dictionary) -> bool:
	return frame.get("pts") is int and frame.pts >= 0 \
		and frame.get("time_base_num") is int and frame.time_base_num >= 1 and frame.time_base_num <= 1000000000 \
		and frame.get("time_base_den") is int and frame.time_base_den >= 1 and frame.time_base_den <= 1000000000


# 供給者は既に受領したP画素をworkerに移譲して保持しない。Sは有理時刻だけ。
func _take_retained(task: Dictionary) -> bool:
	var offer: Variant = _retained_owner.call("take_retained_still", task.proof)
	if not offer is Dictionary or offer.get("state") != &"still_bracket" \
			or not offer.get("old_exit_confirmed") is bool or not offer.old_exit_confirmed \
			or offer.get("failure", &"") != &"" or offer.get("source_eof", false) != false \
			or not offer.get("initial_media_us") is int or offer.initial_media_us < 0 \
			or offer.initial_media_us > MAX_MEDIA_US - int(task.video_us) \
			or not offer.get("floor") is Dictionary or not offer.get("following") is Dictionary:
		return false
	var a: Dictionary = offer.floor
	var b: Dictionary = offer.following
	var size: Vector2i = task.size
	if not _strict_pts(a) or not _strict_pts(b) or b.size() != 3 or a.time_base_num != b.time_base_num \
			or a.time_base_den != b.time_base_den or a.pts >= b.pts or _frame_source_us(b) > MAX_MEDIA_US \
			or _frame_source_us(a) < int(task.video_us) \
			or _frame_source_us(a) > int(task.video_us) + int(offer.initial_media_us) \
			or int(task.video_us) + int(offer.initial_media_us) >= _frame_source_us(b) \
			or a.get("format") != VideoReader.ALPHA_FORMAT or a.get("size") != size \
			or not a.get("pixels") is PackedByteArray or a.pixels.size() != ((size.x * size.y * 5) >> 1):
		return false
	var floor_frame := {"pts":a.pts, "time_base_num":a.time_base_num, "time_base_den":a.time_base_den,
		"format":VideoReader.ALPHA_FORMAT, "size":size, "pixels":a.pixels}
	_retained = {"floor":floor_frame, "next":b.duplicate(false), "proof":task.proof, "source":task.source,
		"epoch":task.epoch, "band":task.band, "video_us":task.video_us,
		"anchor":offer.initial_media_us}
	_lock.lock()
	_retained_accepted_us = offer.initial_media_us
	_retained_pixels = a.pixels.size()
	_lock.unlock()
	return true


func _discard_retained() -> void:
	_retained.clear()
	_lock.lock()
	_retained_pixels = 0
	_retained_copy_thread = 0
	_retained_copy_reserved = 0
	_retained_accepted_us = -1
	_proof_stamp = {}
	_lock.unlock()


func _reuse_retained(task: Dictionary, active_id: int) -> StringName:
	if not _same_retained(task) or Time.get_ticks_usec() >= int(task.deadline):
		_discard_retained()
		return &"retained_unavailable"
	if _retained.is_empty() and not _take_retained(task):
		return &"retained_unavailable"
	var t: int = task.video_us + task.media_us
	_lock.lock()
	var confirmed := _retained_accepted_us
	_lock.unlock()
	# 整数µsのTでは ceil(P)<=T<ceil(S) と厳密な有理時刻の比較が等価。
	if not _same_retained(task) or _retained.proof != task.proof or _retained.source != task.source \
			or _retained.epoch != task.epoch or _retained.band != task.band or _retained.video_us != task.video_us \
			or _retained.floor.size != task.size or task.media_us <= confirmed \
			or task.media_us - int(_retained.anchor) > RETAINED_WINDOW_USEC \
			or _frame_source_us(_retained.floor) > t or t >= _frame_source_us(_retained.next):
		_discard_retained()
		return &"retained_unavailable"
	_lock.lock()
	var reserve := not _closing and active_id == _serial and _lease == 0 and _ready.is_empty() \
		and Time.get_ticks_usec() < int(task.deadline)
	if reserve:
		_retained_copy_thread = OS.get_thread_caller_id()
		_retained_copy_reserved = _retained_pixels
		_view["pixel_bytes"] = _retained_pixels + _retained_copy_reserved # 実コピーの前に、同じ二枠で予約。
		_view["peak_pixel_bytes"] = _view.pixel_bytes
	_lock.unlock()
	if not reserve:
		_discard_retained()
		return &"retained_unavailable"
	var pixels: PackedByteArray = _retained.floor.pixels
	var copy := pixels.duplicate() # 辞書だけの浅い複製ではPackedByteArrayが共有される。
	var same := _same_retained(task)
	_lock.lock()
	var publish := same and not _closing and active_id == _serial and _lease == 0 and _ready.is_empty() \
		and Time.get_ticks_usec() < int(task.deadline) and copy.size() == _retained_copy_reserved
	if publish:
		_retained_copy_reserved = 0
		var row: Dictionary = _retained.floor.duplicate(false)
		row["pixels"] = copy
		row["source_us"] = _frame_source_us(row)
		row["following_source_us"] = _frame_source_us(_retained.next)
		row["source_eof"] = false
		row["request_id"] = active_id
		row["retained_still"] = true
		_proof_stamp = {"proof":task.proof, "source":task.source, "epoch":task.epoch, "band":task.band, "deadline":task.deadline}
		_ready.push_back(row)
	_lock.unlock()
	if not publish:
		copy = PackedByteArray()
		pixels = PackedByteArray()
		_discard_retained()
		return &"retained_unavailable"
	return &"still_ready"


# 計上は画像データだけ。FFmpeg・OS・GPUのメモリをこの値で表さない。
func _record(active_id: int, reader_data: Dictionary, open_error: Error, selection: StringName,
		candidate_bytes: int, peak: int, idle_command: bool, scan: Dictionary) -> int:
	_lock.lock()
	var external_bytes := _lease_bytes
	for frame: Dictionary in _ready:
		external_bytes += frame.pixels.size()
	var bytes := int(reader_data.buffered_bytes) + candidate_bytes + external_bytes + _retained_pixels + _retained_copy_reserved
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
			elif selection == &"verified_tail_unavailable":
				reason = &"verified_tail_unavailable"
		elif idle_command and phase != &"stopping":
			phase = &"stopped"
			reason = &""
			exit_code = -1
		elif phase == &"eof" and bytes > 0:
			phase = &"draining"
		_view = {"request_id": active_id, "state": phase, "failure": reason, "open_error": open_error,
			"exit_code": exit_code, "reader_frames": reader_data.queued_frames, "pixel_bytes": bytes,
			"peak_pixel_bytes": peak, "seek_frames": scan.frames, "seek_bytes": scan.bytes}
		_expire_retained_locked()
		_expire_verified_tail_locked()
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
	var terminal: Dictionary = {}
	var peak := 0
	var unsafe_alpha_exit := false
	var verified_exit_seal: RefCounted # 物理退出の照合まで、次要求の帳票とは別に保持。
	var scan := {"started": -1, "frames": 0, "bytes": 0, "sealed": false}
	while true:
		var request := _snapshot()
		var st: Dictionary = reader.stats()
		var replace: bool = request.closing or request.id != active_id
		if replace:
			candidate.clear()
			terminal = {}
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
		if is_instance_valid(verified_exit_seal) and st.state == &"eof":
			unsafe_alpha_exit = unsafe_alpha_exit or not _has_verified_tail_exit(reader, verified_exit_seal)
			verified_exit_seal = null
		unsafe_alpha_exit = unsafe_alpha_exit or st.failure == &"stop_unconfirmed"
		if request.closing:
			_discard_retained()
			_lock.lock()
			_view = _initial_view(_serial, &"stop_unconfirmed" if unsafe_alpha_exit else &"closed")
			if unsafe_alpha_exit:
				_view["failure"] = &"stop_unconfirmed"
			_view["pixel_bytes"] = _lease_bytes
			_lock.unlock()
			return
		if unsafe_alpha_exit:
			# 旧透過子の終了を確認できない場合、新規MP4もWebMもこの所有者から開かない。
			_discard_retained()
			_report_unconfirmed(request.id)
			_wait_for_change()
			continue
		if request.id != active_id:
			verified_exit_seal = null
			if st.state == &"eof":
				reader.cancel()
			active_id = request.id
			active_task = request.request
			scan = {"started": -1, "frames": 0, "bytes": 0, "sealed": false}
			if active_task.get("kind") == &"retained_still":
				open_error = OK
				_lock.lock()
				_retained_worker_busy = true
				_lock.unlock()
				selection = _reuse_retained(active_task, active_id)
				_lock.lock()
				_retained_worker_busy = false
				_expire_retained_locked()
				_lock.unlock()
			elif active_task.get("kind") == &"verified_alpha_tail":
				_discard_retained()
				terminal = _pin_verified_tail(reader, active_task)
				open_error = ERR_UNAUTHORIZED if terminal.is_empty() else reader.call("open_verified_alpha_tail",
					active_task.source, active_task.size, active_task.executable, active_task.container_start,
					active_task.video_start, active_task.target, active_task.preroll, terminal.stamp.seal)
				if open_error == OK:
					verified_exit_seal = terminal.stamp.seal
				st = reader.stats()
				peak = 0
			else:
				_discard_retained()
				open_error = _open(reader, active_task)
			st = reader.stats()
			peak = 0
		var new_work := false
		var verified: bool = active_task.get("kind", &"") == &"verified_alpha_tail"
		var alpha: bool = verified or active_task.get("kind", &"") == &"alpha"
		var cap := 2 if alpha else 4
		var limit_hit := false
		var selecting: bool = active_task.get("select_still", false)
		var no_space: bool = request.outstanding + int(st.queued_frames) >= cap
		if verified and open_error == OK and selection.is_empty() and not _same_verified_tail(terminal.get("stamp", {})):
			selection = &"verified_tail_unavailable"
			candidate.clear()
			if st.state == &"reading":
				reader.cancel()
			new_work = true
		if not active_task.is_empty() and open_error == OK and selection.is_empty():
			if selecting and request.outstanding == 0:
				# 読み込み中の1枠と、現時点での最新候補の1枠だけ。
				if st.state == &"reading" and int(st.queued_frames) == 0:
					limit_hit = not _seek_read_allowed(scan, int(st.frame_bytes))
					if not limit_hit:
						reader.pump_with_slot_limit(1)
						st = reader.stats()
				if verified and is_instance_valid(verified_exit_seal) and st.state == &"eof":
					unsafe_alpha_exit = not _has_verified_tail_exit(reader, verified_exit_seal)
					verified_exit_seal = null
					if unsafe_alpha_exit:
						candidate.clear()
						_report_unconfirmed(active_id)
						continue
				var next_source := -1
				if int(st.queued_frames) > 0:
					var frame: Dictionary = reader.take_frame()
					new_work = true
					if verified and not terminal.guard.observe(frame):
						selection = &"verified_tail_unavailable"
						candidate.clear()
						if st.state == &"reading":
							reader.cancel()
					else:
						_seek_received(scan, frame)
						var timestamp_us := _frame_source_us(frame)
						if timestamp_us <= int(active_task.video_start) + int(active_task.target):
							if not verified or timestamp_us >= int(active_task.video_start):
								frame["source_us"] = timestamp_us
								candidate = frame
						else:
							next_source = timestamp_us
							frame = {}
				if selection.is_empty() and (next_source >= 0 or (st.state == &"eof" and int(reader.stats().queued_frames) == 0)):
					if verified:
						var stamp: Dictionary = terminal.stamp
						var stopped_end := next_source < 0
						var until := -1
						if stopped_end and int(st.exit_code) == 0 and st.failure == &"":
							until = terminal.guard.terminal_end(candidate, int(active_task.video_start) + int(active_task.target))
						if not _same_verified_tail(stamp) or (stopped_end and until < 0):
							selection = &"verified_tail_unavailable"
						else:
							selection = _publish_still(candidate, next_source, stopped_end, active_id, stamp, until)
					else:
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
			var retained_wait := 0
			if active_task.get("kind") in [&"retained_still", &"verified_alpha_tail"] and selection == &"still_ready":
				retained_wait = int(active_task.deadline) - Time.get_ticks_usec()
			if retained_wait > 0:
				# 未消費readyでも補助threadを増やさず、このworkerが自分で期限を掃除する。
				OS.delay_usec(mini(retained_wait, 7500))
			elif at_rest or (st.state != &"stopping" and (no_space or (selecting and request.outstanding > 0))):
				_wait_for_change()
			else:
				OS.delay_usec(PIPE_IDLE_USEC)
