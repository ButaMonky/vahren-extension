# 演出のタイムライン用に、PCM WAV・MP3・Ogg Vorbisの左右をまとめたピークを少しずつ読む。
# 元の音声の再生・保存とは独立し、展開後の音声を丸ごと保持しない。
extends RefCounted

const BundledAudio := preload("res://scripts/strategy/cutscene_external_audio.gd")
const BLOCK_FRAMES := 1024
const PEAK_LIMIT := 1024
const END_TOLERANCE_FRAMES := 8
const FORMAT_NOTE := "波形なし（PCM 8/16ビット WAV・MP3・Ogg Vorbisのみ）"

var seconds := 0.0
var analyzed := 0.0
var peaks := PackedFloat32Array()
var done := false
var message := "波形を準備中…"

var _path: String
var _format: String
var _file: FileAccess
var _channels := 0
var _bytes_per_sample := 0
var _frames := 0
var _offset := 0
var _loader: Thread
var _playback: AudioStreamPlayback
var _shown_bins := 0


# 素材未選択と対応外の形式は読み込み待ちにしない。
func _init(path: String) -> void:
	_path = path
	_format = path.get_extension().to_lower()
	if path.is_empty():
		_finish("素材未選択")
	elif _format not in ["wav", "mp3", "ogg"]:
		_finish(FORMAT_NOTE)


# 1回につき固定量を読み、最大1024本の山に左右すべてのサンプルの絶対値を集める。
func advance() -> void:
	if done:
		return
	if _format != "wav":
		_advance_compressed()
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
	var bins_per_frame := float(columns) / _frames
	var scale := 1.0 / (128 if _bytes_per_sample == 1 else 32768)
	var local := 0
	while local < count:
		var bin := floori((_offset + local) * bins_per_frame)
		# 従来と同じ浮動小数の列判定で丸め誤差を調整し、1列につき1回だけピークを書き戻す。
		var stop := clampi(ceili(float(bin + 1) / bins_per_frame) - _offset, local + 1, count)
		while stop < count and floori((_offset + stop) * bins_per_frame) == bin:
			stop += 1
		while stop > local + 1 and floori((_offset + stop - 1) * bins_per_frame) != bin:
			stop -= 1
		var highest := 0
		if _bytes_per_sample == 1:
			for byte: int in range(local * stride, stop * stride):
				highest = maxi(highest, absi(int(bytes[byte]) - 128))
		else:
			for byte: int in range(local * stride, stop * stride, 2):
				highest = maxi(highest, absi(bytes.decode_s16(byte)))
		peaks[bin] = maxf(peaks[bin], highest * scale)
		local = stop
	_progress(count)


# 短すぎる素材はデコーダーへ渡さない。
static func _load_compressed(path: String, format: String) -> AudioStream:
	# 拡張子が同じOpusは追加音声の再生経路に任せ、Vorbisとして展開しない。
	if format == "ogg" and BundledAudio.handles(path):
		return null
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null or file.get_length() < 24:
		return null
	var bytes := file.get_buffer(file.get_length())
	if format == "ogg":
		return AudioStreamOggVorbis.load_from_buffer(bytes)
	return AudioStreamMP3.load_from_buffer(bytes)


# タイムラインで圧縮素材のワーカーを直列化する。波形純計算や再生側の動作は変更しない。
func needs_compressed_loader() -> bool:
	return not done and _format != "wav" and _playback == null and _loader == null


func is_mp3_wave() -> bool:
	return _format == "mp3"


func waits_for_mp3_prefix() -> bool:
	return is_mp3_wave() and needs_compressed_loader()


func has_compressed_loader() -> bool:
	return _loader != null


func compressed_load_running() -> bool:
	return _loader != null and _loader.is_alive()


# 圧縮データの読込と索引作成は編集画面を止めない。
func _advance_compressed() -> void:
	if _playback == null:
		if _loader == null:
			_loader = Thread.new()
			var load_work := _read_mp3_prefix.bind(_path, AudioServer.get_mix_rate()) if _format == "mp3" \
				else _load_compressed.bind(_path, _format)
			if _loader.start(load_work) != OK:
				_loader = null
				_finish("波形解析不可（%s）" % _format.to_upper())
			return
		if _loader.is_alive():
			return
		var loaded: Variant = _loader.wait_to_finish()
		_loader = null
		if loaded is Dictionary and loaded.rate == AudioServer.get_mix_rate():
			seconds = loaded.seconds
			_frames = loaded.frames
			peaks = loaded.peaks
			_playback = loaded.playback
			_progress(int(loaded.offset))
			return
		if loaded is Dictionary:
			loaded.playback.stop()
			loaded = loaded.stream
		var stream: AudioStream = loaded
		if stream == null or stream.get_length() <= 0.0:
			_finish("波形解析不可（%s）" % _format.to_upper())
			return
		seconds = stream.get_length()
		_frames = maxi(1, roundi(seconds * AudioServer.get_mix_rate()))
		peaks.resize(mini(PEAK_LIMIT, _frames))
		_playback = stream.instantiate_playback()
		if _playback == null:
			_finish("波形解析不可（%s）" % _format.to_upper())
			return
		_playback.start()
		return
	# プレイヤーやバスに接続せず、出力サンプルレートで左右を読む。
	var count := mini(BLOCK_FRAMES, _frames - _offset)
	var samples := _playback.mix_audio(1.0, count)
	# 再サンプリング終端では公称長より数フレーム短い。終端の差だけを許容する。
	var read := samples.size()
	var remaining := _frames - _offset
	if not _playback.is_playing() and _offset + read > 0 and remaining - read <= END_TOLERANCE_FRAMES:
		read = remaining
	if read == 0:
		_finish("波形解析不可（%s）" % _format.to_upper())
		return
	peaks = _merge_compressed_peaks(peaks, samples, _offset, _frames)
	_progress(read)


# MP3の先頭だけを既存の読込ワーカーで計算し、同じデコーダーの残りを主処理へ渡す。
# 波形の列割りは従来と同じ。再生用の素材やミキサーには接続しない。
static func _read_mp3_prefix(path: String, rate: float) -> Variant:
	var stream := _load_compressed(path, "mp3")
	if stream == null or stream.get_length() <= 0.0 or not is_finite(rate) or rate < 8000.0 or rate > 96000.0:
		return stream
	var length := stream.get_length()
	var frames := maxi(1, roundi(length * rate))
	var bins := PackedFloat32Array()
	bins.resize(mini(PEAK_LIMIT, frames))
	var playback := stream.instantiate_playback()
	if playback == null:
		return stream
	playback.start()
	# ブロック境界を変えない。短い素材の末尾処理は既存処理に残す。
	var work_frames := mini(frames - BLOCK_FRAMES, ceili(rate * 1.2 / BLOCK_FRAMES) * BLOCK_FRAMES)
	var offset := 0
	while offset < work_frames:
		var samples := playback.mix_audio(1.0, BLOCK_FRAMES)
		if samples.size() != BLOCK_FRAMES or not playback.is_playing():
			playback.stop()
			return stream
		bins = _merge_compressed_peaks(bins, samples, offset, frames)
		offset += BLOCK_FRAMES
	if offset <= 0:
		playback.stop()
		return stream
	return {"stream": stream, "seconds": length, "frames": frames, "peaks": bins,
		"playback": playback, "offset": offset, "rate": rate}


static func _merge_compressed_peaks(bins: PackedFloat32Array, samples: PackedVector2Array,
		offset: int, frames: int) -> PackedFloat32Array:
	for i in samples.size():
		var sample := samples[i]
		var bin := floori((offset + i) * float(bins.size()) / frames)
		bins[bin] = maxf(bins[bin], minf(1.0, maxf(absf(sample.x), absf(sample.y))))
	return bins


# 素材を外しても実行中の読込スレッドを破棄しない。
func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and _loader != null:
		_retire(_loader)


# 途中で帯を外した場合も、読込終了まで参照を保持してから回収する。
static func _retire(loader: Thread) -> void:
	while loader.is_alive():
		await Engine.get_main_loop().process_frame
	loader.wait_to_finish()


# 完成した列だけを表示対象にする。
func _progress(count: int) -> void:
	var columns := peaks.size()
	var samples_per_bin := float(columns) / _frames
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
	if _playback != null:
		_playback.stop()
		_playback = null
