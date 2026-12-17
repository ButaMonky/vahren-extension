# 明示選択された素材の仮メタデータだけを、1件の作業と子プロセスで取得する。
# 呼出元は主スレッドで request / poll / close を使い、前のデコーダーの退出確認を先に行う。
extends RefCounted

const Reader := preload("cutscene_video_frame_reader.gd")
const Source := preload("cutscene_preview_video_source.gd")
const PIPE_LIMIT := 65536
const PIPE_STEP := 4096
const BUDGET_MSEC := 2000
const CANCEL_GRACE_MSEC := 25

static var _gate := Mutex.new()
static var _busy := false
static var _unconfirmed := false
var _cancel_lock := Mutex.new()
var _cancelled := false
var _worker: Thread
var _epoch := 0
var _attempt := 0
var _path := ""
var _closed := false

# パスの字面をそろえるだけで、ファイルの同一性や版は主張しない。I/Oは作業側に限定。
static func _local_spelling(path: String) -> String:
	var fixed := path.replace("\\", "/")
	if fixed.length() < 4 or fixed.substr(1, 2) != ":/" or not "ABCDEFGHIJKLMNOPQRSTUVWXYZ".contains(fixed.left(1).to_upper()):
		return ""
	for value: String in fixed.substr(3).split("/", true):
		if value.is_empty() or value.ends_with(".") or value.ends_with(" "):
			return ""
	for token: String in [":", "\"", "<", ">", "|", "*", "?"]:
		if fixed.substr(3).contains(token):
			return ""
	for i in fixed.length():
		if fixed.unicode_at(i) < 32:
			return ""
	return fixed.left(1).to_upper() + fixed.substr(1)

static func _claim() -> Error:
	_gate.lock()
	var result := ERR_UNAVAILABLE if _unconfirmed else (ERR_BUSY if _busy else OK)
	if result == OK:
		_busy = true
	_gate.unlock()
	return result

static func _return_gate(unknown := false) -> void:
	_gate.lock()
	_unconfirmed = _unconfirmed or unknown
	_busy = false
	_gate.unlock()

# 新しい素材を選ぶと、旧結果はすぐ失効する。旧workerが残る間は同じ新世代で後から再試行する。
func request(epoch: int, path: String, executable: String) -> Error:
	if _closed or not _platform_ok():
		return ERR_UNAVAILABLE
	if epoch <= 0 or epoch < _epoch:
		return ERR_INVALID_PARAMETER
	var target := _local_spelling(path)
	if epoch > _epoch:
		_select(epoch, target)
	elif target != _path:
		return ERR_INVALID_PARAMETER
	# 未対応の素材を選んだ場合でも世代は交代する。ただし開く条件は緩めない。
	var probe := _local_spelling(executable)
	if target.get_extension().to_lower() != "webm" or probe.get_file().to_lower() != "ffprobe.exe":
		return ERR_INVALID_PARAMETER
	if _worker != null:
		return ERR_BUSY
	var permit := _claim()
	if permit != OK:
		return permit
	if _attempt == epoch:
		_return_gate()
		return ERR_ALREADY_IN_USE
	_set_cancelled(false)
	var thread := Thread.new()
	var err := thread.start(_work.bind(epoch, target, probe))
	if err != OK:
		_return_gate()
		return err
	_attempt = epoch
	_worker = thread
	return OK

# 選択解除も新しい世代として通知できる。解除では新しい子を起動しない。
func invalidate(epoch: int) -> bool:
	if _closed or epoch <= _epoch:
		return false
	_select(epoch, "")
	return true

func _select(epoch: int, path: String) -> void:
	_epoch = epoch
	_path = path
	_set_cancelled(true)

# 実行中には待たない。失効結果は捨て、退出不明だけは後の所有者にも保持する。
func poll() -> Dictionary:
	if _worker == null or _worker.is_alive():
		return {}
	var result: Dictionary = _worker.wait_to_finish()
	_worker = null
	_return_gate(result.get("reason") == &"stop_unconfirmed")
	if _closed or int(result.get("epoch", 0)) != _epoch or result.get("path") != _path:
		return {}
	return result

func close() -> void:
	_closed = true
	_set_cancelled(true)

func status() -> Dictionary:
	_gate.lock()
	var idle := not _busy and not _unconfirmed
	var unknown := _unconfirmed
	_gate.unlock()
	return {"worker_reclaimed": _worker == null, "can_replace": _worker == null and idle,
		"stop_unconfirmed": unknown}

func _set_cancelled(value: bool) -> void:
	_cancel_lock.lock()
	_cancelled = value
	_cancel_lock.unlock()

func _is_cancelled() -> bool:
	_cancel_lock.lock()
	var value := _cancelled
	_cancel_lock.unlock()
	return value

# 既設ffprobeに引数を個々に渡す。全ストリームの一覧を残し、音声付きなどは既存判定に任せる。
static func _arguments(path: String) -> PackedStringArray:
	return PackedStringArray(["-hide_banner", "-v", "error", "-threads", "1",
		"-max_alloc", "67108864", "-max_pixels", "2073600",
		"-probesize", "1048576", "-analyzeduration", "2000000", "-read_intervals", "%+#8",
		"-show_entries", "format=size,start_time:stream=index,codec_name,codec_type,width,height,time_base,start_pts,start_time:stream_disposition=attached_pic:stream_tags=alpha_mode:frame=pts,best_effort_timestamp,stream_index,media_type",
		"-show_frames", "-of", "json", "-protocol_whitelist", "file", "-f", "matroska", "-i", path])

static func _rejected(epoch: int, path: String, reason: StringName) -> Dictionary:
	return {"state": &"rejected", "reason": reason, "epoch": epoch, "path": path}

# 作業スレッドに閉じたI/O。上限ぎりぎりの応答は読み足さず候補にもしない。
func _work(epoch: int, path: String, exe: String) -> Dictionary:
	var start := _now()
	if _is_cancelled():
		return _rejected(epoch, path, &"cancelled")
	if _canonical(path) != path or _canonical(exe) != exe:
		return _rejected(epoch, path, &"input")
	var before := _snapshot(path)
	if before.is_empty() or before.get("path") != path:
		return _rejected(epoch, path, &"input")
	if _is_cancelled() or _now() - start >= BUDGET_MSEC:
		return _rejected(epoch, path, &"cancelled" if _is_cancelled() else &"deadline")
	var child := _launch(_arguments(path), exe)
	var pid := int(child.get("pid", 0))
	if pid <= 0:
		return _rejected(epoch, path, &"launch")
	if not _valid_pipes(child):
		return _end(child, epoch, path, start, &"launch")

	var output := PackedByteArray()
	var total := 0
	var stderr_count := 0
	while true:
		if _is_cancelled() or _now() - start >= BUDGET_MSEC:
			return _end(child, epoch, path, start, &"cancelled" if _is_cancelled() else &"deadline")
		var code := _exit_code(pid)
		var data := _read(child, false, mini(PIPE_STEP, PIPE_LIMIT - total))
		total += data.size()
		if total >= PIPE_LIMIT:
			return _end(child, epoch, path, start, &"output_limit")
		var errors := _read(child, true, mini(PIPE_STEP, PIPE_LIMIT - total))
		total += errors.size()
		stderr_count += errors.size()
		if total >= PIPE_LIMIT:
			return _end(child, epoch, path, start, &"output_limit")
		output.append_array(data)
		if data.is_empty() and errors.is_empty():
			if code != -1:
				_release(child, true)
				if _is_cancelled() or _now() - start >= BUDGET_MSEC:
					return _rejected(epoch, path, &"cancelled" if _is_cancelled() else &"deadline")
				if code != 0 or stderr_count > 0:
					return _rejected(epoch, path, &"exit" if code != 0 else &"stderr")
				break
			_pause()

	var after := _snapshot(path) if _canonical(path) == path else {}
	if after != before:
		return _rejected(epoch, path, &"changed")
	if _is_cancelled() or _now() - start >= BUDGET_MSEC:
		return _rejected(epoch, path, &"cancelled" if _is_cancelled() else &"deadline")
	var json := output.get_string_from_utf8()
	if Source.inspect_probe(json, int(before.get("bytes", 0))).is_empty():
		return _rejected(epoch, path, &"metadata")
	if _is_cancelled() or _now() - start >= BUDGET_MSEC:
		return _rejected(epoch, path, &"cancelled" if _is_cancelled() else &"deadline")
	return {"state": &"candidate", "epoch": epoch, "path": path, "before": before,
		"after": after, "json": json, "same_version_proven": false, "alpha_proven": false}

# 取消で自然退出した場合だけ再利用可能。強制停止の要求結果を退出と混同しない。
func _end(child: Dictionary, epoch: int, path: String, start: int, reason: StringName) -> Dictionary:
	var pid := int(child.pid)
	var code := _exit_code(pid)
	if reason == &"cancelled":
		var deadline := mini(start + BUDGET_MSEC, _now() + CANCEL_GRACE_MSEC)
		while code == -1 and _now() < deadline:
			_pause()
			code = _exit_code(pid)
	_release(child, code != -1)
	var result := _rejected(epoch, path, reason if code != -1 else &"stop_unconfirmed")
	if code == -1:
		result.cause = reason
	return result

# 実機との境界は固定の既存API。試験の子状態はこれらの対照とし、実機の退出確認とは呼ばない。
func _platform_ok() -> bool:
	return OS.get_name() == "Windows"

func _canonical(path: String) -> String:
	return Reader.new()._checked_system_file(path)

func _snapshot(path: String) -> Dictionary:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return {}
	var size := file.get_length()
	var modified := FileAccess.get_modified_time(path)
	if size <= 0 or size > Reader.MAX_SOURCE_BYTES or modified <= 0 \
			or not Reader._has_webm_doctype(file.get_buffer(mini(size, Reader.MAX_WEBM_HEADER))):
		return {}
	return {"path": path, "bytes": size, "modified": modified}

func _launch(args: PackedStringArray, exe: String) -> Dictionary:
	return OS.execute_with_pipe(exe, args, false)

func _valid_pipes(child: Dictionary) -> bool:
	return child.get("stdio") is FileAccess and child.get("stderr") is FileAccess

func _read(child: Dictionary, stderr: bool, budget: int) -> PackedByteArray:
	var pipe: FileAccess = child["stderr" if stderr else "stdio"]
	return pipe.get_buffer(budget)

func _exit_code(pid: int) -> int:
	return OS.get_process_exit_code(pid)

func _release(child: Dictionary, known_exit: bool) -> void:
	var pid := int(child.pid)
	for key: String in ["stdio", "stderr"]:
		var pipe := child.get(key) as FileAccess
		if pipe != null:
			pipe.close()
	# Godotの同じ所有記録を使う。既知の子を解放し、未知PIDへの一般検索はさせない。
	if (known_exit and OS.get_process_exit_code(pid) != -1) or OS.is_process_running(pid):
		OS.kill(pid)

func _now() -> int:
	return Time.get_ticks_msec()

func _pause() -> void:
	OS.delay_msec(3)
