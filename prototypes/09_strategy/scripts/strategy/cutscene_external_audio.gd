# 追加音声の元素材を同梱デコーダーで開き、PCMをメモリ上にだけ受け取る。
# 既存のWAV、MP3、FLAC、Ogg Vorbisの読み込みは演出側に任せる。
extends RefCounted

const EXTENSIONS := ["aac", "adts", "m4a", "m4b", "opus", "aif", "aiff", "aifc", "caf",
	"wma", "ac3", "eac3", "ec3", "ape", "wv", "au", "snd", "tta"]
const DEMUXERS := {
	"aac": "aac", "adts": "aac", "m4a": "mov", "m4b": "mov",
	"opus": "ogg", "ogg": "ogg", "aif": "aiff", "aiff": "aiff", "aifc": "aiff",
	"caf": "caf", "wma": "asf", "ac3": "ac3", "eac3": "eac3", "ec3": "eac3",
	"ape": "ape", "wv": "wv", "au": "au", "snd": "au", "tta": "tta",
}
const RATE := 48000
const FRAME_BYTES := 4
const MAX_FRAMES := RATE * 60 * 10
const MAX_INPUT_BYTES := 256 * 1024 * 1024
const BLOCK_BYTES := 16 * 1024
const DEADLINE_MS := 30_000
const MISSING_PROBLEM := "追加音声のデコーダーが見つかりません。配布ZIP一式を展開してください。"


# .oggは先頭ページの最初のパケットがOpusの識別ヘッダーのときだけ扱う。
static func handles(path: String) -> bool:
	var ext := path.get_extension().to_lower()
	if ext != "ogg":
		return ext in EXTENSIONS
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return false
	var header := file.get_buffer(27)
	if header.size() != 27 or header.slice(0, 4).get_string_from_ascii() != "OggS":
		return false
	var segments := int(header[26])
	if header[4] != 0 or (int(header[5]) & 3) != 2 or segments == 0:
		return false
	var lacing := file.get_buffer(segments)
	return lacing.size() == segments and lacing[0] >= 8 and file.get_buffer(8).get_string_from_ascii() == "OpusHead"


# 元のファイルを指定方式で読み、下見用PCMまたは検査用のフレーム数を返す。
static func decode(path: String, keep_pcm: bool, cancelled := Callable()) -> Dictionary:
	if not handles(path):
		return _failed("この種類の追加音声は読み込めません。")
	var source := ProjectSettings.globalize_path(path)
	if not source.is_absolute_path():
		return _failed("音声素材の場所を確認できません。")
	var file := FileAccess.open(source, FileAccess.READ)
	if file == null or file.get_length() == 0:
		return _failed("音声素材を開けません。")
	if file.get_length() > MAX_INPUT_BYTES:
		return _failed("音声素材が256 MiBを超えています。")
	file.close()
	if cancelled.is_valid() and cancelled.call():
		return _failed("音声の読み込みを中止しました。")

	var binary := _decoder_path()
	if binary.is_empty():
		return _failed(MISSING_PROBLEM)
	var demuxer: String = DEMUXERS[path.get_extension().to_lower()]
	var arguments := PackedStringArray(["-hide_banner", "-loglevel", "error", "-nostdin", "-xerror",
		"-max_alloc", "67108864", "-protocol_whitelist", "file", "-max_streams", "16",
		"-probesize", "8388608", "-max_probe_packets", "512", "-threads", "1", "-max_pixels", "16777216",
		"-f", demuxer, "-i", source, "-map", "0:a:0", "-vn", "-sn", "-dn",
		"-ac", "2", "-ar", str(RATE), "-c:a", "pcm_s16le", "-f", "s16le", "pipe:1"])
	var child := OS.execute_with_pipe(binary, arguments, false)
	if child.is_empty():
		return _failed("追加音声のデコーダーを起動できませんでした。")
	return _read_output(child, keep_pcm, cancelled)


# 配布物にデコーダーがあるか、音声を開かず確認する。
static func available() -> bool:
	return not _decoder_path().is_empty()


# 配布作品の同梱パスを使用し、開発時の明示指定も絶対パスに限る。
static func _decoder_path() -> String:
	var binary := OS.get_environment("VAHREN_AUDIO_DECODER")
	if binary.is_empty():
		var executable := "ffmpeg.exe" if OS.get_name() == "Windows" else "ffmpeg"
		binary = ProjectSettings.globalize_path("res://bin/audio_decode/").path_join(executable)
	return binary if binary.is_absolute_path() and FileAccess.file_exists(binary) else ""


# 両方のパイプを止めずに読み、検査時はバイト数だけ合計する。
static func _read_output(child: Dictionary, keep_pcm: bool, cancelled: Callable) -> Dictionary:
	var output: FileAccess = child["stdio"]
	var errors: FileAccess = child["stderr"]
	var pid: int = child["pid"]
	var end_at := Time.get_ticks_msec() + DEADLINE_MS
	var byte_count := 0
	var pcm := PackedByteArray()
	while true:
		if cancelled.is_valid() and cancelled.call():
			OS.kill(pid)
			return _failed("音声の読み込みを中止しました。")
		if Time.get_ticks_msec() >= end_at:
			OS.kill(pid)
			return _failed("音声の読み込みに時間がかかりすぎました。")
		# 終了確認を先にし、終了までに書かれた分を最後まで受け取る。
		var running := OS.is_process_running(pid)
		errors.get_buffer(BLOCK_BYTES)
		var chunk := output.get_buffer(BLOCK_BYTES)
		if not chunk.is_empty():
			byte_count += chunk.size()
			if byte_count > MAX_FRAMES * FRAME_BYTES:
				OS.kill(pid)
				return _failed("音声素材が10分を超えています。")
			if keep_pcm:
				pcm.append_array(chunk)
			continue
		if not running:
			break
		OS.delay_msec(1)
	if OS.get_process_exit_code(pid) != 0 or byte_count == 0 or byte_count % FRAME_BYTES != 0:
		return _failed("音声素材を最後まで読み込めませんでした。")
	@warning_ignore("integer_division")
	var frames := byte_count / FRAME_BYTES
	return {"problem": "", "frames": frames, "pcm": pcm}


# 失敗した出力を下見や検査へ渡さない。
static func _failed(problem: String) -> Dictionary:
	return {"problem": problem, "frames": 0, "pcm": PackedByteArray()}
