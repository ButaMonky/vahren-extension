# ローカルの圧縮映像から、必要な箇所だけを固定寸法のYUV420pで取り出す独立部品。
# 一つの所有スレッドがopen・pump・take_frame・cancelを呼ぶ。画面・音声・保存とは接続しない。
extends RefCounted

const PIXEL_FORMAT := &"yuv420p"
const ALPHA_FORMAT := &"yuva420p"
const AlphaNut := preload("cutscene_video_nut_packet.gd")
const MAX_ALPHA_FRAMES := 2
const MAX_ALPHA_TIME_USEC := 1000000000000000
const MAX_WEBM_HEADER := 4096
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
static var _alpha_generation_counter := 0
# 終了を確認できなかった透過子がいる場合、新しい透過セッションだけを保留する。
static var _alpha_exit_unconfirmed := false
var _pid := 0
var _stdout: FileAccess
var _stderr: FileAccess
var _state := &"idle"
var _failure := &""
var _size := Vector2i.ZERO
var _frame_bytes := 0
var _frames: Array = []
var _alpha := false
var _nut: Variant = null
var _generation := 0
var _alpha_stop_pending := false
var _alpha_stop_started_msec := 0
var _alpha_stop_result: StringName = &"cancelled"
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

	_alpha = false
	_nut = null
	_begin_read(output_size, (output_size.x * output_size.y * 3) >> 1)
	var args := PackedStringArray([
		"-nostdin", "-hide_banner", "-loglevel", "error", "-nostats", "-xerror",
		"-max_alloc", "67108864", "-filter_threads", "1",
		"-probesize", "1048576", "-analyzeduration", "2000000", "-max_pixels", "2304000",
		"-ss", String.num(start_seconds, 6), "-threads", "1", "-c:v", "h264", "-noautorotate",
		"-f", "mov", "-enable_drefs", "0", "-use_absolute_path", "0",
		"-protocol_whitelist", "file,pipe", "-i", source, "-map", "0:V:0", "-an", "-sn", "-dn",
		"-vf", "scale=%d:%d:flags=fast_bilinear" % [output_size.x, output_size.y],
		"-fps_mode", "passthrough", "-pix_fmt", "yuv420p", "-threads:v", "1", "-c:v", "rawvideo",
		"-f", "rawvideo", "pipe:1"
	])
	return _launch_owned(ffmpeg, args)


# 圧縮素材の元PTSと実αを同じ標準NUTパケットから読む独立入口。
func open_alpha_webm(source_path: String, expected_size: Vector2i, executable: String, container_start_us: int,
		video_start_us: int, target_media_us: int, preroll_media_us: int) -> Error:
	return _open_alpha_webm(source_path, expected_size, executable, container_start_us,
		video_start_us, target_media_us, preroll_media_us, false)


# 新先読みキューではdemuxのキーフレームから読み、選択は元PTSを持つ所有者へ任せる。
func open_alpha_webm_keyframe(source_path: String, expected_size: Vector2i, executable: String, container_start_us: int,
		video_start_us: int, target_media_us: int, preroll_media_us: int) -> Error:
	return _open_alpha_webm(source_path, expected_size, executable, container_start_us,
		video_start_us, target_media_us, preroll_media_us, true)


@warning_ignore("integer_division")
func _open_alpha_webm(source_path: String, expected_size: Vector2i, executable: String, container_start_us: int,
		video_start_us: int, target_media_us: int, preroll_media_us: int, scan_keyframe: bool) -> Error:
	if OS.get_name() != "Windows":
		return ERR_UNAVAILABLE
	if _active_pid > 0 or _pid > 0 or _alpha_exit_unconfirmed:
		return ERR_BUSY
	if container_start_us < 0 or video_start_us < container_start_us or preroll_media_us < 0 \
			or target_media_us < preroll_media_us or video_start_us > MAX_ALPHA_TIME_USEC \
			or target_media_us > MAX_ALPHA_TIME_USEC - video_start_us:
		return ERR_INVALID_PARAMETER
	if expected_size.x < 2 or expected_size.y < 2 or expected_size.x > MAX_SIZE.x or expected_size.y > MAX_SIZE.y \
			or (expected_size.x & 1) != 0 or (expected_size.y & 1) != 0 \
			or source_path.get_extension().to_lower() != "webm" or executable.get_file().to_lower() != "ffmpeg.exe":
		return ERR_INVALID_PARAMETER
	var source := _checked_system_file(source_path)
	var ffmpeg := _checked_system_file(executable)
	if source.is_empty() or ffmpeg.is_empty():
		return ERR_FILE_BAD_PATH
	var input := FileAccess.open(source, FileAccess.READ)
	if input == null:
		return ERR_FILE_CANT_OPEN
	var input_bytes := input.get_length()
	if input_bytes <= 0 or input_bytes > MAX_SOURCE_BYTES:
		input.close()
		return ERR_INVALID_PARAMETER
	var header := input.get_buffer(mini(input_bytes, MAX_WEBM_HEADER))
	input.close()
	if not _has_webm_doctype(header):
		return ERR_FILE_UNRECOGNIZED
	var relative_us := video_start_us + preroll_media_us - container_start_us
	var relative_seek := "%d.%06d" % [relative_us / 1000000, relative_us % 1000000]
	var args := PackedStringArray([
		"-nostdin", "-hide_banner", "-loglevel", "error", "-nostats", "-xerror",
		"-max_alloc", "67108864", "-filter_threads", "1",
		"-probesize", "1048576", "-analyzeduration", "2000000", "-max_pixels", "2304000",
		"-copyts", "-noautorotate", "-ss", relative_seek, "-threads", "1", "-c:v", "libvpx-vp9",
		"-protocol_whitelist", "file,pipe", "-i", source, "-map", "0:V:0", "-an", "-sn", "-dn",
		"-map_metadata", "-1", "-map_chapters", "-1", "-threads:v", "1", "-c:v", "rawvideo",
		"-noautoscale", "-pix_fmt", "+yuva420p", "-enc_time_base", "demux", "-fps_mode", "passthrough",
		"-avoid_negative_ts", "disabled", "-flush_packets", "1", "-f", "nut", "-write_index", "0", "pipe:1"
	])
	if scan_keyframe:
		args.insert(args.find("-ss"), "-noaccurate_seek")
	_alpha = true
	_nut = AlphaNut.new(expected_size)
	_alpha_generation_counter += 1
	_generation = _alpha_generation_counter
	_begin_read(expected_size, (expected_size.x * expected_size.y * 5) >> 1)
	return _launch_owned(ffmpeg, args)


# どちらの形式も、同じ一つの画素組立と完成キューを初期化する。
func _begin_read(output_size: Vector2i, packet_bytes: int) -> void:
	_frames.clear()
	_partial = PackedByteArray()
	_frame_bytes = packet_bytes
	_size = output_size
	_decoded = 0
	_delivered = 0
	_diagnostic_bytes = 0
	_exit_code = -1
	_failure = &""
	_state = &"reading"


# シェルを使わず、新規子を取得し、子に属するパイプだけを管理する。
func _launch_owned(ffmpeg: String, args: PackedStringArray) -> Error:
	var child := OS.execute_with_pipe(ffmpeg, args, false)
	_pid = int(child.get("pid", 0))
	_stdout = child.get("stdio") as FileAccess
	_stderr = child.get("stderr") as FileAccess
	if _alpha and _pid > 0:
		_active_pid = _pid # 透過の失敗停止でも退出を観測するまで所有する。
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


# 先頭EBMLヘッダーの正規DocTypeだけを検査する。タグを探して本体を走査しない。
static func _has_webm_doctype(header: PackedByteArray) -> bool:
	if header.size() < 5 or header.slice(0, 4).hex_encode() != "1a45dfa3":
		return false
	var outer := _webm_size(header, 4, header.size())
	if outer.x < 0 or outer.x > header.size() - outer.y:
		return false
	var offset := outer.y
	var end := offset + outer.x
	var found := false
	while offset < end:
		var id_width := _webm_vint_width(int(header[offset]), 4)
		if id_width <= 0 or id_width > end - offset:
			return false
		var is_doctype := id_width == 2 and header[offset] == 0x42 and header[offset + 1] == 0x82
		var element := _webm_size(header, offset + id_width, end)
		if element.x < 0 or element.x > end - element.y:
			return false
		if is_doctype:
			if found or element.x != 4 or header.slice(element.y, element.y + 4).hex_encode() != "7765626d":
				return false
			found = true
		offset = element.y + element.x
	return found


# 範囲内で完結したEBMLのサイズだけを使う。未知サイズを素材として採用しない。
static func _webm_size(header: PackedByteArray, offset: int, end: int) -> Vector2i:
	if offset >= end:
		return Vector2i(-1, -1)
	var width := _webm_vint_width(int(header[offset]), 8)
	if width <= 0 or width > end - offset:
		return Vector2i(-1, -1)
	var value := int(header[offset]) & (255 >> width)
	var unknown := value == (255 >> width)
	for i in range(1, width):
		value = (value << 8) | int(header[offset + i])
		unknown = unknown and header[offset + i] == 255
		if value > MAX_WEBM_HEADER:
			return Vector2i(-1, -1)
	return Vector2i(-1, -1) if unknown else Vector2i(value, offset + width)


# EBMLの先頭の1bitを使って整数やIDのバイト幅を決める。
static func _webm_vint_width(first: int, limit: int) -> int:
	for index in limit:
		if (first & (128 >> index)) != 0:
			return index + 1
	return 0


# ストリーム種別に応じ、組立を含む同じキューの上限を返す。
func _queue_limit() -> int:
	return MAX_ALPHA_FRAMES if _alpha else MAX_FRAMES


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
	_pump_with_limit(_queue_limit())


# 独立キューの所有者が、手元に残せる枠数だけを渡す。既存の pump() は従来どおり。
func pump_with_slot_limit(slot_limit: int) -> Error:
	if slot_limit < 0 or slot_limit > _queue_limit():
		return ERR_INVALID_PARAMETER
	if slot_limit == 0 and not _alpha_stop_pending:
		if _state == &"reading":
			_last_progress_msec = Time.get_ticks_msec()
		return OK
	_pump_with_limit(slot_limit)
	return OK


func _pump_with_limit(slot_limit: int) -> void:
	if _alpha_stop_pending:
		_poll_alpha_stop()
		return
	if _state != &"reading" or _pid <= 0 or not _drain_diagnostic():
		return
	if _frames.size() >= slot_limit:
		_last_progress_msec = Time.get_ticks_msec()
		return
	var deadline := Time.get_ticks_usec() + MAX_PUMP_USEC
	var remaining := MAX_PUMP_BYTES
	for attempt in MAX_PUMP_READS:
		if remaining <= 0 or _frames.size() >= slot_limit or Time.get_ticks_usec() >= deadline:
			break
		var requested := _frame_bytes - _partial.size()
		if _alpha:
			var header_bytes: int = _nut.wanted_header_bytes()
			if header_bytes > 0:
				requested = header_bytes
		var want := mini(mini(MAX_CHUNK_BYTES, remaining), requested)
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
		if _state != &"reading":
			return
		remaining -= bytes.size()
		_last_progress_msec = Time.get_ticks_msec()
	if Time.get_ticks_msec() - _last_progress_msec >= MAX_STALL_MSEC:
		_set_failure(&"timeout")


# 現在の1枠を埋める。完成前にキューへ渡さず、RGBなどへのコピーは作らない。
func _append_bytes(bytes: PackedByteArray) -> void:
	if _alpha and int(_nut.wanted_header_bytes()) > 0:
		if _nut.consume_header(bytes) != OK:
			_set_failure(&"alpha_packet_header")
		return
	_partial.append_array(bytes)
	if _partial.size() != _frame_bytes:
		return
	if _alpha:
		var frame: Dictionary = _nut.packet_meta()
		if int(frame.get("bytes", -1)) != _frame_bytes or _nut.finish_packet(_partial.size()) != OK:
			_set_failure(&"alpha_packet_size")
			return
		frame.erase("bytes")
		frame["pixels"] = _partial
		frame["generation"] = _generation
		_frames.push_back(frame)
	else:
		_frames.push_back(_partial)
	_partial = PackedByteArray()
	_decoded += 1


# 利用可能な最古の1枚を譲り渡す。空のときは空辞書を返す。
func take_frame() -> Dictionary:
	if _frames.is_empty():
		return {}
	if _frames.size() == _queue_limit() and _state == &"reading":
		_last_progress_msec = Time.get_ticks_msec()
	var index := _delivered
	_delivered += 1
	if _alpha:
		var frame: Dictionary = _frames.pop_front()
		frame["index"] = index
		frame["size"] = _size
		frame["format"] = ALPHA_FORMAT
		return frame
	var pixels: PackedByteArray = _frames.pop_front()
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
	if _alpha:
		if not _alpha_stop_pending and _failure != &"stop_unconfirmed":
			_begin_alpha_stop(&"cancelled", &"")
		return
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
	elif not _partial.is_empty() or (_alpha and not _nut.at_boundary()):
		_set_failure(&"partial_frame")
	else:
		_state = &"eof"
		_release_owned()


# 異常終了では途中データも未使用フレームも破棄する。
func _set_failure(reason: StringName) -> void:
	if _alpha:
		_begin_alpha_stop(&"error", reason)
		return
	_failure = reason
	_state = &"error"
	_frames.clear()
	_partial = PackedByteArray()
	_release_owned()


# 透過の取消・失敗では見えている世代をすぐ破棄し、先に所有パイプを閉じる。
func _begin_alpha_stop(terminal_state: StringName, reason: StringName) -> void:
	_frames.clear()
	_partial = PackedByteArray()
	_nut = null
	_failure = reason
	_alpha_stop_result = terminal_state
	if _pid <= 0:
		_state = terminal_state
		_release_owned()
		return
	_state = &"stopping"
	_alpha_stop_pending = true
	_alpha_stop_started_msec = Time.get_ticks_msec()
	if _stdout != null:
		_stdout.close()
		_stdout = null
	_poll_alpha_stop()


# 同じ所有handleの実退出を確認してからだけ再開する。期限中は他の子を起動しない。
func _poll_alpha_stop() -> void:
	var code := OS.get_process_exit_code(_pid)
	if code != -1:
		_exit_code = code
		_state = _alpha_stop_result
		_alpha_stop_pending = false
		_release_owned()
		return
	if _stderr != null:
		_diagnostic_bytes = mini(MAX_DIAGNOSTIC_BYTES, _diagnostic_bytes + _stderr.get_buffer(4096).size())
	if Time.get_ticks_msec() - _alpha_stop_started_msec >= MAX_STALL_MSEC:
		_alpha_stop_pending = false
		_alpha_exit_unconfirmed = true
		_state = &"error"
		_failure = &"stop_unconfirmed"
		_release_owned() # 既存の停止要求。終了確認の代わりにはしない。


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
	if _alpha:
		if _stdout != null:
			_stdout.close()
		if OS.get_process_exit_code(_pid) == -1:
			_alpha_exit_unconfirmed = true
	var owned := _pid
	_pid = 0
	if OS.is_process_running(owned) or OS.get_process_exit_code(owned) != -1:
		OS.kill(owned)
	if _active_pid == owned:
		_active_pid = 0
