extends "res://tests/editor_issue_1426_battle_cutscene_audio_repair.gd"

var tap := AudioEffectCapture.new()
var tones := [190.0, 330.0, 460.0, 640.0]
var keys := ["bgm_volume", "se_volume", "voice_volume"]

func _audio_track(id: String, path: String) -> Dictionary:
	var item := super._audio_track(id, path)
	item.audio_group = "sfx" if id == "alarm" else "music"
	return item


func _play_battle_audio(data: Dictionary, package: String, replacement: String, good_sha: String) -> void:
	await super._play_battle_audio(data, package, replacement, good_sha)
	var battle: Node = current_scene
	var canvas: Control = battle.gimmick_view._cutscene
	_check(canvas != null and canvas._playing.size() == 2, "battle: live embedded audio tracks")
	if canvas == null or canvas._playing.size() != 2:
		return
	AudioServer.add_bus_effect(0, tap)
	await _sweep(canvas, [16000.0 / 12.0, 330.0], ["se_volume", "bgm_volume"], ["alarm", "other_audio"], battle._process.bind(0.0))
	await _strategy_and_author()


func _strategy_and_author() -> void:
	var bridge := root.get_node("Bridge")
	bridge.battle_request.clear()
	bridge.battle_result.clear()
	bridge.core = null
	if not _check(change_scene_to_file(STRATEGY_SCENE) == OK, "strategy scene opens"):
		return
	var game := await _wait_scene(STRATEGY_SCENE)
	if not _check(game != null, "strategy scene ready"):
		return
	var doc: Dictionary = Loader.load_json("res://data/strategy/city_workshop.json")
	var bands: Array[Dictionary] = []
	for i: int in range(4):
		var path := _folder.path_join("setting-%d.wav" % i)
		var wave := AudioStreamWAV.new()
		wave.mix_rate = 8000
		wave.format = AudioStreamWAV.FORMAT_16_BITS
		var samples := PackedByteArray()
		samples.resize(2 * 8000 * 4)
		for j: int in range(8000 * 4):
			samples.encode_s16(j * 2, roundi(2000 * sin(TAU * float(j) * tones[i] / 8000.0)))
		wave.data = samples
		_check(wave.save_to_wav(path) == OK, "generated tone")
		var band := {"id":"sound_%d" % i, "kind":"audio", "source":path, "start":0.0, "end":3.0}
		if i < 3:
			band.audio_group = ["music", "sfx", "voice"][i]
		if i == 1:
			band.properties = {"pan":35}
		bands.append(band)
	var shot := {"duration":3.0, "tracks":bands, "audio_mix":{"music":80,"voice":80,"duck_music":50}}
	var event := {"id":"volume_exercise", "start":"opening", "nodes":[
		{"id":"opening","kind":"shot","next":"done","shot":shot}, {"id":"done","kind":"end"}]}
	doc.events.append(event)
	game._workshop_scenario = doc
	game._start_new("blue")
	_press_visible(game._story_view, "戦略地図へ")
	game._open_story(event.id)
	var view: Control = game._story_view
	_check(view != null and view._canvas != null, "normal strategy starts real event")
	if view == null or view._canvas == null:
		return
	view.set_process(false)
	view._process(.2)
	# Explicit voice now works even when no Godot VOICE bus exists.
	_check(AudioServer.get_bus_index("VOICE") < 0, "no extra VOICE bus")
	await _sweep(view._canvas, tones, keys, ["sound_0","sound_1","sound_2","sound_3"], view._process.bind(0.0))
	for key: String in keys:
		bridge.set_setting(key, 0)
	view.queue_free()
	await process_frame
	var author := Editor.new()
	author.initial_data = doc
	root.add_child(author)
	await process_frame
	var event_editor: Control = author._open_events(event.id, "opening")
	var board: Control = event_editor._shot
	board.seek(.2)
	board._play.pressed.emit()
	board.set_process(false)
	var author_pcm := await _levels(tones)
	_check(author_pcm[0] > .004 and author_pcm[1] > .01 and author_pcm[2] > .01 and author_pcm[3] > .01,
		"author preview ignores global mutes, retaining its own gain / duck / pan")
	author.queue_free()
	await process_frame


func _sweep(canvas: Control, freqs: Array, setting_keys: Array, ids: Array, refresh: Callable) -> void:
	var bridge := root.get_node("Bridge")
	for key: String in keys:
		bridge.set_setting(key,100)
	refresh.call()
	var full := await _levels(freqs)
	_check(full.all(func(a:float)->bool: return a > .004), "full PCM all tracks %s" % [full])
	var players: Array = ids.map(func(id:String)->Variant: return canvas._playing.get(id))
	var original_gain: Array = players.map(func(p:AudioStreamPlayer)->float: return p.volume_linear)
	for i: int in setting_keys.size():
		for slider: int in [50,0,100]:
			bridge.set_setting(setting_keys[i], slider)
			refresh.call()
			var got := await _levels(freqs)
			for j: int in ids.size():
				var expected_gain:float = original_gain[j] * (slider / 100.0 if i == j else 1.0)
				_check(is_equal_approx(float(players[j].volume_linear), expected_gain), "no duplicate gain or unintended adjustment")
			print("SETTINGS_PCM ",setting_keys[i]," ",slider," ",got," full ",full)
			_check(absf(got[i] - full[i] * slider / 100.0) < .004, "target changes once with slider")
			for j: int in freqs.size():
				if j != i:
					_check(absf(got[j] - full[j]) < .004, "other tracks preserve PCM")
			_check(ids.map(func(id:String)->Variant: return canvas._playing.get(id)) == players, "players and panned routing not recreated")
	if ids.has("sound_1"):
		_check(String(canvas._playing.sound_1.bus).begins_with("CutscenePan_"), "panned stream remains on its private bus")
		_check(full[0]<full[3]*.6, "authored music duck remains independently active")


func _levels(freqs: Array) -> Array[float]:
	# Discard prior mixer blocks and blend at the instant of the slider change.
	var settle := Time.get_ticks_msec() + 65
	while Time.get_ticks_msec() < settle:
		await process_frame
	tap.clear_buffer()
	var deadline := Time.get_ticks_msec() + 1600
	while tap.get_frames_available() < 4096 and Time.get_ticks_msec() < deadline:
		await process_frame
	var pcm := tap.get_buffer(4096)
	var levels: Array[float] = []
	for hz: float in freqs:
		var re := 0.0
		var im := 0.0
		for i: int in pcm.size():
			var a := TAU * hz * i / AudioServer.get_mix_rate()
			var window := 1.0 - cos(TAU * i / maxi(1, pcm.size()))
			re += window * pcm[i].x * cos(a)
			im += window * pcm[i].x * sin(a)
		levels.append(Vector2(re,im).length() / maxi(1,pcm.size()))
	return levels

func _save_audio(path: String, rate: int, sample := 0) -> Error:
	if rate != 8000 or sample != 0:
		return super._save_audio(path, rate, sample)
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = rate
	var data := PackedByteArray()
	data.resize(rate * 2)
	for frame: int in rate:
		data.encode_s16(frame * 2, roundi(1800.0 * sin(TAU * 330.0 * frame / rate)))
	wav.data = data
	return wav.save_to_wav(path)
