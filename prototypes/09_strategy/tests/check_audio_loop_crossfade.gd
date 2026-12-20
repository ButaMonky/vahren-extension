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
	var now := 0

	func play(_key: String, _bus: int, options: Dictionary) -> int:
		starts.append(options)
		return starts.size()

	func time() -> int:
		return now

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
	_check_second_settings()
	_check_native_pcm()
	_check_second_pcm()
	_check_song_resume_speed()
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


func _check_second_settings() -> void:
	var audio := AudioFixture.new()
	var native := NativeRecorder.new()
	audio.native = native
	audio.tracks = {
		"seconds": {"file": "probe", "bpm": 120, "offset": 0.5, "loop_bars": [1, 4],
			"loop_seconds": [1.125, 3.875], "sections": {"chorus": [2, 4]}},
		"fallback": {"file": "probe", "bpm": 120, "loop_bars": [1, 4], "loop_seconds": [true, 3.0]},
		"reversed": {"file": "probe", "loop_seconds": [3.0, 1.0]},
		"tiny": {"file": "probe", "loop_seconds": [0.0, 0.00001]},
		"one_shot": {"file": "probe", "loop": false, "loop_seconds": [1.125, 3.875]},
		"limited": {"file": "probe", "loop_seconds": [1.25, 40.0]},
		"outside": {"file": "probe", "loop_seconds": [29.9999, 40.0]},
	}
	audio.cues = {"strategy": "seconds"}
	audio.cue("strategy", {"sync": "now"})
	var intro: Dictionary = native.starts.back()
	_check(intro.start_pos == 0.0 and intro.loop_begin == 1.125 and intro.loop_end == 3.875,
		"共通キューが曲頭から再生し秒単位のA/Bを小節指定より先に使う")
	_check(audio.loop_section("chorus", {"mode": "wait"}) and native.ranges.back().slice(1) == [true, 4.5, 8.5],
		"秒単位で既定区間を指定しても、名前付きの小節区間を使用できる")
	native.now = 5 * 48000
	audio.release_loop()
	_check(native.ranges.back().slice(1) == [true, 1.125, 3.875] and audio.music_position().loop == [1.125, 3.875],
		"名前付き区間を解除すると秒単位の既定値に戻る")
	_check(audio.next_sync("loop_end") == 30 * 48000 and is_equal_approx(audio.music_position().sec, 5.0),
		"設定されたBより後ろで解除すると、最初の同期先は曲末になる")
	native.now = 31 * 48000
	_check(is_equal_approx(audio.music_position().sec, 2.125), "曲末を越えた位置表示がAからの周回に戻る")
	audio.play_music("fallback", {"sync": "now"})
	_check(native.starts.back().loop_begin == 2.0 and native.starts.back().loop_end == 8.0,
		"数値ではない秒指定は既存の小節指定へ戻る")
	audio.play_music("reversed", {"sync": "now"})
	_check(native.starts.back().loop_begin == -1.0 and native.starts.back().loop_end == -1.0,
		"前後が逆の区間は全曲ループを使う")
	audio.play_music("tiny", {"sync": "now"})
	_check(native.starts.back().loop_begin == -1.0 and native.starts.back().loop_end == -1.0,
		"実際のフレームで空になる短すぎる秒区間は全曲ループへ戻る")
	audio.play_music("one_shot", {"sync": "now"})
	_check(not native.starts.back().loop and audio.music_position().loop.is_empty(),
		"秒指定があってもループ無効を維持する")
	audio.play_music("limited", {"sync": "now"})
	_check(audio.music_position().loop == [1.25, 30.0],
		"曲末を越える秒指定では位置表示を実際の曲末に合わせる")
	audio.release_loop()
	_check(native.ranges.back().slice(1) == [true, 1.25, 30.0],
		"区間を戻すときも曲末を越える範囲を渡さない")
	audio.play_music("outside", {"sync": "now"})
	_check(native.ranges.back().slice(1) == [true, -1.0, -1.0] and audio.music_position().loop == [0.0, 30.0],
		"曲末へ丸めると短すぎる範囲ではネイティブと表示を全曲へ戻す")
	audio.free()


func _check_second_pcm() -> void:
	var engine: Object = ClassDB.instantiate("AudioNative")
	if engine == null or not engine.init(true, 48000):
		_check(false, "秒単位ループを音声機器なしで再生する")
		return
	var wave := AudioStreamWAV.load_from_file("user://loop_crossfade_fixture.wav")
	var data := wave.data
	# 曲頭だけ小さくし、Aから始めた場合と区別する。
	for frame in 600:
		data.encode_s16(frame * 2, 6000)
	wave.data = data
	var source := "user://loop_seconds_fixture.wav"
	if not _check(wave.save_to_wav(source) == OK, "曲頭を区別できる対照音源を作る"):
		engine.shutdown()
		return
	if _check(engine.load_bytes(source, FileAccess.get_file_as_bytes(source)), "秒単位ループの対照音源を登録する"):
		var audio := AudioFixture.new()
		audio.native = engine
		audio.tracks = {"seconds": {"file": source, "loop_seconds": [0.02, 0.07], "loop_crossfade": 0.015}}
		audio.play_music("seconds", {"sync": "now"})
		var samples: PackedFloat32Array = engine.render(6000)
		_check(samples.size() == 12000 and samples[100 * 2] > 0.15 and samples[100 * 2] < 0.22
			and samples[1100 * 2] > 0.3 and samples[2500 * 2] < -0.1
			and samples[3400 * 2] > 0.1 and samples[5800 * 2] > 0.1,
			"共通再生は曲頭から始まり、BからAへ二周する")
		if samples.size() == 12000:
			_check(_peak_step(samples, 3360) < 0.05 and _peak_step(samples, 5760) < 0.05,
				"秒単位の二つの周回境界も滑らかにつながる")
		engine.voice_stop(audio.music.voice, 0, 0.0)
		engine.render(512)
		audio.music.clear()
		audio.play_music("seconds", {"sync": "now", "from": 0.08})
		_check(absi(audio.next_sync("loop_end") - engine.time() - 960) <= 2,
			"実音源でもBより後ろから始めた時の同期先は曲末になる")
		var after_b: PackedFloat32Array = engine.render(1440)
		var shown: float = audio.music_position().sec
		var actual: float = engine.voice_position(audio.music.voice)
		_check(is_equal_approx(shown, 0.03) and absf(actual - shown) < 0.003
			and after_b.size() == 2880 and after_b[480 * 2] < -0.1 and after_b[1160 * 2] > 0.1,
			"曲末からAへ戻った後の表示位置がネイティブの音源位置と一致する")
		audio.free()
	engine.shutdown()


# 歌の直前の速度で、同じ素材位置からBGMを再開する。実機器を開かず C++ の再生位置も読む。
func _check_song_resume_speed() -> void:
	var engine: Object = ClassDB.instantiate("AudioNative")
	if engine == null or not engine.init(true, 48000):
		_check(false, "歌の確認を音声機器なしで開始できる")
		return
	if _check(engine.sample_rate() == 48000 \
			and engine.load_bytes("song_resume_bgm.wav", _song_resume_wav(96000, 12000)) \
			and engine.load_bytes("song_resume_voice.wav", _song_resume_wav(6000, -10000)),
			"48kHzの合成BGMと短い歌を同じオフライン音声に登録する"):
		_song_resume_speed_case(engine, "pause", false, 0.5)
		_song_resume_speed_case(engine, "pause", true, 0.5)
		_song_resume_speed_case(engine, "pause", false, 1.0)
		for mode: String in ["mute", "duck", "none"]:
			_song_resume_speed_case(engine, mode, false, 0.5)
	engine.shutdown()


# 16-bit/48kHz/monoの小さなRIFFを作る。試験のためのファイルは書き出さない。
func _song_resume_wav(frames: int, level: int) -> PackedByteArray:
	var wav := ("RIFF" + "...." + "WAVEfmt " + "...................." + "data" + "....").to_ascii_buffer()
	wav.resize(44 + frames * 2)
	wav.encode_u32(4, 36 + frames * 2)
	wav.encode_u32(16, 16)
	wav.encode_u16(20, 1)
	wav.encode_u16(22, 1)
	wav.encode_u32(24, 48000)
	wav.encode_u32(28, 96000)
	wav.encode_u16(32, 2)
	wav.encode_u16(34, 16)
	wav.encode_u32(40, frames * 2)
	for frame in frames:
		wav.encode_s16(44 + frame * 2, level if frame < 36000 else -level)
	return wav


func _song_resume_speed_case(engine: Object, mode: String, natural: bool, speed: float) -> void:
	var audio := AudioFixture.new()
	audio.native = engine
	audio.tracks = {
		"bgm": {"file": "song_resume_bgm.wav", "loop_seconds": [0.25, 1.0]},
		"song": {"file": "song_resume_voice.wav"},
	}
	var label := mode + (" 自然終了" if natural else " 手動停止") + " %.1f倍：" % speed
	audio.play_music("bgm", {"sync": "now", "from": 0.75})
	if not _check(not audio.music.is_empty(), label + "元のBGMを開始"):
		audio.free()
		return
	if speed != 1.0:
		audio.set_music_speed(speed)
	var old_voice: int = audio.music.voice
	audio.play_song("song", {"music": mode, "fade": 0.0})
	if not _check(audio.is_singing(), label + "歌を開始"):
		audio.stop_music({"fade": 0.0})
		audio.render(0.03125)
		audio.free()
		return
	var song_voice: int = audio._song.voice
	audio.render(0.03125)
	_check(engine.voice_playing(song_voice) and (
		(audio.music.is_empty() and not engine.voice_playing(old_voice)) if mode == "pause" else
		(audio.music.get("voice") == old_voice and engine.voice_playing(old_voice))),
		label + "指定モードの既存再生状態")
	if natural:
		audio.render(0.1875)  # 歌の自然終了を Audio.render() から検出する。
	else:
		audio.stop_song(0.0)
	var resumed := -1
	if _check(not audio.is_singing() and not audio.music.is_empty(), label + "歌が終わりBGMがある"):
		resumed = int(audio.music.voice)
		if mode == "pause":
			_check(resumed != old_voice and is_equal_approx(audio.music_position().sec, 0.75)
				and audio.music_position().loop == [0.25, 1.0], label + "再開位置とA/B範囲は元のまま")
			var edge_delta: int = audio.next_sync("loop_end") - engine.time()
			_check(edge_delta == (24000 if speed == 0.5 else 12000),
				label + "次の周回まで期待するフレーム数")
			audio.render(0.48 if speed == 0.5 else 0.24)
			var before: float = engine.voice_position(resumed)
			audio.render(0.04 if speed == 0.5 else 0.02)
			var after: float = engine.voice_position(resumed)
			_check(engine.voice_playing(resumed) and before > 0.97 and before < 1.0
				and after >= 0.25 and after < 0.29, label + "実NativeはBの直前を経てAから進む")
		else:
			_check(resumed == old_voice and is_equal_approx(float(audio.music.speed), 0.5),
				label + "BGMを作り直さず速度を維持")
	audio.stop_music({"fade": 0.0})
	audio.render(0.03125)
	_check(not engine.voice_playing(old_voice) and not engine.voice_playing(song_voice)
		and (resumed < 0 or not engine.voice_playing(resumed)), label + "歌と所有するBGMを退役")
	audio.free()
