# カットシーン向けにPCM16 WAVの表示窓だけを読み、列ごとの符号付き極値を作る。
# タイムライン、描画、再生には依存せず、指定された1ファイルを読み取るだけ。
extends RefCounted

const MAX_COLUMNS := 2048
const MAX_WINDOW_FRAMES := 262144
const MAX_READ_FRAMES := 4096
const MAX_CHUNKS := 128


# 失敗時は波形を公開せず、確認に使った読み取り量はそのまま残す。
class PeakResult extends RefCounted:
	var error: Error = OK
	var minima := PackedInt32Array()
	var maxima := PackedInt32Array()
	var sample_rate := 0
	var channels := 0
	var frame_count := 0
	var first_frame := 0
	var end_frame := 0
	var header_bytes_read := 0
	var pcm_bytes_read := 0
	var largest_pcm_read := 0


# 終端を含まないフレーム区間を実データに切り詰め、表示窓だけを集計する。
func read_peaks(path: String, first_frame: int, end_frame: int, columns: int) -> PeakResult:
	var result := PeakResult.new()
	if columns < 1 or columns > MAX_COLUMNS:
		result.error = ERR_INVALID_PARAMETER
		return result
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		result.error = FileAccess.get_open_error()
		return result

	var payload_offset := _locate_pcm(file, result)
	if result.error == OK:
		result.first_frame = clampi(first_frame, 0, result.frame_count)
		result.end_frame = clampi(end_frame, 0, result.frame_count)
		var window_frames := result.end_frame - result.first_frame
		if window_frames > MAX_WINDOW_FRAMES:
			result.error = ERR_INVALID_PARAMETER
		elif window_frames > 0:
			file.seek(payload_offset + result.first_frame * result.channels * 2)
			_accumulate(file, result, window_frames, mini(columns, window_frames))
	file.close()
	return result


# 受理には使わない。既に確認した秒数を含め、確実に上限を超えるときだけ拒否する。
func clearly_exceeds_drop_limit(path: String, confirmed_seconds: float, limit_seconds: float,
		cancelled := Callable()) -> bool:
	if path.get_extension().to_lower() != "wav" or path.begins_with("res://") \
			or ProjectSettings.localize_path(path).begins_with("res://") \
			or not is_finite(confirmed_seconds) or not is_finite(limit_seconds) \
			or confirmed_seconds < 0.0 or limit_seconds <= 0.0 \
			or (cancelled.is_valid() and cancelled.call()):
		return false
	var first := _drop_length_snapshot(path)
	if first.is_empty() or confirmed_seconds + float(first.seconds) <= limit_seconds \
			or (cancelled.is_valid() and cancelled.call()):
		return false
	# 1回目のパスと同じ名前でも、別のヘッダーであれば従来の音声検査に戻る。
	return first == _drop_length_snapshot(path) and not (cancelled.is_valid() and cancelled.call())


func _drop_length_snapshot(path: String) -> Dictionary:
	var stamp := FileAccess.get_modified_time(path)
	var file := FileAccess.open(path, FileAccess.READ)
	if stamp == 0 or file == null:
		return {}
	var physical_end := file.get_length()
	var riff := file.get_buffer(12)
	if riff.size() != 12 or 8 + riff.decode_u32(4) != physical_end:
		return {}
	file.seek(0)
	var metadata := PeakResult.new()
	var chunks: Array[String] = []
	var pcm_offset := _locate_pcm(file, metadata, chunks)
	var close_end := file.get_length()
	file.close()
	if metadata.error != OK or metadata.frame_count == 0 or metadata.sample_rate < 8000 \
			or metadata.sample_rate > 96000 or close_end != physical_end \
			or FileAccess.get_modified_time(path) != stamp:
		return {}
	return {"seconds": float(metadata.frame_count) / metadata.sample_rate, "frames": metadata.frame_count,
		"rate": metadata.sample_rate, "channels": metadata.channels, "data_offset": pcm_offset,
		"size": physical_end, "mtime": stamp, "chunks": chunks,
		"header_read": metadata.header_bytes_read + riff.size(), "pcm_read": metadata.pcm_bytes_read}

# 読み取り数は要求した値ではなく、FileAccessが返したバイトから数える。
func _read_header(file: FileAccess, result: PeakResult, byte_count: int) -> PackedByteArray:
	var data := file.get_buffer(byte_count)
	result.header_bytes_read += data.size()
	return data


# ヘッダーだけを順に確認する。未知チャンクやPCMの本体はここでは読まない。
@warning_ignore("integer_division")
func _locate_pcm(file: FileAccess, result: PeakResult, limit_chunks: Variant = null) -> int:
	result.error = ERR_FILE_CORRUPT
	var header := _read_header(file, result, 12)
	if header.size() != 12:
		return 0
	if header.slice(0, 4).get_string_from_ascii() != "RIFF" or header.slice(8, 12).get_string_from_ascii() != "WAVE":
		result.error = ERR_FILE_UNRECOGNIZED
		return 0
	var boundary := 8 + header.decode_u32(4)
	if boundary < 12 or boundary > file.get_length():
		return 0

	var position := 12
	var chunks := 0
	var channels := 0
	var rate := 0
	var pcm_offset := 0
	var pcm_size := 0
	while position < boundary:
		if chunks >= MAX_CHUNKS or boundary - position < 8:
			return 0
		chunks += 1
		file.seek(position)
		var chunk := _read_header(file, result, 8)
		if chunk.size() != 8:
			return 0
		var tag := chunk.slice(0, 4).get_string_from_ascii()
		var size := chunk.decode_u32(4)
		# 早期拒否では、既存デコーダが別途解釈するチャンクを対象にしない。
		if limit_chunks != null:
			if tag not in ["fmt ", "data", "JUNK"]:
				result.error = ERR_FILE_UNRECOGNIZED
				return 0
			limit_chunks.append("%s:%d" % [tag, size])
		var body := position + 8
		var next_position := body + size + (size & 1)
		if next_position > boundary:
			return 0

		if tag == "fmt ":
			if channels != 0 or size < 16:
				return 0
			if size != 16 and size != 18:
				result.error = ERR_FILE_UNRECOGNIZED
				return 0
			var format := _read_header(file, result, size)
			if format.size() != size:
				return 0
			channels = format.decode_u16(2)
			if format.decode_u16(0) != 1 or (channels != 1 and channels != 2) or format.decode_u16(14) != 16:
				result.error = ERR_FILE_UNRECOGNIZED
				return 0
			if size == 18 and format.decode_u16(16) != 0:
				result.error = ERR_FILE_UNRECOGNIZED
				return 0
			rate = format.decode_u32(4)
			if rate <= 0 or format.decode_u16(12) != channels * 2 or format.decode_u32(8) != rate * channels * 2:
				return 0
		elif tag == "data":
			if channels == 0 or pcm_offset != 0:
				return 0
			pcm_offset = body
			pcm_size = size
		position = next_position

	if channels == 0 or pcm_offset == 0 or pcm_size % (channels * 2) != 0:
		return 0
	result.channels = channels
	result.sample_rate = rate
	result.frame_count = pcm_size / (channels * 2)
	result.error = OK
	return pcm_offset


# 列境界で区切り、同じ列に属する範囲はPCM16標本を連続して読む。
@warning_ignore("integer_division")
func _accumulate(file: FileAccess, result: PeakResult, window_frames: int, columns: int) -> void:
	var stride := result.channels * 2
	result.minima.resize(columns)
	result.maxima.resize(columns)
	var scanned := 0
	var column := 0
	var column_end := window_frames / columns
	var low := 32767
	var high := -32768
	while scanned < window_frames:
		var block_frames := mini(window_frames - scanned, MAX_READ_FRAMES)
		var wanted := block_frames * stride
		var data := file.get_buffer(wanted)
		result.pcm_bytes_read += data.size()
		result.largest_pcm_read = maxi(result.largest_pcm_read, data.size())
		if data.size() != wanted:
			result.minima.clear()
			result.maxima.clear()
			result.error = ERR_FILE_CORRUPT
			return

		var local := 0
		while local < block_frames:
			var limit := mini(column_end - scanned, block_frames)
			# 左右どちらも同じ列の極値にするので、標本ごとのチャンネル判定は不要。
			for byte: int in range(local * stride, limit * stride, 2):
				var sample := data.decode_s16(byte)
				if sample < low:
					low = sample
				if sample > high:
					high = sample
			local = limit
			if scanned + local == column_end:
				result.minima[column] = low
				result.maxima[column] = high
				column += 1
				column_end = (column + 1) * window_frames / columns
				low = 32767
				high = -32768
		scanned += block_frames
