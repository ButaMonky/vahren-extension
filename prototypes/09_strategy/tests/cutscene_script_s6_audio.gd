# スクリプト制御の obj.getaudio（#2673 段階6b）を確かめる。画面なし。
# 音は試験の中で一時フォルダ（user://）に作る。
extends SceneTree

const ScriptControl := preload("res://scripts/strategy/cutscene_script_control.gd")
const Assets := preload("res://scripts/strategy/cutscene_script_assets.gd")
const ScriptAudio := preload("res://scripts/strategy/cutscene_script_audio.gd")
const Cuts := preload("res://scripts/strategy/cutscene_sample.gd")
const Filters := preload("res://scripts/strategy/cutscene_filter_objects.gd")
const Moves := preload("res://scripts/strategy/cutscene_object_motion_effects.gd")

const BUNDLED := "res://data/strategy"
# 48000 の FFT 2048 点で、ちょうど 100 番目の周波数。
const TONE := 100 * 48000.0 / 2048.0

var passed := 0
var failed := 0
var home := ""
var work := ""


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	home = ProjectSettings.globalize_path("user://script-audio-%s" % Time.get_ticks_usec())
	work = home.path_join("work")
	DirAccess.make_dir_recursive_absolute(work)
	Assets.root = work
	_make_sounds()
	await _pcm()
	await _frequency()
	await _mixing()
	await _refusals()
	await _limits()
	await _cache_room()
	await _split()
	await _pan_matches_preview()
	_timing()
	# 止めた再生は音のスレッドが手放すまで少し残るので待つ。
	for i in 20:
		await _next()
		OS.delay_msec(5)
	Assets.root = BUNDLED
	Assets.clear()
	_remove(home)
	print("結果: 成功 %d / 失敗 %d" % [passed, failed])
	quit(0 if failed == 0 else 1)


func _check(ok: bool, label: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		print("失敗: ", label)


func _remove(path: String) -> void:
	for name: String in DirAccess.get_files_at(path):
		DirAccess.remove_absolute(path.path_join(name))
	for name: String in DirAccess.get_directories_at(path):
		_remove(path.path_join(name))
	DirAccess.remove_absolute(path)


# 左右の大きさ（16bit）の正弦波、または一定の値の WAV を作る。frequency が 0 なら一定の値。
func _wav(name: String, rate: int, seconds: float, frequency: float, left: int, right: int, bits := 16, channels := 2) -> void:
	var frames := int(rate * seconds)
	var width := bits >> 3
	var bytes := PackedByteArray()
	bytes.resize(44 + frames * channels * width)
	for i in 4:
		bytes[i] = "RIFF".unicode_at(i)
		bytes[8 + i] = "WAVE".unicode_at(i)
		bytes[12 + i] = "fmt ".unicode_at(i)
		bytes[36 + i] = "data".unicode_at(i)
	bytes.encode_u32(4, bytes.size() - 8)
	bytes.encode_u32(16, 16)
	bytes.encode_u16(20, 3 if bits == 32 else 1)
	bytes.encode_u16(22, channels)
	bytes.encode_u32(24, rate)
	bytes.encode_u32(28, rate * channels * width)
	bytes.encode_u16(32, channels * width)
	bytes.encode_u16(34, bits)
	bytes.encode_u32(40, frames * channels * width)
	for i in frames:
		var wave := 1.0 if frequency == 0.0 else sin(TAU * frequency * i / rate)
		for c in channels:
			var value := (left if c == 0 else right) * wave
			var at := 44 + (i * channels + c) * width
			if bits == 16:
				bytes.encode_s16(at, roundi(value))
			elif bits == 8:
				bytes[at] = 128 + roundi(value / 256.0)
			else:
				bytes.encode_float(at, value / 32768.0)
	var file := FileAccess.open(work.path_join(name), FileAccess.WRITE)
	file.store_buffer(bytes)
	file.close()


func _make_sounds() -> void:
	_wav("tone.wav", 48000, 1.0, TONE, 16000, 8000)
	_wav("tone441.wav", 44100, 1.0, TONE, 16000, 16000)
	_wav("eight.wav", 48000, 0.5, 0.0, 12800, -6400, 8)
	_wav("float.wav", 44100, 0.5, TONE, 16000, 16000, 32)
	_wav("mono.wav", 48000, 0.5, 0.0, 5000, 5000, 16, 1)
	_wav("a.wav", 48000, 3.0, 0.0, 10000, 6000)
	_wav("b.wav", 48000, 3.0, 0.0, 2000, 2000)
	_wav("v.wav", 48000, 3.0, 0.0, 100, 100)
	_wav("ramp.wav", 48000, 4.0, 3.0, 20000, 20000)
	for i in 10:
		_wav("n%d.wav" % i, 48000, 0.2, 0.0, 100 + i, 100 + i)
	for i in 9:
		_wav("p%d.wav" % i, 48000, 3.0, 0.0, 1000 + i, 1000 + i)
	var file := FileAccess.open(work.path_join("bad.flac"), FileAccess.WRITE)
	file.store_string("fLaC")
	file.close()


# 次の画面の更新（1コマの上限が戻る）。
func _next() -> void:
	await process_frame


func _lua(source: String, time := 0.0) -> Dictionary:
	return ScriptControl.run(source, ScriptControl.values_of({}, time, 4.0, 0))


# source の結果（ox）が expect（差 tolerance まで）。
func _ox(source: String, expect: float, label: String, tolerance := 0.5, time := 0.0) -> void:
	var r := _lua(source, time)
	_check(r.problem == "" and absf(float(r.get("ox", INF)) - expect) <= tolerance, "%s %s（期待 %s）" % [label, [r.get("problem"), r.get("ox")], expect])


func _pcm() -> void:
	await _next()
	var expect := func(i: int, rate: int, amplitude: float) -> float: return amplitude * sin(TAU * TONE * i / rate)
	var head := "local n, rate, b = obj.getaudio(nil, 'tone.wav', %s, 100); "
	_ox(head % "'pcm'" + "obj.ox = n * 100000 + rate", 100.0 * 100000 + 48000, "pcm の個数と速さ")
	_ox(head % "'pcm'" + "obj.ox = b[10]", expect.call(9, 48000, 12000.0), "pcm の左右平均", 1.0)
	_ox(head % "'pcm.l'" + "obj.ox = b[10]", expect.call(9, 48000, 16000.0), "pcm の左", 1.0)
	_ox(head % "'pcm.r'" + "obj.ox = b[10]", expect.call(9, 48000, 8000.0), "pcm の右", 1.0)
	# 表に書き込む・省くと 1024・上限 4096。
	_ox("local t = {} local n = obj.getaudio(t, 'tone.wav', 'pcm.l') obj.ox = n * 100 + #t", 1024.0 * 100 + 1024, "省くと 1024 で表に書く")
	_ox("local n = obj.getaudio(nil, 'tone.wav', 'pcm', 100000) obj.ox = n", 4096.0, "上限 4096")
	# 物の時刻の位置から読む。
	_ox("local n, r, b = obj.getaudio(nil, 'tone.wav', 'pcm.l', 4) obj.ox = b[1]", expect.call(12000, 48000, 16000.0), "obj.time の位置", 1.0, 0.25)
	# 終わりより後は 0。
	_ox("local n, r, b = obj.getaudio(nil, 'tone.wav', 'pcm', 4) obj.ox = n * 10 + b[1]", 40.0, "範囲外の時刻は 0", 0.0, 3.0)
	await _next()
	_ox("local n, rate, b = obj.getaudio(nil, 'tone441.wav', 'pcm.l', 200) obj.ox = rate", 48000.0, "44100 でも rate は 48000")
	_ox("local n, rate, b = obj.getaudio(nil, 'tone441.wav', 'pcm.l', 200) obj.ox = b[101]", expect.call(100, 48000, 16000.0), "44100 の直線補間", 120.0)
	_ox("local n, rate, b = obj.getaudio(nil, 'eight.wav', 'pcm.l', 4) obj.ox = b[1]", 12800.0, "8bit の左")
	await _next()
	_ox("local n, rate, b = obj.getaudio(nil, 'eight.wav', 'pcm.r', 4) obj.ox = b[1]", -6400.0, "8bit の右")
	_ox("local n, rate, b = obj.getaudio(nil, 'mono.wav', 'pcm.r', 4) obj.ox = b[1]", 5000.0, "モノラルは左右同じ")
	await _next()
	# mix_audio は数サンプル遅れるので、周波数で確かめる。
	_ox(_peak(1024).replace("FILE", "'float.wav'") + "obj.ox = at - 1", 100.0, "ほかの形式は mix_audio（直接読まない WAV）", 0.0)


func _peak(size: int) -> String:
	return "local n, rate, b = obj.getaudio(nil, FILE, 'spectrum', %d) local top, at = -1, 0 for i = 1, n do if b[i] > top then top, at = b[i], i end end " % size


func _frequency() -> void:
	await _next()
	for file: String in ["'tone.wav'", "'tone441.wav'"]:
		var source: String = _peak(1024).replace("FILE", file)
		_ox(source + "obj.ox = at - 1", 100.0, "spectrum の一番強い本 " + file, 0.0)
		await _next()
	_ox(_peak(1024).replace("FILE", "'tone441.wav'") + "obj.ox = top", 16000.0, "spectrum の大きさ（振幅と同じくらい）", 250.0)
	await _next()
	_ox(_peak(32).replace("FILE", "'tone.wav'") + "obj.ox = n * 100 + at - 1", 32.0 * 100 + 3.0, "32 本に等分した時の本", 0.0)
	_ox("local n = obj.getaudio(nil, 'tone.wav', 'spectrum') obj.ox = n", 32.0, "spectrum は省くと 32")
	_ox("local n, rate, b = obj.getaudio(nil, 'tone.wav', 'fourier', 5) obj.ox = n * 100000 + #b", 1024.0 * 100000 + 1024, "fourier は 1024 個")
	await _next()
	_ox("local n, rate, b = obj.getaudio(nil, 'tone.wav', 'fourier.l') obj.ox = b[101]", 16000.0, "fourier.l の 100 番目", 200.0)


# 物に付けたスクリプトを、帯の時刻を通して動かす（本番と同じ道）。戻り値は obj.ox。
func _through(shot: Dictionary, at: float, source: String, object_id := "o") -> float:
	var found := {}
	for track: Dictionary in shot.tracks:
		if track.id == object_id:
			found = track.duplicate(true)
	found.attached_effects = [{"kind": Filters.EFFECT, "enabled": true, "filter_name": "スクリプト制御",
		"filter_options": {"スクリプト": source}, "properties": {}}]
	var pose := {"x": 0.0, "y": 0.0}
	var age := at - Cuts.key_origin(found)
	Moves.apply("frame_clip", found, pose, age, float(found.end) - Cuts.key_origin(found), [], shot)
	return float(pose.x)


func _band(id: String, source: String, more := {}) -> Dictionary:
	var track := {"id": id, "kind": "audio", "start": 0.0, "end": 3.0, "source": work.path_join(source), "properties": {"volume": 1.0, "pan": 0.0}}
	track.merge(more, true)
	return track


func _scene(bands: Array, more := {}) -> Dictionary:
	var tracks: Array = bands.duplicate()
	tracks.append({"id": "o", "kind": "frame_clip", "start": 0.0, "end": 4.0})
	var shot := {"duration": 4.0, "layer_order": "free", "tracks": tracks}
	shot.merge(more, true)
	return shot


const LEFT := "local n, r, b = obj.getaudio(nil, 'audiobuffer', 'pcm.l', 4) obj.ox = b[1]"
const RIGHT := "local n, r, b = obj.getaudio(nil, 'audiobuffer', 'pcm.r', 4) obj.ox = b[1]"


func _mix(shot: Dictionary, at: float, left: float, right: float, label: String) -> void:
	# デコードは1コマ2本までなので、2回のコマに分けて読み込ませる。
	for i in 2:
		_through(shot, at, LEFT)
		await _next()
	var l := _through(shot, at, LEFT)
	var r := _through(shot, at, RIGHT)
	_check(absf(l - left) <= 1.0 and absf(r - right) <= 1.0, "%s 左右 %s（期待 %s）" % [label, [l, r], [left, right]])


func _mixing() -> void:
	await _next()
	await _mix(_scene([]), 1.0, 0.0, 0.0, "帯が無ければ 0")
	_check(_through(_scene([]), 1.0, "local n, r, b = obj.getaudio(nil, 'audiobuffer', 'pcm', 7) obj.ox = n * 100 + r / 1000 + #b * 0.001") == 748.007, "帯が無くても n = size")
	await _mix(_scene([_band("a", "a.wav")]), 1.0, 10000.0, 6000.0, "帯1本")
	await _mix(_scene([_band("a", "a.wav"), _band("b", "b.wav")]), 1.0, 12000.0, 8000.0, "2本を足す")
	await _mix(_scene([_band("a", "a.wav", {"properties": {"volume": 0.5}})]), 1.0, 5000.0, 3000.0, "帯の音量")
	await _mix(_scene([_band("a", "a.wav", {"properties": {"volume": 1.0, "pan": 50.0}})]), 1.0, 5000.0, 11000.0, "右寄せ")
	await _mix(_scene([_band("a", "a.wav", {"properties": {"volume": 1.0, "pan": -100.0}})]), 1.0, 16000.0, 0.0, "左端")
	await _mix(_scene([_band("a", "a.wav", {"attached_effects": [_effect("モノラル化", {})]})]), 1.0, 8000.0, 8000.0, "モノラル化")
	var fade := _effect("音量フェード", {"filter_45_01": 2.0, "filter_45_02": 0.0})
	await _mix(_scene([_band("a", "a.wav", {"attached_effects": [fade]})]), 1.0, 5000.0, 3000.0, "フェード")
	await _mix(_scene([_band("a", "a.wav", {"attached_effects": [_effect("音量調整", {"filter_47_01": 50.0, "filter_47_02": 0.0})]})]),
		1.0, 5000.0, 3000.0, "音量調整")
	var music := _band("a", "a.wav", {"audio_group": "music"})
	await _mix(_scene([music], {"audio_mix": {"music": 25.0}}), 1.0, 2500.0, 1500.0, "audio_mix の区分")
	var voice := _band("v", "v.wav", {"audio_group": "voice"})
	await _mix(_scene([music, voice], {"audio_mix": {"duck_music": 50.0}}), 1.0, 5100.0, 3100.0, "台詞の帯で音楽を下げる")
	await _mix(_scene([music, voice], {"audio_mix": {"duck_music": 50.0, "voice": 0.0}}), 1.0, 10000.0, 6000.0, "voice が 0 なら下げない")
	var silent := _band("v", "v.wav", {"audio_group": "voice", "properties": {"volume": 0.0}})
	await _mix(_scene([music, silent], {"audio_mix": {"duck_music": 50.0}}), 1.0, 10000.0, 6000.0, "音量 0 の台詞では下げない")
	var past := _band("v", "v.wav", {"audio_group": "voice", "source_in": 10.0})
	await _mix(_scene([music, past], {"audio_mix": {"duck_music": 50.0}}), 1.0, 10000.0, 6000.0, "終わりを過ぎた台詞では下げない")
	await _mix(_scene([_band("a", "a.wav", {"layer": 3})], {"layer_settings": {"3": {"volume": 50.0}}}), 1.0, 5000.0, 3000.0, "レイヤー設定の音量")
	await _mix(_scene([_band("a", "a.wav", {"enabled": false})]), 1.0, 0.0, 0.0, "無効の帯")
	await _mix(_scene([_band("a", "a.wav", {"start": 2.0})]), 1.0, 0.0, 0.0, "まだ始まらない帯")
	var buffer := {"id": "buf", "kind": "audio", "start": 0.0, "end": 3.0, "source": "", "layer": 2, "clear_audio_buffer": true,
		"properties": {"volume": 0.5, "pan": 0.0}}
	await _mix(_scene([_band("a", "a.wav", {"layer": 1}), buffer]), 1.0, 5000.0, 3000.0, "オーディオバッファの帯")
	# 繰り返し：0.2 秒の素材を 1 秒の位置で読む。
	var looped := _band("a", "n0.wav", {"audio_loop": true})
	await _mix(_scene([looped]), 1.0, 100.0, 100.0, "繰り返し")
	# 値は場面の時刻だけで決まり、何度呼んでも、装置の音量を変えても同じ。
	var shot := _scene([_band("r", "ramp.wav")])
	var first := _through(shot, 1.05, LEFT)
	await _next()
	_check(absf(first - 20000.0 * sin(TAU * 3.0 * 1.05)) <= 2.0 and _through(shot, 1.05, LEFT) == first, "場面の時刻の位置 %s" % first)
	var before := AudioServer.get_bus_volume_db(0)
	AudioServer.set_bus_volume_db(0, -30.0)
	ScriptAudio._results.clear()
	_check(_through(shot, 1.05, LEFT) == first, "装置の音量を変えても同じ")
	AudioServer.set_bus_volume_db(0, before)
	# 場面や帯の番号が無い（テキストの <?…?> や文字ごとの呼び出し）は全部 0。
	_ox("local n, r, b = obj.getaudio(nil, 'audiobuffer', 'pcm', 4) obj.ox = n * 100 + b[1]", 400.0, "場面が無ければ 0", 0.0)
	var pose := {"x": 0.0}
	Moves.apply("frame_clip", {"id": "gone", "kind": "frame_clip", "start": 0.0, "end": 4.0, "attached_effects": [
		{"kind": Filters.EFFECT, "enabled": true, "filter_name": "スクリプト制御", "filter_options": {"スクリプト": LEFT}, "properties": {}}]},
		pose, 1.0, 4.0, [], shot)
	_check(pose.x == 0.0, "帯が場面に無ければ 0")
	# フィルタオブジェクトで場面を上下に分けた上の子画面でも、元の場面の音を読める。
	var filtered := _scene([_band("a", "a.wav", {"layer": 1})])
	filtered.tracks[1]["layer"] = 2
	filtered.tracks.append({"id": "f", "kind": Filters.IMAGE, "start": 0.0, "end": 4.0, "layer": 3, "filter_name": "ぼかし",
		"filter_options": {}, "properties": {}})
	Filters.initialize(filtered.tracks.back(), "ぼかし")
	var split := Cuts._filter_object_split(filtered, 1.0, 4.0, {})
	_check(not split.is_empty() and split.compositions[0].shot.tracks.size() == 1
		and _through(split.compositions[0].shot, 1.0, LEFT) == 10000.0, "分けた子画面の中でも音の帯が読める")


func _effect(name: String, properties: Dictionary) -> Dictionary:
	var item := {"kind": Filters.AUDIO_EFFECT, "enabled": true}
	Filters.initialize(item, name)
	item.properties.merge(properties, true)
	return item


func _refusals() -> void:
	await _next()
	var outside := home.path_join("outside.wav")
	_wav("../outside.wav", 48000, 0.2, 0.0, 100, 100)
	for name: String in ["'../outside.wav'", "'%s'" % outside, "'bad.flac'", "'x.m4a'", "'missing.wav'", "''", "'res://icon.wav'"]:
		_ox("local n, rate, b = obj.getaudio(nil, %s, 'pcm', 4) obj.ox = n + rate + (b == nil and 0 or 1)" % name, 0.0, "読めない指定 " + name, 0.0)
	var odd := ["obj.getaudio(1, 'tone.wav', 'pcm')", "obj.getaudio(nil, 1, 'pcm')", "obj.getaudio(nil, 'tone.wav', 1)",
		"obj.getaudio(nil, 'tone.wav', 'wave')", "obj.getaudio(nil, 'tone.wav', 'pcm', 'x')", "obj.getaudio(nil, 'tone.wav', 'pcm', 0)",
		"obj.getaudio(nil, 'tone.wav', 'pcm', 0/0)", "obj.getaudio(nil, 'tone.wav', 'pcm', 1/0)", "obj.getaudio()", "obj.getaudio({}, 'tone.wav')"]
	for call: String in odd:
		_ox("local n, rate = %s obj.ox = n * 10 + rate + 1" % call, 1.0, "変な引数は 0, 0 " + call, 0.0)
	await _mix(_scene([_band("a", "a.wav"), _band("x", "bad.flac"), _band("m", "x.m4a"), _band("o", "../outside.wav"),
		{"id": "e", "kind": "audio", "start": 0.0, "end": 3.0, "source": "", "properties": {}}]), 1.0, 10000.0, 6000.0, "読めない帯は飛ばす")


func _limits() -> void:
	await _next()
	_ox("local n for i = 1, 8 do n = obj.getaudio(nil, 'tone.wav', 'pcm', i) end local m, r = obj.getaudio(nil, 'tone.wav', 'pcm', 9) obj.ox = n * 100 + m + r",
		800.0, "1回の文で 9 回目は 0, 0", 0.0)
	# FFT は1コマ 8 回まで。覚えにある値は数えない。
	await _next()
	var eight := "local k = 0 for i = 1, 8 do if obj.getaudio(nil, 'tone.wav', 'spectrum', 40 + i) > 0 then k = k + 1 end end obj.ox = k"
	_ox(eight, 8.0, "8 回の FFT", 0.0)
	_ox("local n, r = obj.getaudio(nil, 'tone.wav', 'spectrum', 99) obj.ox = n + r", 0.0, "9 回目の FFT は 0, 0", 0.0)
	_ox(eight, 8.0, "覚えにある値は数えない", 0.0)
	await _next()
	_ox("obj.ox = obj.getaudio(nil, 'tone.wav', 'spectrum', 99)", 99.0, "次のコマはまた計算する", 0.0)
	# 計算は1コマ 32 回まで。
	await _next()
	var many := "local k = 0 for i = 1, 8 do if obj.getaudio(nil, 'tone.wav', 'pcm', BASE + i) > 0 then k = k + 1 end end obj.ox = k"
	for i in 4:
		_ox(many.replace("BASE", str(500 + i * 10)), 8.0, "計算 %d 組目" % i, 0.0)
	_ox(many.replace("BASE", "600"), 0.0, "33 回目の計算は 0, 0", 0.0)
	# デコードは1コマ 2 本まで。
	await _next()
	_ox("local k = 0 for i = 1, 4 do if obj.getaudio(nil, 'n' .. i .. '.wav', 'pcm', 4) > 0 then k = k + 1 end end obj.ox = k",
		2.0, "新しいファイルは1コマ 2 本まで", 0.0)
	await _next()
	_ox("local k = 0 for i = 1, 4 do if obj.getaudio(nil, 'n' .. i .. '.wav', 'pcm', 4) > 0 then k = k + 1 end end obj.ox = k",
		4.0, "次のコマは残りを読む", 0.0)
	for i in 8:
		await _next()
		_lua("obj.getaudio(nil, 'n%d.wav', 'pcm', 5) obj.getaudio(nil, 'n%d.wav', 'pcm', 5)" % [i + 2, i + 1])
	_check(ScriptAudio._sources.size() <= 8, "覚える音は 8 本まで %d" % ScriptAudio._sources.size())
	# 混ぜる帯は 32 本まで。
	var bands: Array = []
	for i in 40:
		bands.append(_band("m%d" % i, "n0.wav", {"end": 3.0, "audio_loop": true}))
	await _mix(_scene(bands), 1.0, 3200.0, 3200.0, "帯は 32 本まで")


# 覚え（8 本）に入らない9本目の帯は飛ばし、残りは読み直さずに同じ値を返し続ける。
func _cache_room() -> void:
	var bands: Array = []
	for i in 9:
		bands.append(_band("p%d" % i, "p%d.wav" % i))
	var shot := _scene(bands)
	for i in 4:
		await _next()
		_through(shot, 1.0, LEFT)
	# 1000 + i を 0〜7 の8本分足した値。
	for i in 3:
		await _next()
		var got := _through(shot, 1.0 + i * 0.25, LEFT)
		_check(got == 8028.0 and ScriptAudio._decodes == 0, "9本目は飛ばして8本分 %s 読み直し %d" % [got, ScriptAudio._decodes])
	# ファイル指定の呼び出しを先に併用すると、混ぜる側は7本になる（毎コマ同じ値で、読み直さない）。
	var both := "obj.getaudio(nil, 'ramp.wav', 'pcm', 4) " + LEFT
	for i in 2:
		await _next()
		_through(shot, 1.0, both)
	for i in 3:
		await _next()
		ScriptAudio._results.clear()
		var got := _through(shot, 1.0, both)
		_check(got == 7021.0 and ScriptAudio._decodes == 0, "併用は7本分 %s 読み直し %d" % [got, ScriptAudio._decodes])


func _split() -> void:
	await _next()
	var shot := _scene([_band("r", "ramp.wav", {"end": 4.0})])
	var cut_object := Cuts.split_track(shot, 1, 1.25, "o2")
	_check(cut_object.problem == "", "物の帯を分割できる " + str(cut_object.problem))
	var cut_both := Cuts.split_track(cut_object.shot, 0, 1.75, "r2")
	_check(cut_both.problem == "", "音の帯を分割できる " + str(cut_both.problem))
	for at: float in [1.3, 1.75, 2.0, 2.6]:
		await _next()
		var whole := _through(shot, at, LEFT)
		var half := _through(cut_both.shot, at, LEFT, "o2")
		_check(whole == half and absf(whole - 20000.0 * sin(TAU * 3.0 * at)) <= 2.0, "分割した帯でも同じ値 %s %s" % [at, [whole, half]])


# 左右の混ぜ方の式が、下見の音（モノラル化の後に定位）と同じか、実際の音の通り道に通して確かめる。
func _pan_matches_preview() -> void:
	for case: Array in [[0.5, false], [-0.7, false], [1.0, false], [0.3, true]]:
		var pan: float = case[0]
		var mono: bool = case[1]
		var index := AudioServer.bus_count
		AudioServer.add_bus()
		var bus := "s6pan%d" % index
		AudioServer.set_bus_name(index, bus)
		var merge := AudioEffectStereoEnhance.new()
		merge.pan_pullout = 0.0 if mono else 1.0
		merge.time_pullout_ms = 0.0
		merge.surround = 0.0
		AudioServer.add_bus_effect(index, merge)
		var panner := AudioEffectPanner.new()
		panner.pan = pan
		AudioServer.add_bus_effect(index, panner)
		var capture := AudioEffectCapture.new()
		capture.buffer_length = 1.0
		AudioServer.add_bus_effect(index, capture)
		var player := AudioStreamPlayer.new()
		player.stream = AudioStreamWAV.load_from_file(work.path_join("a.wav"))
		player.bus = bus
		root.add_child(player)
		player.play()
		var got := Vector2.ZERO
		for i in 400:
			await _next()
			OS.delay_msec(2)
			if capture.get_frames_available() > 4096:
				var frames := capture.get_buffer(capture.get_frames_available())
				got = frames[frames.size() - 1]
				break
		player.stop()
		player.free()
		AudioServer.remove_bus(index)
		var coef := ScriptAudio.mix_coefficients(1.0, pan * 100.0, mono)
		var expect := Vector2(10000.0 * float(coef[0]) + 6000.0 * float(coef[1]), 10000.0 * float(coef[2]) + 6000.0 * float(coef[3]))
		_check((got * 32768.0).distance_to(expect) <= 30.0, "下見の音と同じ定位 pan=%s mono=%s 実際 %s 式 %s" % [pan, mono, got * 32768.0, expect])


# FFT と混ぜる計算の時間（報告用）。
func _timing() -> void:
	var data := PackedFloat64Array()
	data.resize(2048)
	for i in 2048:
		data[i] = sin(i * 0.1) * 20000.0
	ScriptAudio.magnitudes(data)
	var start := Time.get_ticks_usec()
	for i in 20:
		ScriptAudio.magnitudes(data)
	print("FFT 1回: %.2f ms" % ((Time.get_ticks_usec() - start) / 20000.0))
	var source: Dictionary = ScriptAudio._wav(FileAccess.get_file_as_bytes(work.path_join("a.wav")))
	start = Time.get_ticks_usec()
	for i in 20:
		var left := PackedFloat64Array()
		var right := PackedFloat64Array()
		left.resize(2048)
		right.resize(2048)
		ScriptAudio._add(left, right, source, {"coef": [1.0, 0.0, 0.0, 1.0], "first": 0, "loop_start": 0.0, "loop_length": 0.0})
	print("帯1本 2048 個の足し込み: %.2f ms" % ((Time.get_ticks_usec() - start) / 20000.0))
