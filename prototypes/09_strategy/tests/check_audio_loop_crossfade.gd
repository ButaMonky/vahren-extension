# 共通BGMが、再生開始・名前付き区間・復帰でC++に正しい区間と指定を渡す。
extends SceneTree

const AudioScript := preload("res://scripts/audio/audio.gd")


class AudioFixture extends AudioScript:
	func _load(path: String) -> String:
		return path

	func _bus(_name: String, _parent := "") -> int:
		return 0


class NativeRecorder extends RefCounted:
	var starts: Array[Dictionary] = []
	var ranges: Array[Array] = []
	var fades := 0

	func play(_key: String, _bus: int, options: Dictionary) -> int:
		starts.append(options)
		return starts.size()

	func time() -> int:
		return 0

	func sample_rate() -> int:
		return 48000

	func voice_length(_id: int) -> float:
		return 30.0

	func voice_fade(_id: int, _to: float, _seconds: float, _curve: int, _at: int, _stop: bool) -> void:
		fades += 1

	func voice_loop(id: int, loop: bool, begin: float, end: float) -> void:
		ranges.append([id, loop, begin, end])


var _failed := 0
var _passed := 0


func _initialize() -> void:
	var audio := AudioFixture.new()
	var native := NativeRecorder.new()
	audio.native = native
	audio.tracks = {"normal": {"file": "probe", "bpm": 120, "sections": {"chorus": [1, 4]}},
		"fixed": {"file": "probe", "bpm": 120, "loop_bars": [2, 6], "loop_crossfade": 0.025},
		"hard": {"file": "probe", "bpm": 120, "sections": {"chorus": [1, 4]}, "loop_crossfade": 0.0}}
	audio.cues = {"battle": "normal"}

	audio.cue("battle", {"sync": "now"})
	var start: Dictionary = native.starts[0]
	_check(start.get("loop_crossfade", 0.0) == 0.015 and start.loop_begin == -1.0 and start.loop_end == -1.0,
		"既存の曲を全曲ループで開始し、後から区間を切り替えられる")
	_check(audio.loop_section("chorus", {"mode": "wait"}) and native.ranges.back() == [1, true, 2.0, 8.0],
		"待つときは同じ声にA/B点を設定する")
	audio.release_loop()
	_check(native.ranges.back() == [1, true, -1.0, -1.0], "解除時に元の全曲ループへ戻す")
	_check(audio.loop_section("chorus", {"sync": "now"}), "指定区間へ移動できる")
	var jumped: Dictionary = native.starts.back()
	_check(jumped.get("loop_crossfade", 0.0) > 0.0 and jumped.start_pos == 2.0 and jumped.loop_end == 8.0
		and jumped.fade_in > 0.0 and native.fades == 1, "飛び込みのフェードと周回の設定を両方渡す")

	audio.play_music("fixed", {"sync": "now"})
	var fixed: Dictionary = native.starts.back()
	_check(fixed.get("loop_crossfade", 0.0) == 0.025 and fixed.loop_begin == 4.0 and fixed.loop_end == 12.0,
		"曲に最初から設定されたA/B点にも周回処理を指定する")
	audio.play_music("hard", {"sync": "now"})
	_check(native.starts.back().get("loop_crossfade", -1.0) == 0.0, "曲ごとに旧来の周回を選べる")
	_check(audio.loop_section("chorus", {"sync": "now"}) and native.starts.back().get("loop_crossfade", -1.0) == 0.0,
		"名前付き区間を選んでも明示した無効設定を保つ")

	audio.free()
	_check_native_pcm()
	print("BGMのA/B周回設定　成功 %d、失敗 %d" % [_passed, _failed])
	quit(int(_failed > 0))


# 同じ音源を AudioNative 経由で強い段差のあるループと滑らかなループに流す。
func _check_native_pcm() -> void:
	var engine: Object = ClassDB.instantiate("AudioNative")
	if engine == null or not engine.init(true, 48000):
		_check(false, "音声機器を使わずにC++の音を試す")
		return
	var stream := AudioStreamWAV.new()
	stream.mix_rate = 48000
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	var pcm := PackedByteArray()
	pcm.resize(4800 * 2)
	for frame in 4800:
		pcm.encode_s16(frame * 2, 12000 if frame < 2400 else -12000)
	stream.data = pcm
	var path := "user://loop_crossfade_fixture.wav"
	if _check(stream.save_to_wav(path) == OK and engine.load_bytes(path, FileAccess.get_file_as_bytes(path)),
			"不連続な継ぎ目を持つ合成音源を登録する"):
		var bus: int = engine.bus("loop_fixture", "master")
		var options := {"loop": true, "loop_begin": 0.02, "loop_end": 0.07}
		var hard: int = engine.play(path, bus, options)
		var old: PackedFloat32Array = engine.render(6000)
		engine.voice_stop(hard, 0, 0.0)
		engine.render(512)
		options.loop_crossfade = 0.015
		var smooth: int = engine.play(path, bus, options)
		var mixed: PackedFloat32Array = engine.render(6000)
		if _check(hard > 0 and smooth > 0 and old.size() == 12000 and mixed.size() == 12000,
				"従来とクロスフェードで同じフレーム数を受け取る"):
			var hard_jump := _peak_step(old, 3360)
			var first_jump := _peak_step(mixed, 3360)
			var second_jump := _peak_step(mixed, 5760)
			_check(hard_jump > 0.2, "無加工の継ぎ目には対照となる段差がある")
			_check(first_jump < 0.05 and second_jump < 0.05,
				"B→Aの1周目と2周目がともに滑らか")
			_check(mixed[3400 * 2] > 0.1 and mixed[5800 * 2] > 0.1,
				"両周ともB−Aの周期でサビの頭へ戻る")
		engine.voice_stop(smooth, 0, 0.0)
		engine.render(512)
		options.loop_crossfade = true
		var invalid: int = engine.play(path, bus, options)
		var unchanged: PackedFloat32Array = engine.render(4000)
		_check(invalid > 0 and unchanged.size() == 8000 and _peak_step(unchanged, 3360) > 0.2,
			"数値以外の指定は元のループを使う")
	engine.shutdown()


# ミキサーの数フレームの遅れを含め、境界付近の隣接サンプルの最大差を測る。
func _peak_step(pcm: PackedFloat32Array, boundary: int) -> float:
	var peak := 0.0
	for frame in range(boundary - 4, boundary + 9):
		peak = maxf(peak, absf(pcm[frame * 2] - pcm[(frame - 1) * 2]))
	return peak


func _check(condition: bool, label: String) -> bool:
	if condition:
		_passed += 1
	else:
		_failed += 1
		print("NG: " + label)
	return condition
