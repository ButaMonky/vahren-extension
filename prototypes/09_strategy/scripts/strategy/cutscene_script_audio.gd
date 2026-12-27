# スクリプト制御の obj.getaudio（#2673 段階6b）。音をファイルのサンプルと時刻だけで読み、波形・周波数を返す。
# 装置の音は録らないので、下見と再生、止めて時刻を動かした時も同じ値になる。画面なしで動く。
#   file="audiobuffer" … 今の場面の音の帯を混ぜたもの（場面と時刻は begin(shot, at)・finish() で渡す）。
#   それ以外            … 作品のフォルダ（と同梱の data/strategy）の wav・ogg・mp3（Assets.resolve）。
# 返す値の速さは 48000 に固定（元が違えば直線補間）。大きさは 16bit（-32768〜32767）。
# cutscene_sample.gd・cutscene_canvas.gd は要る時に load() する（preload すると循環する）。
extends RefCounted

const Assets := preload("cutscene_script_assets.gd")
const Rig := preload("res://scripts/motion_rig.gd")
const Waveform := preload("cutscene_waveform.gd")

const RATE := 48000
const EXTENSIONS := ["wav", "ogg", "mp3"]
# 帯の素材の相対指定の基準（cutscene_canvas.gd の SOURCE_BASE と同じ）。
const SOURCE_BASE := "res://data/strategy/scenario.json"
const PCM_DEFAULT := 1024
const PCM_LIMIT := 4096
const SPECTRUM_DEFAULT := 32
const BINS := 1024
const FFT_SIZE := 2048
# ファイル・記憶の上限。
const FILE_LIMIT := 64 * 1024 * 1024
const SECONDS_LIMIT := 600.0
const SOURCE_ENTRIES := 8
const SOURCE_BYTES := 256 * 1024 * 1024
const RESULT_ENTRIES := 128
# 画面の更新1回の間に新しく計算する数の上限（覚えにある値は数えない）。
const FRAME_COMPUTES := 32
const FRAME_FFTS := 8
const FRAME_DECODES := 2
# ogg・mp3 などは、要る所まで少しずつ読む（初めの1コマで曲を全部読んで止まらないように）。
# 1コマで読み進める量の上限（出力の速さのコマ数。48000 で約 5 秒、ogg で約 7 ms）と、1回に読む量。
# 頭から再生する時は1コマに数百コマしか要らない。上限に当たるのは、曲の途中へ飛んだ時だけ。
const FRAME_DECODE_FRAMES := 240000
const DECODE_BLOCK := 4096
# 読んだ中身は 65536 コマずつの切れに分けて持つ（1本の長い並びだと、伸ばす時に全体を写し直すため）。
const CHUNK_BITS := 16
const CHUNK := 1 << CHUNK_BITS
const CHUNK_MASK := CHUNK - 1
const BAND_LIMIT := 32

# begin で渡された場面と時刻。
static var _shot := {}
static var _at := 0.0
static var _listening := false
# 鳴っている帯の一覧と、それを作った場面・時刻（同じコマの同じ場面なら使い回す）。
static var _sounding: Array = []
static var _sounding_shot := {}
static var _sounding_at := 0.0
static var _sounding_frame := -1
# 場所 → 変更時刻（ファイルが無ければ -1）。このコマで調べた分。
static var _stamps := {}
# 鍵 [場所, 変更時刻] → 読んだ音。作った順。
static var _sources := {}
static var _source_bytes := 0
# 鍵 → 最後に使ったコマ（今のコマで使った音は捨てない）。
static var _used := {}
# 鍵 → 読んだ後の大きさ（読めなければ -1）。覚えに入らない音を読み直さないため。
static var _sizes := {}
static var _results := {}
static var _frame := -1
static var _computes := 0
static var _ffts := 0
static var _decodes := 0
static var _decoded := 0
# 上限で次のコマに回した回数（止めている下見が、もう一度採り直すための印）。
static var _deferred := 0
# 少しずつ読んだコマの合計（読み進めている間は、止めている下見の採り直しを続ける印）。
static var _progress := 0
# このコマで混ぜた左右（鍵 [bands, length]）。pcm・spectrum・.l・.r で同じ窓を混ぜ直さない。
static var _mixes := {}
static var _reverse := PackedInt32Array()
static var _cos := PackedFloat64Array()
static var _sin := PackedFloat64Array()
static var _window := PackedFloat64Array()
static var _split_cos := PackedFloat64Array()
static var _split_sin := PackedFloat64Array()


# 文を動かす前に、今の場面と場面の時刻を渡す。後で finish() を呼ぶ。
static func begin(shot: Dictionary, at: float) -> void:
	_shot = shot.get("sound_scene", shot)
	_at = at
	_listening = true


static func finish() -> void:
	_shot = {}
	_listening = false


# Lua の obj.getaudio から呼ぶ。size は省くと false。返す形は {n, rate, data}（n が 0 なら何も書かない）。
# 鍵は文字（String）。time は物の時刻（obj.time）。
static func read(file: String, kind: String, size: Variant, time: float, object_key: String) -> Dictionary:
	var channel := 0
	if kind.ends_with(".l"):
		channel = 1
	elif kind.ends_with(".r"):
		channel = 2
	var base := kind if channel == 0 else kind.substr(0, kind.length() - 2)
	var count := 0
	var wanted := -1
	if size is float or size is int:
		if not is_finite(float(size)) or float(size) < 1.0:
			return _none()
		wanted = int(minf(float(size), float(PCM_LIMIT)))
	match base:
		"pcm":
			count = PCM_DEFAULT if wanted < 0 else mini(wanted, PCM_LIMIT)
		"spectrum":
			count = SPECTRUM_DEFAULT if wanted < 0 else mini(wanted, BINS)
		"fourier":
			count = BINS
		_:
			return _none()
	if not is_finite(time):
		return _none()
	_tick()
	var mixing := file.to_lower() == "audiobuffer"
	var bands: Array = []
	# この呼び出しで使う音の中身（鍵 [場所, 変更時刻]）。混ぜ終わるまで手元に持つ。
	var held := {}
	if mixing:
		if _listening:
			var found: Variant = _bands(held)
			if found == null:
				return _over(object_key)
			bands = found
	else:
		var path := Assets.resolve(file, EXTENSIONS)
		var stamp := -1 if path.is_empty() else _stamp(path)
		if stamp < 0:
			Assets._warn("getaudio:" + file, "getaudio：作品のフォルダの wav・ogg・mp3 ではないか、ファイルがありません")
			return _none()
		var source: Variant = _source(path, stamp)
		if source == null:
			return _over(object_key)
		if source.is_empty():
			return _none()
		held[[path, stamp]] = source
		bands = [{"path": path, "stamp": stamp, "first": floori(time * RATE + 0.001), "coef": [1.0, 0.0, 0.0, 1.0],
			"loop_start": 0.0, "loop_length": 0.0}]
	var key := [bands, base, channel, count]
	if _results.has(key):
		return {"n": count, "rate": RATE, "data": _results[key]}
	var frequency := base != "pcm"
	if _computes >= FRAME_COMPUTES or (frequency and _ffts >= FRAME_FFTS and not bands.is_empty()):
		return _over(object_key)
	var length := FFT_SIZE if frequency else count
	# 少しずつ読む音は、この窓の分まで読み進める。このコマで読み切れなければ次のコマ。
	for band: Dictionary in bands:
		if not _ensure(held[[band.path, band.stamp]], _needed(held[[band.path, band.stamp]], band, length)):
			return _over(object_key)
	var data: Variant
	if bands.is_empty():
		data = _zeros(count)
	else:
		data = _mixed(bands, held, length, channel)
		_computes += 1
		if frequency:
			_ffts += 1
			var spectrum := magnitudes(data)
			data = _grouped(spectrum, count)
		else:
			data = Array(data)
	if _results.size() >= RESULT_ENTRIES:
		_results.erase(_results.keys()[0])
	_results[key] = data
	return {"n": count, "rate": RATE, "data": data}


static func _none() -> Dictionary:
	return {"n": 0, "rate": 0, "data": []}


static func _over(object_key: String) -> Dictionary:
	_deferred += 1
	Assets._warn("getaudio-limit:" + object_key, "getaudio：1コマで計算できる量の上限を超えたので、次のコマに回します")
	return _none()


static func _tick() -> void:
	var now := Engine.get_process_frames()
	if now != _frame:
		_frame = now
		_computes = 0
		_ffts = 0
		_decodes = 0
		_decoded = 0
		_stamps.clear()
		_mixes.clear()


# 上限で次のコマに回した回数。止めている下見は、この数が増えたらもう一度採る（cutscene_canvas.gd）。
static func deferred_count() -> int:
	return _deferred


# 少しずつ読んだコマの合計。増えていれば、採り直しで前へ進んでいる。
static func progress_count() -> int:
	return _progress


static func _zeros(count: int) -> Array:
	var result := []
	result.resize(count)
	result.fill(0.0)
	return result


# 変更時刻（res:// の取り込み済みの音は 0、ファイルが無ければ -1）。1コマに1回だけ調べる。
static func _stamp(path: String) -> int:
	if not _stamps.has(path):
		if FileAccess.file_exists(path):
			_stamps[path] = FileAccess.get_modified_time(path)
		else:
			_stamps[path] = 0 if ResourceLoader.exists(path) else -1
	return _stamps[path]


# ---- 音の帯（audiobuffer） ----
# 今の場面・時刻で鳴っている帯。同じコマの同じ場面・時刻なら作り直さない。
static func _heard() -> Array:
	if _sounding_frame != _frame or _sounding_at != _at or not is_same(_sounding_shot, _shot):
		var cuts: GDScript = load("res://scripts/strategy/cutscene_sample.gd")
		_sounding = cuts.call("sounding", _shot, _at)
		_sounding_frame = _frame
		_sounding_shot = _shot
		_sounding_at = _at
	return _sounding


# 今の時刻で鳴っている帯を、混ぜるのに要る値だけの並びにする。中身は held に入れる。デコードの上限に当たったら null。
static func _bands(held: Dictionary) -> Variant:
	var sounds := _heard()
	if sounds.is_empty():
		return []
	var cuts: GDScript = load("res://scripts/strategy/cutscene_sample.gd")
	var canvas: GDScript = load("res://scripts/strategy/cutscene_canvas.gd")
	var mix: Dictionary = _shot.get("audio_mix", {}) if _shot.get("audio_mix", {}) is Dictionary else {}
	var found: Array = []
	for sound: Dictionary in sounds:
		var source_name := str(sound.source)
		if source_name.is_empty():
			continue
		var path := Assets.resolve(Rig.image_path(SOURCE_BASE, source_name), EXTENSIONS)
		var stamp := -1 if path.is_empty() else _stamp(path)
		if stamp < 0:
			Assets._warn("getaudio-band:" + source_name, "getaudio：読めない形式か作品の外の帯は飛ばします")
			continue
		found.append({"sound": sound, "path": path, "stamp": stamp})
	_keep(found)
	var readable: Array = []
	var voice := false
	for item: Dictionary in found:
		if readable.size() >= BAND_LIMIT:
			Assets._warn("getaudio-bands", "getaudio：混ぜる音の帯は %d 本までです" % BAND_LIMIT)
			break
		var sound: Dictionary = item.sound
		var path: String = item.path
		var stamp: int = item.stamp
		var key := [path, stamp]
		var source: Variant = held[key] if held.has(key) else _source(path, stamp)
		if source == null:
			return null
		if source.is_empty():
			continue
		held[key] = source
		var track: Dictionary = sound.track
		var length := float(source.frames) / float(source.rate)
		var offset := float(sound.offset)
		var loop_start := 0.0
		var loop_length := 0.0
		# 繰り返し：cutscene_canvas.gd の _audio_frame_offset と同じ位置の決め方。
		var setting: Variant = track.get("audio_loop", false)
		if setting is bool and setting and canvas.call("audio_loop_supported", track):
			var start := float(canvas.call("audio_loop_start", track))
			if length <= start or offset < start or offset >= float(cuts.call("_media_time", track, float(track.end))):
				continue
			loop_start = start * RATE
			loop_length = (length - start) * RATE
		elif offset >= length:
			continue
		var group := str(track.get("audio_group", ""))
		if group == "voice" and float(sound.volume) > 0.0:
			voice = true
		readable.append({"path": path, "stamp": stamp, "offset": offset, "volume": float(sound.volume), "pan": float(sound.pan),
			"mono": sound.mono != null, "group": group, "loop_start": loop_start, "loop_length": loop_length})
	var duck := float(mix.get("duck_music", 100.0)) / 100.0
	var attenuate := duck < 1.0 and float(mix.get("voice", 100.0)) > 0.0 and voice
	var result: Array = []
	for band: Dictionary in readable:
		var gain := float(band.volume) * float(mix.get(band.group, 100.0)) / 100.0
		if band.group == "music" and attenuate:
			gain *= duck
		result.append({"path": band.path, "stamp": band.stamp, "first": floori(float(band.offset) * RATE + 0.001),
			"coef": mix_coefficients(gain, float(band.pan), bool(band.mono)),
			"loop_start": float(band.loop_start), "loop_length": float(band.loop_length)})
	return result


# 混ぜる前に、帯の並び順で覚えに入る分のうち、もう覚えている音に「今のコマで使う」印を付ける。
# 先に付けないと、前の帯を読む時に後の帯の音を捨てて、読み直しが続く。
static func _keep(found: Array) -> void:
	var seen := {}
	var taken := _in_use()
	var count := taken.x
	var bytes := taken.y
	for item: Dictionary in found:
		var key := [item.path, item.stamp]
		if seen.has(key) or _used.get(key, -1) == _frame:
			continue
		seen[key] = true
		var size: int = _sizes.get(key, 0)
		if size < 0 or count >= SOURCE_ENTRIES or bytes + size > SOURCE_BYTES:
			continue
		count += 1
		bytes += size
		if _sources.has(key):
			_used[key] = _frame


# 覚えのうち今のコマで使った分の [本数, バイト数]。
static func _in_use() -> Vector2i:
	var result := Vector2i.ZERO
	for key: Array in _sources:
		if _used.get(key, -1) == _frame:
			result += Vector2i(1, _size_of(_sources[key]))
	return result


# [LL, LR, RL, RR]：出力 L = 入力 L*LL + 入力 R*LR、出力 R = 入力 L*RL + 入力 R*RR。
# 下見の音（_sync_audio_pan）と同じ順：モノラル化（左右を平均）→ Godot の定位（AudioEffectPanner）→ 音量。
static func mix_coefficients(gain: float, pan: float, mono: bool) -> Array:
	var p := pan / 100.0
	var left := clampf(1.0 - p, 0.0, 1.0)
	var right := clampf(1.0 + p, 0.0, 1.0)
	var ll := left
	var lr := 1.0 - right
	var rl := 1.0 - left
	var rr := right
	if mono:
		ll = (ll + lr) * 0.5
		lr = ll
		rl = (rl + rr) * 0.5
		rr = rl
	var g := maxf(gain, 0.0)
	return [ll * g, lr * g, rl * g, rr * g]


# bands の音（中身は held）を length 個混ぜ、片側（channel 1・2）か左右の平均にする。
static func _mixed(bands: Array, held: Dictionary, length: int, channel: int) -> PackedFloat64Array:
	var key := [bands, length]
	var pair: Array = _mixes.get(key, [])
	if pair.is_empty():
		var made_left := PackedFloat64Array()
		var made_right := PackedFloat64Array()
		made_left.resize(length)
		made_right.resize(length)
		for band: Dictionary in bands:
			_add(made_left, made_right, held[[band.path, band.stamp]], band)
		pair = [made_left, made_right]
		_mixes[key] = pair
	var left: PackedFloat64Array = pair[0]
	var right: PackedFloat64Array = pair[1]
	var result := PackedFloat64Array()
	result.resize(length)
	for i in length:
		var l := clampf(left[i], -32768.0, 32767.0)
		var r := clampf(right[i], -32768.0, 32767.0)
		result[i] = roundf(l if channel == 1 else (r if channel == 2 else (l + r) * 0.5))
	return result


# 1本の音を、48000 の番号 band.first から直線補間で足す。
static func _add(left: PackedFloat64Array, right: PackedFloat64Array, source: Dictionary, band: Dictionary) -> void:
	var coef: Array = band.coef
	var ll: float = coef[0]
	var lr: float = coef[1]
	var rl: float = coef[2]
	var rr: float = coef[3]
	var first: int = band.first
	var loop_start: float = band.loop_start
	var loop_length: float = band.loop_length
	var frames: int = source.frames
	var bits: int = source.bits
	var chunks: Array = source.get("chunks", [])
	# 少しずつ読む音は、読み終えた所まで（_ensure が窓の分は読んである）。
	if bits == 0:
		frames = mini(frames, int(source.get("count", 0)))
	var at_chunk := -1
	var current := PackedVector2Array()
	var step := float(source.rate) / RATE
	var channels: int = source.channels
	var bytes: PackedByteArray = source.bytes
	for k in left.size():
		var at := float(first + k)
		if loop_length > 0.0:
			at = loop_start + fposmod(at - loop_start, loop_length)
		var place := at * step
		if place < 0.0:
			continue
		var i := int(place)
		if i >= frames:
			continue
		var j := mini(i + 1, frames - 1)
		var f := place - i
		var l0 := 0.0
		var r0 := 0.0
		var l1 := 0.0
		var r1 := 0.0
		if bits == 16:
			var stride := channels * 2
			l0 = bytes.decode_s16(i * stride)
			l1 = bytes.decode_s16(j * stride)
			r0 = l0 if channels == 1 else float(bytes.decode_s16(i * stride + 2))
			r1 = l1 if channels == 1 else float(bytes.decode_s16(j * stride + 2))
		elif bits == 8:
			l0 = (bytes[i * channels] - 128) * 256.0
			l1 = (bytes[j * channels] - 128) * 256.0
			r0 = l0 if channels == 1 else (bytes[i * 2 + 1] - 128) * 256.0
			r1 = l1 if channels == 1 else (bytes[j * 2 + 1] - 128) * 256.0
		else:
			if i >> CHUNK_BITS != at_chunk:
				at_chunk = i >> CHUNK_BITS
				current = chunks[at_chunk]
			var a := current[i & CHUNK_MASK]
			var b := current[j & CHUNK_MASK] if j >> CHUNK_BITS == at_chunk else (chunks[j >> CHUNK_BITS] as PackedVector2Array)[j & CHUNK_MASK]
			l0 = a.x * 32768.0
			r0 = a.y * 32768.0
			l1 = b.x * 32768.0
			r1 = b.y * 32768.0
		var l := l0 + (l1 - l0) * f
		var r := r0 + (r1 - r0) * f
		left[k] += l * ll + r * lr
		right[k] += l * rl + r * rr


# ---- ファイルを読む ----
# 形：{frames, rate, bits（8・16 は WAV の中身、0 は chunks）, channels, bytes, chunks（CHUNK コマずつの左右）, count（chunks のコマ数）}。
# 読めないか覚えに入らなければ空。新しく読む数の上限に当たったら null。
# 覚えは今のコマで使っていない物だけを古い順に捨てる。
static func _source(path: String, stamp: int) -> Variant:
	_tick()
	var key := [path, stamp]
	if _sources.has(key):
		_used[key] = _frame
		return _sources[key]
	var known: int = _sizes.get(key, 0)
	if known < 0:
		return {}
	var taken := _in_use()
	if taken.x >= SOURCE_ENTRIES or taken.y + known > SOURCE_BYTES:
		return _no_room()
	if _decodes >= FRAME_DECODES:
		return null
	_decodes += 1
	var result := _decode(path)
	if result.is_empty():
		_sizes[key] = -1
		Assets._warn("getaudio-decode:" + path, "getaudio：音を読めないか、大きすぎます（64 MiB・10 分まで）")
		return result
	var size := _size_of(result)
	_sizes[key] = size
	if taken.y + size > SOURCE_BYTES:
		return _no_room()
	for oldest: Array in _sources.keys():
		if _sources.size() < SOURCE_ENTRIES and _source_bytes + size <= SOURCE_BYTES:
			break
		if _used.get(oldest, -1) != _frame:
			_source_bytes -= _size_of(_sources[oldest])
			_sources.erase(oldest)
			_used.erase(oldest)
	_sources[key] = result
	_used[key] = _frame
	_source_bytes += size
	return result


static func _no_room() -> Dictionary:
	Assets._warn("getaudio-room", "getaudio：覚えられる音（%d 本・256 MiB）に入らないファイルは飛ばします" % SOURCE_ENTRIES)
	return {}


# 少しずつ読む音は、読み終えた時の大きさで数える（読み進めても覚えの上限を超えないように）。
static func _size_of(source: Dictionary) -> int:
	if source.is_empty():
		return 0
	var used := (source.bytes as PackedByteArray).size() + int(source.get("count", 0)) * 8
	return maxi(used, int(source.get("reserve", 0)))


static func _decode(path: String) -> Dictionary:
	var extension := path.get_extension().to_lower()
	var raw := FileAccess.file_exists(path)
	if raw:
		var file := FileAccess.open(path, FileAccess.READ)
		if file == null or file.get_length() > FILE_LIMIT:
			return {}
		file.close()
	if raw and extension == "wav":
		var direct := _wav(FileAccess.get_file_as_bytes(path))
		if direct.has("frames"):
			return direct if float(direct.frames) / float(direct.rate) <= SECONDS_LIMIT else {}
	var stream: AudioStream = null
	if ResourceLoader.exists(path, "AudioStream"):
		stream = ResourceLoader.load(path, "AudioStream") as AudioStream
	elif raw and extension == "wav":
		stream = AudioStreamWAV.load_from_file(path)
	elif raw:
		# Opus の ogg は追加の形式（ffmpeg）なので読まない（中で null になる）。
		stream = Waveform._load_compressed(path, extension)
	return _mix_down(stream)


# 8・16bit の PCM の WAV は中身をそのまま持つ。ほかの形式は空（別の読み方を使う）。
static func _wav(bytes: PackedByteArray) -> Dictionary:
	if bytes.size() < 44 or bytes.slice(0, 4).get_string_from_ascii() != "RIFF" or bytes.slice(8, 12).get_string_from_ascii() != "WAVE":
		return {}
	var at := 12
	var channels := 0
	var rate := 0
	var bits := 0
	for _chunk in 128:
		if at + 8 > bytes.size():
			break
		var tag := bytes.slice(at, at + 4).get_string_from_ascii()
		var length := bytes.decode_u32(at + 4)
		var start := at + 8
		if tag == "fmt " and length >= 16 and start + 16 <= bytes.size():
			channels = bytes.decode_u16(start + 2)
			rate = bytes.decode_u32(start + 4)
			bits = bytes.decode_u16(start + 14)
			if bytes.decode_u16(start) != 1 or bits not in [8, 16] or channels not in [1, 2] \
					or bytes.decode_u16(start + 12) != channels * (bits >> 3) or rate < 1000 or rate > 384000:
				return {}
		elif tag == "data":
			if channels == 0:
				return {}
			var stride := channels * (bits >> 3)
			var frames := int(mini(length, bytes.size() - start) / stride)
			if frames <= 0:
				return {}
			return {"frames": frames, "rate": rate, "bits": bits, "channels": channels,
				"bytes": bytes.slice(start, start + frames * stride), "chunks": [], "count": 0}
		at = start + length + (length & 1)
	return {}


# 出力の速さ（AudioServer.get_mix_rate()）で左右を全部読む。波形表示と同じ読み方。
static func _mix_down(stream: AudioStream) -> Dictionary:
	if stream == null:
		return {}
	var seconds := stream.get_length()
	if seconds <= 0.0 or seconds > SECONDS_LIMIT:
		return {}
	var rate := AudioServer.get_mix_rate()
	var frames := maxi(1, roundi(seconds * rate))
	var playback := stream.instantiate_playback()
	if playback == null:
		return {}
	playback.start()
	# 中身は _ensure が要る所まで読む。初めの1回分だけ読んで、読めない音を確かめる。
	var source := {"frames": frames, "rate": roundi(rate), "bits": 0, "channels": 2, "bytes": PackedByteArray(),
		"chunks": [], "count": 0, "playback": playback, "reserve": frames * 8}
	_read_more(source, 1)
	if int(source.count) == 0:
		return {}
	return source


# 窓（band.first から length 個）を混ぜるのに要る、元の音のコマ数。繰り返しがあれば全部。
static func _needed(source: Dictionary, band: Dictionary, length: int) -> int:
	if not source.has("playback"):
		return 0
	if float(band.loop_length) > 0.0:
		return int(source.frames)
	var last := float(int(band.first) + length) * float(source.rate) / RATE
	return mini(int(source.frames), int(last) + 2)


# 少しずつ読む音を、upto コマまで読む。このコマで読める量を使い切ったら false（残りは次のコマ）。
static func _ensure(source: Dictionary, upto: int) -> bool:
	if not source.has("playback"):
		return true
	var have := _count(source)
	if have >= upto:
		return true
	var budget := FRAME_DECODE_FRAMES - _decoded
	if budget <= 0:
		return false
	var want := mini(upto - have, budget)
	var read := _read_more(source, want)
	_decoded += read
	_progress += read
	return not source.has("playback") or _count(source) >= upto


static func _count(source: Dictionary) -> int:
	return int(source.get("count", 0))


# 続きを want コマ以上（DECODE_BLOCK 単位）読む。読み終えたら再生を止め、frames を実際の数にする。読んだ数を返す。
# 読む区切りは全部を一度に読んだ時と同じ（DECODE_BLOCK ずつ）なので、値も同じになる。
static func _read_more(source: Dictionary, want: int) -> int:
	var playback: AudioStreamPlayback = source.playback
	var frames: int = source.frames
	var chunks: Array = source.chunks
	var count: int = source.count
	# 途中の切れを外してから足す（配列が持ったままだと、足すたびに切れを写してしまう）。
	var tail := PackedVector2Array()
	if not chunks.is_empty() and count < chunks.size() * CHUNK:
		tail = chunks.pop_back()
	var read := 0
	var finished := false
	while read < want:
		if count >= frames:
			finished = true
			break
		var block := playback.mix_audio(1.0, mini(DECODE_BLOCK, frames - count))
		if block.is_empty():
			finished = true
			break
		count += block.size()
		read += block.size()
		while not block.is_empty():
			var room := CHUNK - tail.size()
			if block.size() <= room:
				tail.append_array(block)
				block = PackedVector2Array()
			else:
				tail.append_array(block.slice(0, room))
				block = block.slice(room)
			if tail.size() >= CHUNK:
				chunks.append(tail)
				tail = PackedVector2Array()
		if not playback.is_playing():
			finished = true
			break
	if not tail.is_empty():
		chunks.append(tail)
	source.count = count
	if count >= frames:
		finished = true
	if finished:
		playback.stop()
		source.erase("playback")
		source.frames = count
	return read


# ---- 周波数 ----
# 2048 個の実数（ハン窓を掛ける）の FFT の大きさを 1024 本返す。いっぱいの正弦波1本で約 32767。
# 実数 2048 個を複素数 1024 個にまとめて計算し、後でほどく（計算を半分にする）。
static func magnitudes(samples: PackedFloat64Array) -> PackedFloat64Array:
	_prepare_fft()
	var half := BINS
	var re := PackedFloat64Array()
	var im := PackedFloat64Array()
	re.resize(half)
	im.resize(half)
	for i in half:
		var to := _reverse[i]
		re[to] = samples[i * 2] * _window[i * 2]
		im[to] = samples[i * 2 + 1] * _window[i * 2 + 1]
	var size := 2
	while size <= half:
		var span := size >> 1
		var stride := half / size
		for k in span:
			var c := _cos[k * stride]
			var s := _sin[k * stride]
			var a := k
			while a < half:
				var b := a + span
				var tr := re[b] * c - im[b] * s
				var ti := re[b] * s + im[b] * c
				re[b] = re[a] - tr
				im[b] = im[a] - ti
				re[a] += tr
				im[a] += ti
				a += size
		size <<= 1
	var result := PackedFloat64Array()
	result.resize(BINS)
	var scale := 4.0 / FFT_SIZE
	for k in BINS:
		var mirror := (half - k) % half
		var er := (re[k] + re[mirror]) * 0.5
		var ei := (im[k] - im[mirror]) * 0.5
		var odd_r := (im[k] + im[mirror]) * 0.5
		var odd_i := (re[mirror] - re[k]) * 0.5
		var c := _split_cos[k]
		var s := _split_sin[k]
		var xr := er + odd_r * c - odd_i * s
		var xi := ei + odd_r * s + odd_i * c
		result[k] = sqrt(xr * xr + xi * xi) * scale
	return result


static func _prepare_fft() -> void:
	if not _reverse.is_empty():
		return
	_reverse.resize(BINS)
	for i in BINS:
		var v := i
		var r := 0
		for _bit in 10:
			r = (r << 1) | (v & 1)
			v >>= 1
		_reverse[i] = r
	_cos.resize(BINS >> 1)
	_sin.resize(BINS >> 1)
	for k in BINS >> 1:
		_cos[k] = cos(-TAU * k / BINS)
		_sin[k] = sin(-TAU * k / BINS)
	_split_cos.resize(BINS)
	_split_sin.resize(BINS)
	for k in BINS:
		_split_cos[k] = cos(-TAU * k / FFT_SIZE)
		_split_sin[k] = sin(-TAU * k / FFT_SIZE)
	_window.resize(FFT_SIZE)
	for i in FFT_SIZE:
		_window[i] = 0.5 - 0.5 * cos(TAU * i / FFT_SIZE)


# 1024 本を count 本に等分し、各本の最大を取る。
static func _grouped(spectrum: PackedFloat64Array, count: int) -> Array:
	var result := []
	result.resize(count)
	for i in count:
		@warning_ignore("integer_division")
		var from := i * BINS / count
		@warning_ignore("integer_division")
		var to := (i + 1) * BINS / count
		var top := 0.0
		for k in range(from, to):
			top = maxf(top, spectrum[k])
		result[i] = roundf(top)
	return result
