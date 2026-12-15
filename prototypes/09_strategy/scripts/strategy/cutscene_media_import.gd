# GIF や短い動画を、既存のコマ送り帯と音声帯で再生できる素材へ変換する。
# 読み取りと変換だけを行うため、ワーカースレッドから呼び出せる。
extends RefCounted

const FrameClip := preload("res://scripts/strategy/cutscene_frame_clip.gd")
const INPUT_FORMATS := {
	"gif": "gif", "mp4": "mov", "webm": "matroska", "mov": "mov", "ogv": "ogg", "mkv": "matroska",
	"avi": "avi", "divx": "avi", "wmv": "asf", "asf": "asf", "flv": "flv", "f4v": "mov",
	"3gp": "mov", "3g2": "mov", "m4v": "mov", "mpg": "mpeg", "mpeg": "mpeg", "vob": "mpeg",
	"ts": "mpegts", "mts": "mpegts", "m2ts": "mpegts", "m2t": "mpegts", "m1v": "mpegvideo",
	"m2v": "mpegvideo", "mxf": "mxf", "dv": "dv", "rm": "rm", "rmvb": "rm",
}
const IMPORT_ROOT := "user://cutscene_imports"
const FOLDER_PREFIX := "clip_"
const MARKER := ".cutscene-import"
const MAX_INPUT_BYTES := 64 * 1024 * 1024
const MAX_RGBA_BYTES := 256 * 1024 * 1024
const MAX_SIDE := 1920
const MAX_FRAMES := 900
const MAX_SECONDS := 30.0
const PCM_BYTES_PER_SECOND := 48000 * 2 * 2
const PCM_WAV_HEADER_BYTES := 44
const PROCESS_TIMEOUT_MS := 30000
const MAX_PROCESS_OUTPUT_BYTES := 2 * 1024 * 1024
const PIPE_READ_BYTES := 8192
const CANCEL_PROBLEM := "取り込みを中止しました。"
const LIMIT_PROBLEM := "取り込み上限を超えています（64 MiB、幅・高さ各1920、30秒、900コマ、展開後256 MiBまで）。"
const DECODE_PROBLEM := "素材を読み取れません。ファイルの形式や破損を確認してください。"


# 元ファイルの寸法を確認してから展開し、揃った素材と再生時間を返す。
static func read(source: String, is_cancelled := Callable()) -> Dictionary:
	if _is_cancelled(is_cancelled):
		return _failure(CANCEL_PROBLEM)
	var extension := source.get_extension().to_lower()
	if not INPUT_FORMATS.has(extension):
		return _failure("この形式は取り込めません。")
	var path := ProjectSettings.globalize_path(source).simplify_path()
	if not path.is_absolute_path() or not FileAccess.file_exists(path):
		return _failure("素材ファイルが見つかりません。")
	var input_bytes := FileAccess.get_size(path)
	if input_bytes <= 0:
		return _failure(DECODE_PROBLEM)
	if input_bytes > MAX_INPUT_BYTES:
		return _failure(LIMIT_PROBLEM)
	var options := _input_options(extension, path)
	var probe_args := PackedStringArray(["-v", "error"])
	probe_args.append_array(options)
	probe_args.append_array(PackedStringArray(["-threads", "1", "-max_pixels", str(MAX_SIDE * MAX_SIDE),
		"-show_entries", "format=duration:stream=index,codec_type,codec_name,width,height,duration,nb_frames,avg_frame_rate,sample_rate:stream_disposition=attached_pic:stream_tags=alpha_mode",
		"-of", "json", "-i", path]))
	var probe := _run("ffprobe", probe_args, false, is_cancelled)
	if not probe.problem.is_empty():
		return _failure(probe.problem)
	var metadata: Variant = JSON.parse_string(probe.output)
	if not metadata is Dictionary:
		return _failure(DECODE_PROBLEM)
	var video := _stream(metadata, "video")
	if video.is_empty():
		return _failure("映像のある素材を選んでください。")
	var audio := _stream(metadata, "audio")
	var width := int(video.get("width", 0))
	var height := int(video.get("height", 0))
	if width <= 0 or height <= 0:
		return _failure(DECODE_PROBLEM)
	if width > MAX_SIDE or height > MAX_SIDE:
		return _failure(LIMIT_PROBLEM)
	@warning_ignore("integer_division")
	var frame_limit := mini(MAX_FRAMES, MAX_RGBA_BYTES / (width * height * 4))
	var container: Dictionary = metadata.get("format", {})
	if _number(container.get("duration")) > MAX_SECONDS \
			or _number(video.get("duration")) > MAX_SECONDS \
			or _number(audio.get("duration")) > MAX_SECONDS \
			or _number(video.get("nb_frames")) > frame_limit:
		return _failure(LIMIT_PROBLEM)

	var folder := _make_folder()
	if folder.is_empty():
		return _failure("変換先フォルダーを作れません。")
	var result := _convert(path, options, folder, video, audio, frame_limit, is_cancelled)
	if _is_cancelled(is_cancelled):
		result = _failure(CANCEL_PROBLEM)
	if not result.problem.is_empty():
		discard(folder)
	# 音声付きの1コマは実機で音声扱いのため、シーン設定を変更しない。
	elif extension != "gif" and (audio.is_empty() or result.clip.frames > 1):
		result.scene_format = _scene_format(video, audio)
	return result


# 取り込み時に作ったフォルダーから、生成したファイルだけを片付ける。
static func discard(folder: String) -> void:
	var root := ProjectSettings.globalize_path(IMPORT_ROOT).simplify_path()
	var path := folder.simplify_path()
	var id := path.get_file()
	if path.get_base_dir() != root or not id.begins_with(FOLDER_PREFIX):
		return
	var suffix := id.trim_prefix(FOLDER_PREFIX)
	if suffix.length() != 32 or not suffix.is_valid_hex_number(false):
		return
	var root_dir := DirAccess.open(root)
	if root_dir == null or root_dir.is_link(id):
		return
	var dir := DirAccess.open(path)
	if dir == null or dir.is_link(MARKER) or not dir.file_exists(MARKER):
		return
	for file in dir.get_files():
		if file == "audio.wav" or (file.begins_with("frame_") and file.get_extension() == "png" \
				and file.get_basename().trim_prefix("frame_").is_valid_int()):
			if dir.remove(file) != OK:
				# Windows は停止直後の変換ファイルを短い間だけ掴んでいることがある。
				OS.delay_msec(25)
				if dir.remove(file) != OK:
					return
	dir.remove(MARKER)
	root_dir.remove(id)


# 拡張子で入力形式を固定する。読める入力プロトコルもローカルファイルに絞る。
static func _input_options(extension: String, path: String) -> PackedStringArray:
	var format: String = INPUT_FORMATS[extension]
	if extension == "m4v":
		# M4V は MP4 コンテナーのほか、MPEG-4 映像だけのファイルにも使われる。
		var file := FileAccess.open(path, FileAccess.READ)
		if file != null and file.get_buffer(3) == PackedByteArray([0x00, 0x00, 0x01]):
			format = "m4v"
	var options := PackedStringArray(["-protocol_whitelist", "file", "-max_streams", "16",
		"-probesize", "8388608", "-analyzeduration", "5000000", "-max_probe_packets", "512",
		"-max_alloc", "67108864",
		"-f", format])
	if extension == "gif":
		options.append_array(PackedStringArray(["-ignore_loop", "1", "-min_delay", "1"]))
	return options


# シーンの設定欄は文字列。変換後の音声周波数ではなく元動画の値を渡す。
static func _scene_format(video: Dictionary, audio: Dictionary) -> Dictionary:
	var settings := {"width": str(int(video.width)), "height": str(int(video.height))}
	var ratio := str(video.get("avg_frame_rate", "")).split("/")
	if ratio.size() == 2 and _number(ratio[1]) > 0.0:
		var rate := _number(ratio[0]) / _number(ratio[1])
		if is_finite(rate) and rate >= 0.0005:
			settings.rate = String.num(rate, 3).trim_suffix(".0")
	var frequency := int(audio.get("sample_rate", 0))
	if frequency > 0:
		settings.audio = str(frequency)
	return settings


# 動画に付いたジャケット画像は映像帯に使わない。
static func _stream(metadata: Dictionary, kind: String) -> Dictionary:
	for stream: Dictionary in metadata.get("streams", []):
		var disposition: Dictionary = stream.get("disposition", {})
		if stream.get("codec_type") == kind and disposition.get("attached_pic", 0) == 0:
			return stream
	return {}


# 同時に取り込む素材同士が上書きしないように、毎回別のフォルダーを作る。
static func _make_folder() -> String:
	var root := ProjectSettings.globalize_path(IMPORT_ROOT)
	if DirAccess.make_dir_recursive_absolute(root) != OK:
		return ""
	var nonce := Crypto.new().generate_random_bytes(16)
	if nonce.size() != 16:
		return ""
	var path := root.path_join(FOLDER_PREFIX + nonce.hex_encode())
	if DirAccess.make_dir_absolute(path) != OK:
		return ""
	var marker := FileAccess.open(path.path_join(MARKER), FileAccess.WRITE)
	if marker == null:
		DirAccess.remove_absolute(path)
		return ""
	marker.close()
	return path


# 描画素材と時刻を同じ映像デコードから取り出す。
static func _convert(path: String, options: PackedStringArray, folder: String,
		video: Dictionary, audio: Dictionary, frame_limit: int, is_cancelled: Callable) -> Dictionary:
	var common := PackedStringArray(["-hide_banner", "-nostdin", "-nostats", "-xerror",
		"-copyts", "-start_at_zero"])
	common.append_array(options)
	common.append_array(PackedStringArray(["-err_detect", "explode", "-threads", "1"]))
	var args := common.duplicate()
	args.append_array(PackedStringArray(["-loglevel", "info", "-filter_threads", "1",
		"-max_pixels", str(MAX_SIDE * MAX_SIDE)]))
	var decoder := _alpha_decoder(video)
	if not decoder.is_empty():
		args.append_array(PackedStringArray(["-c:v", decoder]))
	args.append_array(PackedStringArray(["-i", path, "-map", "0:%d" % int(video.index),
		"-vf", "sidedata=mode=delete,showinfo=checksum=0", "-fps_mode", "passthrough",
		"-c:v", "png", "-pix_fmt", "rgba", "-threads", "1", "-start_number", "1",
		"-frames:v", str(frame_limit + 1), "-t", str(MAX_SECONDS + 1.0),
		folder.replace("%", "%%").path_join("frame_%06d.png")]))
	var decode := _run("ffmpeg", args, true, is_cancelled)
	if not decode.problem.is_empty():
		return _failure(decode.problem)
	var dir := DirAccess.open(folder)
	var files := dir.get_files() if dir != null else PackedStringArray()
	var marker_index := files.find(MARKER)
	if marker_index >= 0:
		files.remove_at(marker_index)
	if files.size() > frame_limit:
		return _failure(LIMIT_PROBLEM)
	var timing := _timing(decode.output, files.size(), video)
	if timing.is_empty():
		return _failure(DECODE_PROBLEM)
	if timing.duration > MAX_SECONDS + 0.000001:
		return _failure(LIMIT_PROBLEM)

	var images: Array[Dictionary] = []
	var rgba_bytes := 0
	var size := Vector2i.ZERO
	for frame in files:
		if _is_cancelled(is_cancelled):
			return _failure(CANCEL_PROBLEM)
		var source := folder.path_join(frame)
		var frame_size := _png_size(source)
		if frame_size.x <= 0 or frame_size.y <= 0:
			return _failure(DECODE_PROBLEM)
		rgba_bytes += frame_size.x * frame_size.y * 4
		if frame_size.x > MAX_SIDE or frame_size.y > MAX_SIDE or rgba_bytes > MAX_RGBA_BYTES:
			return _failure(LIMIT_PROBLEM)
		if images.is_empty():
			size = frame_size
		images.append({"source": source})

	var audio_path := ""
	var audio_duration := 0.0
	if not audio.is_empty():
		audio_path = folder.path_join("audio.wav")
		var problem := _convert_audio(common, path, audio_path, int(audio.index), timing.start, is_cancelled)
		if not problem.is_empty():
			return _failure(problem)
		audio_duration = (FileAccess.get_size(audio_path) - PCM_WAV_HEADER_BYTES) / float(PCM_BYTES_PER_SECOND)
	var clip := {"world": "", "id": folder.get_file(), "name": path.get_file(),
		"frames": images.size(), "fps": images.size() / float(timing.duration), "images": images,
		"durations_ms": timing.durations_ms, "tags": {}, "foot": [size.x * 0.5, size.y * 0.5]}
	if not FrameClip.valid(clip):
		return _failure(DECODE_PROBLEM)
	return {"problem": "", "clip": clip, "duration": timing.duration, "audio": audio_path,
		"folder": folder, "rgba_bytes": rgba_bytes, "audio_duration": audio_duration}


# WebM の別データとして記録された透過は libvpx で読み込む。
static func _alpha_decoder(video: Dictionary) -> String:
	var tags: Dictionary = video.get("tags", {})
	if str(tags.get("alpha_mode", tags.get("ALPHA_MODE", ""))) != "1":
		return ""
	match video.get("codec_name"):
		"vp8": return "libvpx"
		"vp9": return "libvpx-vp9"
	return ""


# 表示順の時刻差を使い、最終コマはデコーダーが報告した長さを使う。
static func _timing(log_text: String, count: int, video: Dictionary) -> Dictionary:
	if count == 0:
		return {}
	var prefix := "(?m)^\\[Parsed_showinfo_\\d+ @ (?:0x)?[\\da-fA-F]+\\] "
	var config := RegEx.create_from_string(prefix + "config in time_base:\\s*(\\d+)/(\\d+)").search(log_text)
	if config == null or int(config.get_string(1)) < 1 or int(config.get_string(2)) < 1:
		return {}
	var time_base := float(config.get_string(1)) / float(config.get_string(2))
	var line := RegEx.create_from_string(prefix + "n:\\s*(\\d+) pts:\\s*(-?\\d+) pts_time:\\s*\\S+(?:\\s+duration:\\s*(-?\\d+))?")
	var timestamps: Array[int] = []
	var last_duration := 0.0
	for row in line.search_all(log_text):
		var stamp := int(row.get_string(2))
		if int(row.get_string(1)) != timestamps.size() \
				or (not timestamps.is_empty() and stamp <= timestamps[-1]):
			return {}
		timestamps.append(stamp)
		last_duration = int(row.get_string(3)) * time_base
	if timestamps.size() != count:
		return {}
	var elapsed := (timestamps[-1] - timestamps[0]) * time_base
	if last_duration <= 0.0:
		var stream_duration := _number(video.get("duration"))
		if stream_duration > elapsed:
			last_duration = stream_duration - elapsed
		elif count > 1:
			last_duration = (timestamps[-1] - timestamps[-2]) * time_base
		else:
			var rate := str(video.get("avg_frame_rate", "")).split("/")
			if rate.size() == 2 and _number(rate[0]) > 0.0:
				last_duration = _number(rate[1]) / _number(rate[0])
	if last_duration <= 0.0:
		return {}
	var durations: Array[float] = []
	for index in range(1, count):
		durations.append(snappedf((timestamps[index] - timestamps[index - 1]) * time_base * 1000.0, 0.000001))
	durations.append(snappedf(last_duration * 1000.0, 0.000001))
	return {"duration": elapsed + last_duration, "durations_ms": durations, "start": timestamps[0] * time_base}


# 映像の先頭に合わせ、必要なら先頭に無音を加えた PCM WAV を作る。
static func _convert_audio(common: PackedStringArray, path: String, wave: String,
		index: int, video_start: float, is_cancelled: Callable) -> String:
	var args := common.duplicate()
	args.append_array(PackedStringArray(["-loglevel", "error", "-filter_threads", "1",
		"-i", path, "-map", "0:%d" % index, "-map_metadata", "-1",
		"-af", "asetpts=PTS-(%.9f)/TB,aresample=48000:async=1:first_pts=0" % video_start,
		"-ac", "2", "-ar", "48000", "-c:a", "pcm_s16le", "-fflags", "+bitexact",
		"-t", str(MAX_SECONDS + 1.0), wave]))
	var decode := _run("ffmpeg", args, false, is_cancelled)
	if not decode.problem.is_empty():
		return decode.problem
	var size := FileAccess.get_size(wave)
	if size > int(MAX_SECONDS) * PCM_BYTES_PER_SECOND + PCM_WAV_HEADER_BYTES:
		return LIMIT_PROBLEM
	return "" if size > PCM_WAV_HEADER_BYTES else DECODE_PROBLEM


# 生成された PNG の寸法を、コマ全体をメモリに読み込まず調べる。
static func _png_size(path: String) -> Vector2i:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null or file.get_buffer(8) != PackedByteArray([137, 80, 78, 71, 13, 10, 26, 10]):
		return Vector2i.ZERO
	file.big_endian = true
	if file.get_32() != 13 or file.get_buffer(4).get_string_from_ascii() != "IHDR":
		return Vector2i.ZERO
	return Vector2i(file.get_32(), file.get_32())


# FFmpeg の数値欄は未記録時に文字列の N/A になる。
static func _number(value: Variant) -> float:
	var raw := str(value)
	if not raw.is_valid_float():
		return 0.0
	var number := float(raw)
	return number if is_finite(number) else 0.0


# 標準出力と標準エラーを両方空けて、出力が多い場合や応答しない場合は変換を中止する。
static func _run(program: String, args: PackedStringArray, capture_stderr: bool,
		is_cancelled: Callable) -> Dictionary:
	if _is_cancelled(is_cancelled):
		return {"problem": CANCEL_PROBLEM}
	var process := OS.execute_with_pipe(program, args, false)
	if process.is_empty():
		return {"problem": "取り込みには FFmpeg と ffprobe が必要です。PATH を確認してください。"}
	var stdio: FileAccess = process.stdio
	var stderr: FileAccess = process.stderr
	var pid: int = process.pid
	var deadline := Time.get_ticks_msec() + PROCESS_TIMEOUT_MS
	var captured := PackedByteArray()
	var bytes_seen := 0
	while true:
		var running := OS.is_process_running(pid)
		var output := stdio.get_buffer(PIPE_READ_BYTES)
		var errors := stderr.get_buffer(PIPE_READ_BYTES)
		var bytes_read := output.size() + errors.size()
		bytes_seen += bytes_read
		var cancelled := _is_cancelled(is_cancelled)
		if cancelled or bytes_seen > MAX_PROCESS_OUTPUT_BYTES or Time.get_ticks_msec() >= deadline:
			if OS.is_process_running(pid):
				OS.kill(pid)
			if cancelled:
				return {"problem": CANCEL_PROBLEM}
			var reason := "変換に時間がかかりすぎたため中止しました。"
			if bytes_seen > MAX_PROCESS_OUTPUT_BYTES:
				reason = "変換処理の出力が大きすぎるため中止しました。"
			return {"problem": reason}
		captured.append_array(errors if capture_stderr else output)
		if bytes_read == 0:
			if not running:
				break
			OS.delay_msec(5)
	if OS.get_process_exit_code(pid) != 0:
		return {"problem": DECODE_PROBLEM}
	return {"problem": "", "output": captured.get_string_from_utf8()}


# 中止の確認はコールバックが渡されたときだけ行う。
static func _is_cancelled(check: Callable) -> bool:
	return check.is_valid() and bool(check.call())


# 編集側では problem が空のときだけ帯を追加する。
static func _failure(problem: String) -> Dictionary:
	return {"problem": problem, "clip": {}, "duration": 0.0, "audio": "", "folder": ""}
