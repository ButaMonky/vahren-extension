# 編集レイヤーへ直接置く、通常PCM16 WAVだけを先行準備する。
# 1回の準備は有界で、場面・再生ノード・履歴や保存形式に触れない。
extends RefCounted

const Reader := preload("cutscene_visible_wav_waveform.gd")

const PCM_LIMIT := 32 * 1024 * 1024
const MAX_SECONDS := 600.0
const WAV_HEADER := 44


# ファイルが閉じられたり差し替えられたりした結果を、同じ素材の扱いにしない。
func matches_source(path: String, prepared: Dictionary) -> bool:
	if prepared.is_empty() or resolved(path) != prepared.get("source", ""):
		return false
	var file := FileAccess.open(path, FileAccess.READ)
	return file != null and file.get_length() == int(prepared.get("size", -1)) \
		and FileAccess.get_modified_time(path) == int(prepared.get("mtime", -1))


# 先頭が見えていない素材も、そのときに必要な窓だけを読み取る。
# 対象外・失敗・取消は空で返し、従来の処理を継続できるようにする。
func prepare(path: String, view: Dictionary, previous := {}, cancelled := Callable(), allow_new_stream := true) -> Dictionary:
	var full_path := resolved(path)
	if not _valid_view(view) or _cancelled(cancelled) or full_path.get_extension().to_lower() != "wav":
		return {}
	# リポジトリ内の Godot インポート設定を迂回しない。
	if path.begins_with("res://") or ProjectSettings.localize_path(full_path).begins_with("res://"):
		return {}
	var f := FileAccess.open(full_path, FileAccess.READ)
	if f == null:
		return {}
	var size := f.get_length()
	var stamp := FileAccess.get_modified_time(full_path)
	if size <= WAV_HEADER or size - WAV_HEADER > PCM_LIMIT or stamp == 0:
		return {}
	var reader := Reader.new()
	var info := reader.read_peaks(full_path, 0, 0, 1)
	if info.error != OK or info.header_bytes_read != WAV_HEADER or info.channels < 1 \
			or info.sample_rate < 8000 or info.sample_rate > 96000 \
			or info.frame_count < 1 or info.frame_count * info.channels * 2 != size - WAV_HEADER:
		return {}
	var seconds := float(info.frame_count) / info.sample_rate
	if seconds > MAX_SECONDS:
		return {}
	var start := clampi(floori(clampf(float(view.first), 0.0, seconds) * info.sample_rate), 0, info.frame_count)
	var stop := clampi(ceili(clampf(float(view.end), 0.0, seconds) * info.sample_rate), 0, info.frame_count)
	var columns := int(view.columns)
	if stop <= start or stop - start > Reader.MAX_WINDOW_FRAMES or _cancelled(cancelled):
		return {}
	var same: bool = previous.get("source", "") == full_path and int(previous.get("size", -1)) == size \
		and int(previous.get("mtime", -1)) == stamp and previous.get("stream") is AudioStreamWAV
	if same and int(previous.get("first", -1)) == start and int(previous.get("end", -1)) == stop \
			and int(previous.get("columns", -1)) == columns and previous.get("peaks") != null:
		var reused := previous.duplicate()
		reused.pcm_read = 0
		reused.reused = true
		return reused
	if not same and not allow_new_stream:
		return {}
	var peaks := reader.read_peaks(full_path, start, stop, columns)
	if peaks.error != OK or peaks.minima.is_empty() or _cancelled(cancelled):
		return {}
	var stream: AudioStreamWAV = previous.stream if same else null
	var read_bytes := peaks.pcm_bytes_read
	if stream == null:
		# 44バイトヘッダーの典型的WAVだけなので、データは再変換なしで元のPCMを渡せる。
		f.seek(WAV_HEADER)
		var payload := f.get_buffer(size - WAV_HEADER)
		if payload.size() != size - WAV_HEADER or _cancelled(cancelled):
			return {}
		stream = AudioStreamWAV.new()
		stream.format = AudioStreamWAV.FORMAT_16_BITS
		stream.stereo = info.channels == 2
		stream.mix_rate = info.sample_rate
		stream.data = payload
		read_bytes += payload.size()
	# 同名ファイル更新が途中で起きた場合、準備途中の資源や波形は渡さない。
	var next := {"source": full_path, "size": size, "mtime": stamp, "stream": stream, "seconds": seconds,
		"peaks": peaks, "first": start, "end": stop, "columns": columns, "pcm_read": read_bytes, "reused": false}
	return next if not _cancelled(cancelled) and matches_source(full_path, next) else {}


# 秒の指定は有限で、列数はReaderの安全範囲内であること。
func _valid_view(view: Dictionary) -> bool:
	var start: Variant = view.get("first")
	var stop: Variant = view.get("end")
	var columns: Variant = view.get("columns")
	return (start is int or start is float) and (stop is int or stop is float) \
		and is_finite(float(start)) and is_finite(float(stop)) and float(start) >= 0.0 \
		and float(stop) > float(start) and columns is int and columns >= 1 and columns <= Reader.MAX_COLUMNS


func _cancelled(cancelled: Callable) -> bool:
	return cancelled.is_valid() and bool(cancelled.call())


static func resolved(path: String) -> String:
	return ProjectSettings.globalize_path(path).replace("\\", "/").simplify_path()

# 段パネルの別窓化で外れる時も、読み取り完了をUIスレッドで待たない。
class RetiredView extends RefCounted:
	var _thread: Thread
	var _reader: RefCounted

	# 合流が済むまで実行枠を保持し、別窓の新しい読み取りを増やさない。
	func running() -> bool:
		return _thread != null

	# 作業部品をスレッドと一緒に保持し、アプリ終了時には作業を回収する。
	func reap(worker: Thread, reader: RefCounted, tree: SceneTree) -> void:
		_thread = worker
		_reader = reader
		var main := tree.root
		main.tree_exiting.connect(_finish, CONNECT_ONE_SHOT)
		while _thread != null and _thread.is_alive():
			var timer := tree.create_timer(0.05)
			timer.set_meta(&"wav_retire", self)
			await timer.timeout
		if _thread != null:
			main.tree_exiting.disconnect(_finish)
			_finish()

	func _finish() -> void:
		if _thread != null:
			_thread.wait_to_finish()
		_thread = null
		_reader = null
