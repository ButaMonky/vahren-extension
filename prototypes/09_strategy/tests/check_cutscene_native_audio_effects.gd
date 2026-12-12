# 下見と本番が共有する演出キャンバスから、音声帯のC++エフェクトを実PCMで確認する。
# GodotのDummyドライバーで合成WAVを流し、通常の音声機器や画面は使用しない。
extends SceneTree

const Canvas := preload("res://scripts/strategy/cutscene_canvas.gd")
const Cuts := preload("res://scripts/strategy/cutscene_sample.gd")
const Document := preload("res://scripts/strategy/scenario_authoring.gd")
const Assets := preload("res://scripts/strategy/scenario_assets.gd")
const Loader := preload("res://scripts/data_loader.gd")
const NATIVE_CLASS := "CutsceneAudioEffectNative"
const REQUIRE_NATIVE := "VAHREN_REQUIRE_CUTSCENE_AUDIO_NATIVE"
const ECHO := {"type": "echo", "delay": 0.25, "feedback": 0.6, "wet": 0.8, "dry": 1.0}
const REVERB := {"type": "reverb", "room": 0.9, "damping": 0.1, "wet": 1.0, "dry": 0.0}
const PITCH := {"type": "pitch", "semitones": 12.0}
const BURST_HZ := 200.0
const TONE_HZ := 300.0
const OTHER_HZ := 950.0
const BUS_MASTER := 0

var _passed := 0
var _failed := 0
var _folder: String
var _burst: String
var _tone: String
var _other: String
var _silence: String
var _canvas: DecoderOrderProbe
var _capture := AudioEffectCapture.new()


class DecoderOrderProbe extends Canvas:
	var observe_load_order := false
	var observed_second_source := false
	var first_started_early := false

	func _audio_frame_stream(frame: Dictionary) -> AudioStream:
		if observe_load_order and frame.id == "other":
			observed_second_source = true
			var first: AudioStreamPlayer = _playing.get("fx")
			first_started_early = first != null and first.playing
		return super._audio_frame_stream(frame)


# オートロードの準備が終わってから試験を始める。
func _initialize() -> void:
	_run.call_deferred()


# 閉じた試験環境を用意し、各音の確認後に一時素材を消す。
func _run() -> void:
	if not _check(DisplayServer.get_name() == "headless" and AudioServer.get_driver_name() == "Dummy",
			"--headless --audio-driver Dummy で試験を実行する"):
		_finish()
		return
	var native := ClassDB.class_exists(NATIVE_CLASS)
	if OS.get_environment(REQUIRE_NATIVE) == "1" and not _check(native,
			"音声帯エフェクトを登録したGDExtensionを読み込む"):
		_finish()
		return
	_folder = OS.get_temp_dir().path_join("cutscene-fx-%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()]).simplify_path()
	_burst = _folder.path_join("burst.wav")
	_tone = _folder.path_join("tone.wav")
	_other = _folder.path_join("other.wav")
	_silence = _folder.path_join("silence.wav")
	if _check(DirAccess.make_dir_absolute(_folder) == OK and _wave(_burst, BURST_HZ, 0.11)
			and _wave(_tone, TONE_HZ, 2.0) and _wave(_other, OTHER_HZ, 2.0)
			and _wave(_silence, 0.0, 0.0), "試験用の合成音を用意する"):
		_capture.buffer_length = 1.0
		var capture_index := AudioServer.get_bus_effect_count(BUS_MASTER)
		var buses := AudioServer.bus_count
		AudioServer.add_bus_effect(BUS_MASTER, _capture)
		_canvas = DecoderOrderProbe.new()
		root.add_child(_canvas)
		_check_validation()
		if native:
			await _check_echo()
			await _check_seek_and_stop()
			await _check_stop_output()
			await _check_source_change()
			await _check_reverb()
			await _check_pitch()
			await _check_portable()
		else:
			print("音声帯エフェクト未登録のGDExtensionで原音と定位を確認する")
			await _check_dry_fallback()
		await _close_canvas(buses)
		AudioServer.remove_bus_effect(BUS_MASTER, capture_index)
	_remove(_folder)
	_finish()


# 任意の項目を省略した既存文書と、型・範囲が不正な文書を調べる。
func _check_validation() -> void:
	var track := _track("fx", _burst)
	var shot := _shot([track])
	_check(Cuts.validate(shot).is_empty(), "エフェクトを省略した旧文書を読み込む")
	track.audio_effects = [PITCH, ECHO, REVERB]
	_check(Cuts.validate(shot).is_empty(), "順序付きの三種類の効果を持つ文書を読み込む")
	for invalid: Variant in [{}, [1], [{"type": "gain"}], [{"type": "echo", "delay": 0.0}],
			[{"type": "echo", "feedback": 1.0}], [{"type": "reverb", "wet": INF}],
			[{"type": "pitch", "semitones": "12"}], [{"type": "pitch", "semitones": 24.5}]]:
		track.audio_effects = invalid
		_check(not Cuts.validate(shot).is_empty(), "不正な音声エフェクトを拒む %s" % [invalid])


# 以前のDLL／SOで作品を開いても、効果の指定を保ったまま原音と定位を再生する。
func _check_dry_fallback() -> void:
	var track := _track("fx", _burst)
	track.audio_effects = [PITCH]
	track.properties.pan = -100.0
	await _prepare(_shot([track, _track("other", _other)]))
	_canvas.seek(0.0, true)
	var pcm: PackedVector2Array = await _take_pcm(0.26)
	var direct := _level(pcm, BURST_HZ, 0.04, 0.09)
	var other := _level(pcm, OTHER_HZ, 0.14, 0.24)
	_check(direct.x > 0.05 and direct.y < direct.x * 0.12 and other.x > 0.05 and other.y > 0.05,
			"GDExtensionが効果に未対応でも原音の左定位と別の帯を保つ (原音 %s / 別の帯 %s)" % [direct, other])


# 断続する音にエコーを加え、連続する分割と右定位を通って届く音を測る。
func _check_echo() -> void:
	var plain := _track("fx", _burst)
	var other := _track("other", _other)
	var buses := AudioServer.bus_count
	await _prepare(_shot([plain, other]))
	_canvas.observe_load_order = true
	_canvas.seek(0.0, true)
	# 素材を初めて読み込む間の無音が、短い原音の採取区間に入らないようにする。
	_capture.clear_buffer()
	_canvas.observe_load_order = false
	_check(_canvas.observed_second_source and not _canvas.first_started_early,
		"同じ時刻の別音源を読む間、先の帯を再生しない")
	var dry: PackedVector2Array = await _take_pcm(0.43)

	var affected := plain.duplicate(true)
	affected.audio_effects = [ECHO]
	var divided := Cuts.split_track(_shot([affected, other]), 0, 0.15, "fx_right")
	if not _check(divided.problem.is_empty(), "同じ音と効果を持つ帯を分割する"):
		return
	divided.shot.tracks[1].properties.pan = 100.0
	await _prepare(divided.shot)
	_canvas.seek(0.0, true)
	_capture.clear_buffer()
	var player: AudioStreamPlayer = _canvas._playing.get("fx")
	var unaffected: AudioStreamPlayer = _canvas._playing.get("other")
	var effect := _effect(player)
	_check(effect != null and effect.is_class(NATIVE_CLASS) and unaffected != null
			and unaffected.bus == "Master" and AudioServer.bus_count == buses + 1,
			"指定した帯をC++の効果に送り、もう一つの帯をそのまま再生する")
	var at: float = await _wait_position(player, 0.15)
	if at >= 0.15:
		_canvas.seek(at, true)
	_check(at >= 0.15 and _canvas._playing.get("fx") == player and _effect(player) == effect
			and _canvas._playing.get("other") == unaffected and AudioServer.bus_count == buses + 1,
			"分割点を連続再生しても音声とエコーの履歴を保つ")
	var wet: PackedVector2Array = await _take_pcm(0.43)
	var direct := _level(dry, BURST_HZ, 0.04, 0.09)
	var dry_late := _level(dry, BURST_HZ, 0.30, 0.34)
	var echo := _level(wet, BURST_HZ, 0.30, 0.34)
	_check(direct.x > 0.05 and dry_late.length() < 0.004 and echo.y > 0.02 and echo.x < echo.y * 0.12,
			"原音と同じ周波数が250ms遅れて右から鳴る (原音 %s / エコー %s)" % [direct, echo])
	var dry_other := _level(dry, OTHER_HZ, 0.30, 0.34)
	var wet_other := _level(wet, OTHER_HZ, 0.30, 0.34)
	_check(dry_other.x > 0.05 and dry_other.y > 0.05 and wet_other.distance_to(dry_other) < 0.008,
			"別の帯はエコーや右定位の影響を受けず、同じ音量で鳴る")


# エコーの入力だけを流した後、明示シークと停止で残響を消せるか調べる。
func _check_seek_and_stop() -> void:
	var track := _track("fx", _burst)
	track.audio_effects = [ECHO]
	await _prepare(_shot([track]))
	var buses := AudioServer.bus_count
	_canvas.seek(0.0, true)
	var player: AudioStreamPlayer = _canvas._playing.get("fx")
	var at: float = await _wait_position(player, 0.06)
	_capture.clear_buffer()
	_canvas.seek(0.17, true, {}, true)
	player = _canvas._playing.get("fx")
	_check(at >= 0.06 and at < 0.11 and _effect(player) != null,
			"音が鳴っている途中で無音区間に時刻を指定して移動する")
	var after_seek: PackedVector2Array = await _take_pcm(0.35)
	# 切り替え直後のフェードとは区別し、エコーが戻る時間帯だけを測る。
	var seek_tail := _peak(after_seek, 0.19, 0.35)
	_check(seek_tail < 0.002, "短い明示シークの後に移動前のエコーが出ない (振幅 %.5f)" % seek_tail)

	_canvas.seek(0.0, true, {}, true)
	at = await _wait_position(player, 0.13)
	_canvas.seek(0.0, false)
	var released := await _wait_buses(buses)
	_check(at >= 0.13 and released, "再生停止でエフェクトの一時バスを解放する")
	_capture.clear_buffer()
	_canvas.seek(0.17, true)
	var after_stop: PackedVector2Array = await _take_pcm(0.32)
	_check(_peak(after_stop) < 0.002, "停止後に無音区間から再開しても以前のエコーが出ない")


# 鳴っている途中で停止しても、残るフェードが効果を通らずに出力されないことを調べる。
func _check_stop_output() -> void:
	var track := _track("fx", _burst)
	var mute := ECHO.duplicate()
	mute.wet = 0.0
	track.audio_effects = [mute]
	await _prepare(_shot([track]))
	var buses := AudioServer.bus_count
	_canvas.seek(0.0, true)
	var player: AudioStreamPlayer = _canvas._playing.get("fx")
	var at := await _wait_position(player, 0.06)
	var routed := _effect(player) != null
	_capture.clear_buffer()
	_canvas.seek(0.0, false)
	var released := await _wait_buses(buses)
	var pcm: PackedVector2Array = await _take_pcm(0.18)
	var stop_peak := _peak(pcm)
	_check(routed and at >= 0.06 and at < 0.11 and released and stop_peak < 0.002,
			"処理中の音を止めてもフェードの原音を出さず、一時バスを解放する (振幅 %.5f)" % stop_peak)


# 同じ実行IDの分割帯で素材を交換し、前の素材のエコーを引き継がないか調べる。
func _check_source_change() -> void:
	var track := _track("fx", _burst)
	track.audio_effects = [ECHO]
	var divided := Cuts.split_track(_shot([track]), 0, 0.15, "new_source")
	if not _check(divided.problem.is_empty(), "素材を差し替える分割帯を作る"):
		return
	divided.shot.tracks[1].source = _silence
	await _prepare(divided.shot)
	_canvas.seek(0.0, true)
	var player: AudioStreamPlayer = _canvas._playing.get("fx")
	var at := await _wait_position(player, 0.15)
	_capture.clear_buffer()
	_canvas.seek(at, true)
	var after := _effect(_canvas._playing.get("fx"))
	var pcm: PackedVector2Array = await _take_pcm(0.32)
	_check(at >= 0.15 and after != null and _peak(pcm) < 0.002,
			"分割帯で別の素材に替わると以前のエコーを破棄する")


# 持続する原音がない時間帯で、リバーブだけの信号を確かめる。
func _check_reverb() -> void:
	var track := _track("fx", _burst)
	track.audio_effects = [REVERB]
	await _prepare(_shot([track]))
	_canvas.seek(0.0, true)
	var pcm: PackedVector2Array = await _take_pcm(0.42)
	var tail := _peak(pcm, 0.16, 0.27)
	_check(tail > 0.002, "リバーブが元の音の後ろに残響を作る (振幅 %.5f)" % tail)


# 一オクターブの音程変更を、入力の音高とミックスに残る別の音と比較する。
func _check_pitch() -> void:
	var track := _track("fx", _tone)
	track.audio_effects = [PITCH]
	await _prepare(_shot([track, _track("other", _other)]))
	_canvas.seek(0.0, true)
	var pcm: PackedVector2Array = await _take_pcm(0.65)
	var shifted := _level(pcm, TONE_HZ * 2.0, 0.38, 0.58)
	var original := _level(pcm, TONE_HZ, 0.38, 0.58)
	var separate := _level(pcm, OTHER_HZ, 0.38, 0.58)
	_check(shifted.x > 0.03 and shifted.y > 0.03 and original.length() < shifted.length() * 0.15,
			"指定した帯の300Hzが600Hzに変わる (原音 %s / 変更後 %s)" % [original, shifted])
	_check(separate.x > 0.05 and separate.y > 0.05, "音程変更中も別の帯の950Hzを保つ")


# 通常の保存・配布・移設を通り、移設先から順序付きの効果を鳴らす。
func _check_portable() -> void:
	var track := _track("fx", _tone)
	var chain := [PITCH, ECHO, REVERB]
	track.audio_effects = chain
	var doc := Document.new()
	doc.data = Loader.load_json("res://data/strategy/city_workshop.json")
	doc.data.events = [{"id": "fx", "name": "音の試験", "start": "shot", "nodes": [
		{"id": "shot", "kind": "shot", "title": "音の試験", "next": "done", "shot": _shot([track])},
		{"id": "done", "kind": "end"}]}]
	doc.data.intro_events = {"blue": "fx"}
	var saved := _folder.path_join("saved.json")
	if not _check(doc.save(saved) == OK, "通常保存に音声エフェクトを書き込む " + doc.problem):
		return
	var loaded := Document.new()
	if not _check(loaded.open(saved) == OK, "保存した制作作品を開き直す " + loaded.problem):
		return
	var first: Dictionary = loaded.data.events[0].nodes[0].shot.tracks[0]
	_check(first.get("audio_effects") == chain, "制作作品から音声エフェクトの順序と設定値を読み戻す")
	var sent := _folder.path_join("sent")
	var moved := _folder.path_join("received")
	_canvas.seek(0.0, false)
	if not _check(loaded.export_portable(sent) == OK and DirAccess.rename_absolute(sent, moved) == OK
			and DirAccess.rename_absolute(_tone, _tone + ".away") == OK,
			"元の音を退避し、素材同梱の作品を別の場所へ移す " + loaded.problem):
		return
	var received := Document.new()
	if not _check(received.open(moved.path_join(Assets.FILE_NAME)) == OK,
			"移設した同梱作品を厳格に開き直す " + received.problem):
		return
	var shot: Dictionary = received.data.events[0].nodes[0].shot
	var restored: Dictionary = shot.tracks[0]
	_check(restored.get("audio_effects") == chain and String(restored.source).begins_with(moved.path_join("assets") + "/"),
			"移設先の素材と効果の順序・設定を保つ")
	await _prepare(shot)
	_canvas.seek(0.0, true)
	var pcm: PackedVector2Array = await _take_pcm(0.75)
	var shifted := _level(pcm, TONE_HZ * 2.0, 0.53, 0.73)
	var original := _level(pcm, TONE_HZ, 0.53, 0.73)
	_check(shifted.length() > 0.012 and original.length() < shifted.length() * 0.3,
			"移設先の同梱音声から指定した効果が鳴る (原音 %s / 変更後 %s)" % [original, shifted])


# 前の音の処理を止めてからPCMの測定位置をそろえる。
func _prepare(shot: Dictionary) -> void:
	_canvas.seek(0.0, false)
	_canvas.present(shot)
	await create_timer(0.07).timeout
	_capture.clear_buffer()


# 演出を閉じた後、再生部品と一時バスがミキサーから解放されるまで待つ。
func _close_canvas(buses: int) -> void:
	var playback_ids: Array[int] = []
	for player: AudioStreamPlayer in _canvas._playing.values():
		if player.has_stream_playback():
			playback_ids.append(player.get_stream_playback().get_instance_id())
	_canvas.queue_free()
	await process_frame
	var deadline := Time.get_ticks_msec() + 1500
	while (playback_ids.any(is_instance_id_valid) or AudioServer.bus_count > buses) and Time.get_ticks_msec() < deadline:
		await process_frame
	_check(not playback_ids.any(is_instance_id_valid) and AudioServer.bus_count == buses,
			"演出を閉じると音声の再生部品と一時バスを解放する (バス %d → %d)" % [buses, AudioServer.bus_count])


# 一時バスで最初に音を処理する効果を返す。
func _effect(player: AudioStreamPlayer) -> AudioEffect:
	if not is_instance_valid(player):
		return null
	var index := AudioServer.get_bus_index(player.bus)
	if index < 1 or AudioServer.get_bus_effect_count(index) == 0:
		return null
	return AudioServer.get_bus_effect(index, 0)


# ミキサーの再生位置が分割点またはシークの直前に届くまで待つ。
func _wait_position(player: AudioStreamPlayer, target: float) -> float:
	if player == null:
		return -1.0
	var deadline := Time.get_ticks_msec() + 2000
	while player.get_playback_position() < target and Time.get_ticks_msec() < deadline:
		await process_frame
	return player.get_playback_position()


# 停止後にミキサーが使い終えたバスを回収するまで待つ。
func _wait_buses(count: int) -> bool:
	var deadline := Time.get_ticks_msec() + 1500
	while AudioServer.bus_count > count and Time.get_ticks_msec() < deadline:
		await process_frame
	return AudioServer.bus_count == count


# Dummy出力の先頭を指定の長さだけ取得し、無音の測定もハングせず終える。
func _take_pcm(seconds: float) -> PackedVector2Array:
	var count := roundi(AudioServer.get_mix_rate() * seconds)
	var deadline := Time.get_ticks_msec() + 2500
	while _capture.get_frames_available() < count and Time.get_ticks_msec() < deadline:
		await process_frame
	if not _check(_capture.get_frames_available() >= count, "実際のミックスからPCMを取得する"):
		return PackedVector2Array()
	return _capture.get_buffer(count)


# 左右別々に指定周波数の振幅を求め、同時に鳴る帯の音を区別する。
func _level(pcm: PackedVector2Array, frequency: float, start: float, end: float) -> Vector2:
	var sample_rate := AudioServer.get_mix_rate()
	var first := mini(roundi(start * sample_rate), pcm.size())
	var last := mini(roundi(end * sample_rate), pcm.size())
	if last <= first:
		return Vector2.ZERO
	var real := Vector2.ZERO
	var imaginary := Vector2.ZERO
	var angle := TAU * frequency / sample_rate
	for i: int in range(first, last):
		real += pcm[i] * cos(angle * i)
		imaginary += pcm[i] * sin(angle * i)
	return Vector2(Vector2(real.x, imaginary.x).length(), Vector2(real.y, imaginary.y).length()) * (2.0 / (last - first))


# 周波数を限定せず、指定区間に現れる残響の振幅を測る。
func _peak(pcm: PackedVector2Array, start := 0.0, end := 1.0) -> float:
	var sample_rate := AudioServer.get_mix_rate()
	var peak := 0.0
	for i: int in range(roundi(start * sample_rate), mini(roundi(end * sample_rate), pcm.size())):
		peak = maxf(peak, maxf(absf(pcm[i].x), absf(pcm[i].y)))
	return peak


# 同じ長さの素材を作り、最後まで鳴る音と短く途切れる音を用意する。
func _wave(path: String, hz: float, sounding: float) -> bool:
	var wav := AudioStreamWAV.new()
	wav.mix_rate = 16000
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	var count := 2 * wav.mix_rate
	var bytes := PackedByteArray()
	bytes.resize(count * 2)
	bytes.fill(0)
	for i: int in roundi(sounding * wav.mix_rate):
		bytes.encode_s16(i * 2, roundi(sin(TAU * i * hz / wav.mix_rate) * 5500.0))
	wav.data = bytes
	return wav.save_to_wav(path) == OK


# 一時素材から通常の音声帯を作る。
func _track(id: String, path: String) -> Dictionary:
	return {"id": id, "kind": "audio", "start": 0.0, "end": 2.0, "source": path, "properties": {"volume": 1.0}}


# 音の確認に必要な帯だけを持つ短い演出。
func _shot(tracks: Array) -> Dictionary:
	return {"duration": 2.0, "tracks": tracks}


# 試験が生成したフォルダーだけを消す。
func _remove(path: String) -> void:
	for folder: String in DirAccess.get_directories_at(path):
		_remove(path.path_join(folder))
	for file: String in DirAccess.get_files_at(path):
		DirAccess.remove_absolute(path.path_join(file))
	DirAccess.remove_absolute(path)


# 判定を記録し、個々の失敗箇所を表示する。
func _check(ok: bool, label: String) -> bool:
	if ok:
		_passed += 1
	else:
		_failed += 1
		printerr("NG ", label)
	return ok


# 試験集計と終了コードを返す。
func _finish() -> void:
	print("check_cutscene_native_audio_effects: 成功 %d、失敗 %d" % [_passed, _failed])
	quit(int(_failed > 0))
