# ローカルの圧縮映像から、必要な箇所だけを固定寸法のYUV420pで取り出す独立部品。
# 一つの所有スレッドがopen・pump・take_frame・cancelを呼ぶ。画面・音声・保存とは接続しない。
extends RefCounted

const PIXEL_FORMAT := &"yuv420p"
const MAX_SIZE := Vector2i(1920, 1080)
const MAX_FRAMES := 4
const MAX_SOURCE_BYTES := 1073741824
const MAX_CHUNK_BYTES := 65536
const MAX_PUMP_BYTES := 1048576
const MAX_PUMP_READS := 256
const MAX_PUMP_USEC := 4000
const MAX_DIAGNOSTIC_BYTES := 65536
const MAX_STALL_MSEC := 5000

# 部品が論理的に所有するのは一つのセッション。取消直後の子の物理停止は待たない。
static var _active_pid := 0
var _pid := 0
var _stdout: FileAccess
var _stderr: FileAccess
var _state := &"idle"
var _failure := &""
var _size := Vector2i.ZERO
var _frame_bytes := 0
var _frames: Array[PackedByteArray] = []
var _partial := PackedByteArray()
var _decoded := 0
var _delivered := 0
var _diagnostic_bytes := 0
var _last_progress_msec := 0
var _exit_code := -1


# 寸法と正規ローカル素材を確認してから、自分専用のデコーダーを1本だけ開く。
func open(source_path: String, start_seconds: float, output_size: Vector2i, executable: String) -> Error:
	if OS.get_name() != "Windows":
		return ERR_UNAVAILABLE
	if _pid > 0 or _active_pid > 0:
		return ERR_BUSY
	if not is_finite(start_seconds) or start_seconds < 0.0 or start_seconds > 1000000000.0:
		return ERR_INVALID_PARAMETER
	if output_size.x < 2 or output_size.y < 2 or output_size.x > MAX_SIZE.x or output_size.y > MAX_SIZE.y \
			or (output_size.x & 1) != 0 or (output_size.y & 1) != 0:
		return ERR_INVALID_PARAMETER
	if source_path.get_extension().to_lower() != "mp4" or executable.get_file().to_lower() != "ffmpeg.exe":
		return ERR_INVALID_PARAMETER
	var source := _checked_system_file(source_path)
	var ffmpeg := _checked_system_file(executable)
	if source.is_empty() or ffmpeg.is_empty():
		return ERR_FILE_BAD_PATH
	var input := FileAccess.open(source, FileAccess.READ)
	if input == null:
		return ERR_FILE_CANT_OPEN
	var input_bytes := input.get_length()
	input.close()
	if input_bytes <= 0 or input_bytes > MAX_SOURCE_BYTES:
		return ERR_INVALID_PARAMETER

	_frames.clear()
	_partial = PackedByteArray()
	_frame_bytes = (output_size.x * output_size.y * 3) >> 1
	_size = output_size
	_decoded = 0
	_delivered = 0
	_diagnostic_bytes = 0
	_exit_code = -1
	_failure = &""
	_state = &"reading"
	var args := PackedStringArray([
		"-nostdin", "-hide_banner", "-loglevel", "error", "-nostats", "-xerror",
		"-max_alloc", "67108864", "-filter_threads", "1",
		"-probesize", "1048576", "-analyzeduration", "2000000", "-max_pixels", "2304000",
		"-ss", String.num(start_seconds, 6), "-threads", "1", "-c:v", "h264", "-noautorotate",
		"-f", "mov", "-enable_drefs", "0", "-use_absolute_path", "0",
		"-protocol_whitelist", "file,pipe", "-i", source, "-map", "0:v:0", "-an", "-sn", "-dn",
		"-vf", "scale=%d:%d:flags=fast_bilinear" % [output_size.x, output_size.y],
		"-fps_mode", "passthrough", "-pix_fmt", "yuv420p", "-threads:v", "1", "-c:v", "rawvideo",
		"-f", "rawvideo", "pipe:1"
	])
	var child := OS.execute_with_pipe(ffmpeg, args, false)
	_pid = int(child.get("pid", 0))
	_stdout = child.get("stdio") as FileAccess
	_stderr = child.get("stderr") as FileAccess
	if _pid <= 0 or _stdout == null or _stderr == null:
		_set_failure(&"launch")
		return ERR_CANT_FORK
	_active_pid = _pid
	_last_progress_msec = Time.get_ticks_msec()
	return OK


# ジャンクション等を含まない、Windowsシステムドライブ直下からの通常ファイルに絞る。
func _checked_system_file(value: String) -> String:
	var normalized := value.replace("\\", "/")
	var drive := OS.get_environment("SystemDrive").to_upper()
	if drive.length() != 2 or not drive.ends_with(":") or normalized.length() < 4 \
			or normalized.left(2).to_upper() != drive or normalized.substr(2, 1) != "/":
		return ""
	for position in normalized.length():
		if normalized.unicode_at(position) < 32:
			return ""
	var suffix := normalized.substr(3)
	for invalid in [":", "\"", "<", ">", "|", "*", "?"]:
		if suffix.contains(invalid):
			return ""
	var pieces := suffix.split("/", true)
	var current := drive + "/"
	for piece in pieces:
		if piece.is_empty() or piece == "." or piece == ".." or piece.ends_with(".") or piece.ends_with(" "):
			return ""
		var directory := DirAccess.open(current)
		if directory == null or directory.is_link(piece):
			return ""
		current = current.path_join(piece)
	return current if FileAccess.file_exists(current) else ""


# stderrを独立に読み、長文や入力パスをUIやログに返さない。
func _drain_diagnostic() -> bool:
	for chunk_index in 2:
		var bytes := _stderr.get_buffer(4096)
		if bytes.is_empty():
			return true
		if not _record_diagnostic(bytes.size()):
			return false
	return true


# stderrは実データを保存せず、有界なサイズと一般化した失敗理由だけ保持する。
func _record_diagnostic(amount: int) -> bool:
	_diagnostic_bytes += amount
	if _diagnostic_bytes <= MAX_DIAGNOSTIC_BYTES:
		return true
	_diagnostic_bytes = MAX_DIAGNOSTIC_BYTES
	_set_failure(&"diagnostic_limit")
	return false


# 一度に少量だけ読み、満杯ではパイプに自然に待ってもらう。
func pump() -> void:
	if _state != &"reading" or _pid <= 0 or not _drain_diagnostic():
		return
	if _frames.size() >= MAX_FRAMES:
		_last_progress_msec = Time.get_ticks_msec()
		return
	var deadline := Time.get_ticks_usec() + MAX_PUMP_USEC
	var remaining := MAX_PUMP_BYTES
	for attempt in MAX_PUMP_READS:
		if remaining <= 0 or _frames.size() >= MAX_FRAMES or Time.get_ticks_usec() >= deadline:
			break
		var want := mini(mini(MAX_CHUNK_BYTES, remaining), _frame_bytes - _partial.size())
		var bytes := _stdout.get_buffer(want)
		if bytes.is_empty():
			# Windowsの非ブロッキングpipeは空と短い読みを同じエラーにする。
			# 子の終了を取得してもう一度だけ空を確かめ、最後の書込みとの競争を避ける。
			if not OS.is_process_running(_pid):
				bytes = _stdout.get_buffer(want)
				if bytes.is_empty():
					if _drain_diagnostic():
						_on_eof(OS.get_process_exit_code(_pid))
					return
			else:
				break
		_append_bytes(bytes)
		remaining -= bytes.size()
		_last_progress_msec = Time.get_ticks_msec()
	if Time.get_ticks_msec() - _last_progress_msec >= MAX_STALL_MSEC:
		_set_failure(&"timeout")


# 現在の1枠を埋める。完成前にキューへ渡さず、RGBなどへのコピーは作らない。
func _append_bytes(bytes: PackedByteArray) -> void:
	_partial.append_array(bytes)
	if _partial.size() == _frame_bytes:
		_frames.push_back(_partial)
		_partial = PackedByteArray()
		_decoded += 1


# 利用可能な最古の1枚を譲り渡す。空のときは空辞書を返す。
func take_frame() -> Dictionary:
	if _frames.is_empty():
		return {}
	if _frames.size() == MAX_FRAMES and _state == &"reading":
		_last_progress_msec = Time.get_ticks_msec()
	var pixels: PackedByteArray = _frames.pop_front()
	var index := _delivered
	_delivered += 1
	return {"index": index, "size": _size, "format": PIXEL_FORMAT, "pixels": pixels}


# 利用者に映像データではなく読み取り状況だけを伝える。
func stats() -> Dictionary:
	return {
		"state": _state,
		"failure": _failure,
		"frame_bytes": _frame_bytes,
		"queued_frames": _frames.size(),
		"pending_bytes": _partial.size(),
		"buffered_bytes": _frames.size() * _frame_bytes + _partial.size(),
		"decoded_frames": _decoded,
		"diagnostic_bytes": _diagnostic_bytes,
		"exit_code": _exit_code,
	}


# 取りやめ後に旧フレームが別の時刻へ漏れないよう、保有分を全部手放す。
func cancel() -> void:
	_release_owned()
	_frames.clear()
	_partial = PackedByteArray()
	_state = &"cancelled"
	_failure = &""


# 子終了・空読みが両方確認できたときだけ、境界上のEOFを確定する。
func _on_eof(code: int) -> void:
	_exit_code = code
	if code != 0:
		_set_failure(&"decoder_exit")
	elif not _partial.is_empty():
		_set_failure(&"partial_frame")
	else:
		_state = &"eof"
		_release_owned()


# 異常終了では途中データも未使用フレームも破棄する。
func _set_failure(reason: StringName) -> void:
	_failure = reason
	_state = &"error"
	_frames.clear()
	_partial = PackedByteArray()
	_release_owned()


# この部品が取得したPIDを一度だけ手放す。終了済みでもWindows側の管理ハンドルを片付ける。
func _release_owned() -> void:
	if _pid > 0:
		var owned := _pid
		_pid = 0
		# Godot管理表で生存または終了を確認できないPIDを、Windowsの一般PID検索に渡さない。
		if OS.is_process_running(owned) or OS.get_process_exit_code(owned) != -1:
			OS.kill(owned)
		if _active_pid == owned:
			_active_pid = 0
	if _stdout != null:
		_stdout.close()
		_stdout = null
	if _stderr != null:
		_stderr.close()
		_stderr = null


# 所有者が明示的に止めなかった場合も、自分の子だけを残さない。
func _notification(what: int) -> void:
	if what != NOTIFICATION_PREDELETE or _pid <= 0:
		return
	# RefCounted破棄中はself経由のGDScriptメソッド呼出しができない。
	# 生きていたときに取得した要素だけを直接解放し、FileAccessの参照は自然に破棄する。
	var owned := _pid
	_pid = 0
	if OS.is_process_running(owned) or OS.get_process_exit_code(owned) != -1:
		OS.kill(owned)
	if _active_pid == owned:
		_active_pid = 0
