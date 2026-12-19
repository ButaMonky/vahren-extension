# カスタムオブジェクトの「音声波形表示」用に、PCM の WAV ファイルの、ある時刻の前の短い区間を読んで、
# 列ごとの大きさ（0〜1）を作る。波形は列ごとの一番大きな振れ、スペクトラム表示は周波数ごとの大きさ。
# 読むのは表示に要る区間だけで、ファイル全体は持たない。WAV 以外（MP3・Ogg Vorbis）はまだ読めない。
extends RefCounted

# 波形・スペクトラムに使う区間の長さ（秒）。AviUtl2 の値は分からないので、目で追える短さにした。
const WINDOW := 0.1
# スペクトラムを計算する点の数（2 の累乗）。
const SPECTRUM_POINTS := 1024
const MAX_COLUMNS := 2048

static var _headers := {}


# path の音の、seconds 秒より前の WINDOW 秒の大きさを columns 列にまとめる。読めなければ空。
static func levels(path: String, seconds: float, columns: int, spectrum: bool) -> PackedFloat32Array:
	columns = clampi(columns, 1, MAX_COLUMNS)
	var header := _header(path)
	if header.is_empty():
		return PackedFloat32Array()
	var rate := int(header.rate)
	var want := SPECTRUM_POINTS if spectrum else maxi(int(WINDOW * rate), columns)
	var end := clampi(int(seconds * rate), 0, int(header.frames))
	var start := maxi(end - want, 0)
	var samples := _read(path, header, start, end - start)
	if samples.is_empty():
		var silent := PackedFloat32Array()
		silent.resize(columns)
		return silent
	return _spectrum(samples, columns, rate) if spectrum else _peaks(samples, columns)


# 列ごとの一番大きな振れ（絶対値）。
static func _peaks(samples: PackedFloat32Array, columns: int) -> PackedFloat32Array:
	var result := PackedFloat32Array()
	result.resize(columns)
	for c in columns:
		var from := int(float(c) * samples.size() / columns)
		var to := maxi(int(float(c + 1) * samples.size() / columns), from + 1)
		var top := 0.0
		for i in range(from, mini(to, samples.size())):
			top = maxf(top, absf(samples[i]))
		result[c] = top
	return result


# 周波数ごとの大きさ。低い音から高い音へ、耳に近いよう対数の幅で列に分ける（窓を掛けた離散フーリエ変換）。
static func _spectrum(samples: PackedFloat32Array, columns: int, rate: int) -> PackedFloat32Array:
	var n := SPECTRUM_POINTS
	var real := PackedFloat32Array()
	var imag := PackedFloat32Array()
	real.resize(n)
	imag.resize(n)
	var offset := n - samples.size()
	for i in samples.size():
		real[offset + i] = samples[i] * (0.5 - 0.5 * cos(TAU * (offset + i) / (n - 1)))
	_fft(real, imag)
	var result := PackedFloat32Array()
	result.resize(columns)
	var low := 40.0
	var high := minf(16000.0, rate / 2.0)
	for c in columns:
		var f0 := low * pow(high / low, float(c) / columns)
		var f1 := low * pow(high / low, float(c + 1) / columns)
		var b0 := clampi(int(f0 * n / rate), 1, n / 2 - 1)
		var b1 := clampi(maxi(int(f1 * n / rate), b0 + 1), b0 + 1, n / 2)
		var top := 0.0
		for b in range(b0, b1):
			top = maxf(top, sqrt(real[b] * real[b] + imag[b] * imag[b]))
		# 大きさを 0〜1 へ（-60 dB〜0 dB）。
		var db := 20.0 * log(maxf(top / (n / 4.0), 1e-6)) / log(10.0)
		result[c] = clampf((db + 60.0) / 60.0, 0.0, 1.0)
	return result


# その場で計算する高速フーリエ変換（n は 2 の累乗）。
static func _fft(real: PackedFloat32Array, imag: PackedFloat32Array) -> void:
	var n := real.size()
	var j := 0
	for i in range(1, n):
		var bit := n >> 1
		while j & bit:
			j ^= bit
			bit >>= 1
		j ^= bit
		if i < j:
			var t := real[i]
			real[i] = real[j]
			real[j] = t
			t = imag[i]
			imag[i] = imag[j]
			imag[j] = t
	var length := 2
	while length <= n:
		var angle := -TAU / length
		for i in range(0, n, length):
			for k in length / 2:
				var w := Vector2(cos(angle * k), sin(angle * k))
				var a := i + k
				var b := i + k + length / 2
				var tr := real[b] * w.x - imag[b] * w.y
				var ti := real[b] * w.y + imag[b] * w.x
				real[b] = real[a] - tr
				imag[b] = imag[a] - ti
				real[a] += tr
				imag[a] += ti
		length <<= 1


# WAV の形（PCM 8/16 ビット）と、音のデータの場所。読めなければ空。
static func _header(path: String) -> Dictionary:
	if _headers.has(path):
		return _headers[path]
	var result := {}
	var file := FileAccess.open(path, FileAccess.READ) if path.get_extension().to_lower() == "wav" else null
	if file != null and file.get_buffer(4).get_string_from_ascii() == "RIFF":
		file.get_32()
		if file.get_buffer(4).get_string_from_ascii() == "WAVE":
			var format := {}
			while file.get_position() + 8 <= file.get_length():
				var id := file.get_buffer(4).get_string_from_ascii()
				var size := file.get_32()
				var at := file.get_position()
				if id == "fmt ":
					format = {"code": file.get_16(), "channels": file.get_16(), "rate": file.get_32()}
					file.get_32()
					file.get_16()
					format.bits = file.get_16()
				elif id == "data" and not format.is_empty():
					if format.code == 1 and format.bits in [8, 16] and format.channels > 0 and format.rate > 0:
						var stride := int(format.channels) * int(format.bits) / 8
						result = {"rate": format.rate, "channels": format.channels, "bits": format.bits, "data": at,
							"frames": size / stride, "stride": stride}
					break
				file.seek(at + size + (size % 2))
	_headers[path] = result
	return result


# frames フレームを読み、左右を混ぜて -1〜1 の並びにする。
static func _read(path: String, header: Dictionary, first: int, frames: int) -> PackedFloat32Array:
	var result := PackedFloat32Array()
	if frames <= 0:
		return result
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return result
	file.seek(int(header.data) + first * int(header.stride))
	var bytes := file.get_buffer(frames * int(header.stride))
	var channels := int(header.channels)
	var eight := int(header.bits) == 8
	var count := bytes.size() / int(header.stride)
	result.resize(count)
	for i in count:
		var sum := 0.0
		for c in channels:
			var at := i * int(header.stride) + c * (1 if eight else 2)
			sum += (float(bytes[at]) - 128.0) / 128.0 if eight else float(bytes.decode_s16(at)) / 32768.0
		result[i] = sum / channels
	return result
