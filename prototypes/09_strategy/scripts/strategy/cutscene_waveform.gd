# 演出のタイムライン用に、PCM WAVの左右をまとめたピークを少しずつ読む。
# 元の音声の再生・保存とは独立し、素材を丸ごとメモリーに載せない。
extends RefCounted

const BLOCK_FRAMES := 1024
const PEAK_LIMIT := 1024
const FORMAT_NOTE := "波形なし（PCM 8/16ビット WAVのみ）"

var seconds := 0.0
var analyzed := 0.0
var peaks := PackedFloat32Array()
var done := false
var message := "波形を準備中…"

var _path: String
var _file: FileAccess
var _channels := 0
var _bytes_per_sample := 0
var _frames := 0
var _offset := 0
var _shown_bins := 0


# 素材未選択と対応外の形式は読み込み待ちにしない。
func _init(path: String) -> void:
	_path = path
	if path.is_empty():
		_finish("素材未選択")
	elif path.get_extension().to_lower() != "wav":
		_finish(FORMAT_NOTE)


# 1回につき固定量を読み、最大1024本の山に左右すべてのサンプルの絶対値を集める。
func advance() -> void:
	if done:
		return
	if _file == null:
		_open_pcm()
		return
	var count := mini(BLOCK_FRAMES, _frames - _offset)
	var stride := _channels * _bytes_per_sample
	var bytes := _file.get_buffer(count * stride)
	if bytes.size() != count * stride:
		_finish("波形なし（WAVを読めません）")
		return
	var columns := peaks.size()
	var samples_per_bin := float(columns) / _frames
	var scale := 1.0 / (128 if _bytes_per_sample == 1 else 32768)
	for i in count:
		var amplitude := 0
		for channel in _channels:
			var sample := i * stride + channel * _bytes_per_sample
			var signed_value := int(bytes[sample]) - 128 if _bytes_per_sample == 1 else bytes.decode_s16(sample)
			amplitude = maxi(amplitude, absi(signed_value))
		var bin := floori((_offset + i) * samples_per_bin)
		peaks[bin] = maxf(peaks[bin], amplitude * scale)
	_offset += count
	if _offset == _frames:
		analyzed = seconds
		_finish("")
	else:
		var complete_bins := floori(_offset * samples_per_bin)
		if complete_bins > _shown_bins:
			_shown_bins = complete_bins
			analyzed = seconds * _shown_bins / columns


# RIFFのチャンクを順にたどり、認識しない追加情報は読み込まず飛ばす。
func _open_pcm() -> void:
	_file = FileAccess.open(_path, FileAccess.READ)
	if _file == null or _file.get_length() < 12 or _tag() != "RIFF":
		_finish("波形なし（WAVを読めません）")
		return
	var limit := _file.get_32() + 8
	if limit > _file.get_length() or _tag() != "WAVE":
		_finish("波形なし（WAVを読めません）")
		return
	var rate := 0
	var data_size := 0
	var data_start := -1
	for _chunk in 128:
		if _file.get_position() + 8 > limit:
			break
		var tag := _tag()
		var length := _file.get_32()
		var payload := _file.get_position()
		if payload + length > limit:
			break
		if tag == "fmt " and length >= 16:
			var format := _file.get_16()
			_channels = _file.get_16()
			rate = _file.get_32()
			_file.get_32()
			var align := _file.get_16()
			var bits := _file.get_16()
			_bytes_per_sample = 1 if bits == 8 else 2
			if format != 1 or bits not in [8, 16] or _channels not in [1, 2] or align != _channels * _bytes_per_sample or rate <= 0:
				_finish(FORMAT_NOTE)
				return
		elif tag == "data":
			data_start = payload
			data_size = length
		if rate > 0 and data_start >= 0:
			break
		_file.seek(payload + length + (length & 1))
	if rate <= 0 or data_start < 0 or data_size < _channels * _bytes_per_sample:
		_finish("波形なし（WAVを読めません）")
		return
	@warning_ignore("integer_division")
	_frames = data_size / (_channels * _bytes_per_sample)
	seconds = float(_frames) / rate
	peaks.resize(mini(_frames, PEAK_LIMIT))
	_file.seek(data_start)


# RIFFや各チャンクの四文字の識別子を読む。
func _tag() -> String:
	return _file.get_buffer(4).get_string_from_ascii()


# 成功・失敗を固定して素材ファイルを閉じる。
func _finish(note: String) -> void:
	done = true
	message = note
	if not note.is_empty():
		peaks.clear()
		seconds = 0.0
		analyzed = 0.0
	_file = null
