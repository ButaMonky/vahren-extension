extends SceneTree

const STRATEGY := "res://scenes/strategy.tscn"
const Loader := preload("res://scripts/data_loader.gd")
const View := preload("res://scripts/strategy/scenario_event_view.gd")
const VOICE := "voice_volume"
const FREQ := 330.0
var tap := AudioEffectCapture.new()
var passes := 0
var errors := 0

func _initialize() -> void:
	_run.call_deferred()


func _check(condition: bool, title: String) -> void:
	passes += int(condition)
	errors += int(not condition)
	print(("OK " if condition else "NG ") + title)


func _press(node: Node, label: String, partial := false) -> bool:
	if node is Button and node.is_visible_in_tree() and not node.disabled:
		if node.text == label or (partial and String(node.text).begins_with(label)):
			node.pressed.emit()
			return true
	for child: Node in node.get_children():
		if _press(child, label, partial):
			return true
	return false


func _pcm() -> float:
	var settle := Time.get_ticks_msec() + 80
	while Time.get_ticks_msec() < settle:
		await process_frame
	tap.clear_buffer()
	var deadline := Time.get_ticks_msec() + 1000
	while tap.get_frames_available() < 4096 and Time.get_ticks_msec() < deadline:
		await process_frame
	var samples := tap.get_buffer(4096)
	var re := 0.0
	var im := 0.0
	for i: int in samples.size():
		var a := TAU * FREQ * i / AudioServer.get_mix_rate()
		var w := 1.0 - cos(TAU * i / maxi(1, samples.size()))
		re += w * samples[i].x * cos(a)
		im += w * samples[i].x * sin(a)
	return Vector2(re,im).length() / maxi(1, samples.size())


func _wave(path: String, rate: int) -> bool:
	var stream := AudioStreamWAV.new()
	var samples := PackedByteArray()
	samples.resize(rate * 4 * 2)
	for i: int in rate * 4:
		samples.encode_s16(i * 2, roundi(1200.0 * sin(TAU * FREQ * i / rate)))
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = rate
	stream.data = samples
	return stream.save_to_wav(path) == OK


func _run() -> void:
	var br := root.get_node("Bridge")
	var initial: Variant = br.setting(VOICE,80)
	var folder := ProjectSettings.globalize_path("user://voice-gain-%d" % OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(folder)
	var first := folder.path_join("a.wav")
	var second := folder.path_join("b.wav")
	_check(_wave(first, 8000) and _wave(second, 12000), "generated tones")
	var slot := AudioServer.get_bus_effect_count(0)
	AudioServer.add_bus_effect(0,tap)
	var data: Dictionary = Loader.load_json("res://data/strategy/rebuilt_pass.json")
	var event := {"id":"voice_trial","name":"voice","start":"talk","nodes":[{"id":"talk","kind":"dialogue","lines":[
		{"speaker":"A","text":"first","voice":first},{"speaker":"A","text":"second","voice":second}],
		"next":"end"},{"id":"end","kind":"end","text":"done"}]}
	data.intro_events = {"ferrymen":"voice_trial"}
	data.events = [event]
	var game: Node = load(STRATEGY).instantiate()
	root.add_child(game)
	await process_frame
	game._workshop_scenario = data
	game._open_title()
	br.set_setting(VOICE,100)
	var valid := _press(game.dialog,"渡し守　（",true)
	_check(valid,"normal title enters normal dialogue")
	if valid:
		await _game_voice(game._story_view,br)
	game.free()
	br.core = null
	await process_frame
	br.set_setting(VOICE,0)
	var author := View.new()
	author.project = data
	root.add_child(author)
	_check(author.begin(event,{}),"author route uses unchanged default player")
	var author_pcm := await _pcm()
	_check(author_pcm > .012 and is_equal_approx(author._dialogue_voice.volume_linear,1.0),"author voice remains audible with player volume zero")
	author.free()
	br.set_setting(VOICE,initial)
	AudioServer.remove_bus_effect(0,slot)
	await process_frame
	DirAccess.remove_absolute(first)
	DirAccess.remove_absolute(second)
	DirAccess.remove_absolute(folder)
	print("Dialogue voice settings: %d pass / %d fail" % [passes,errors])
	quit(int(errors != 0))


func _game_voice(view: Control,br:Node) -> void:
	if view == null:
		_check(false,"strategy dialogue view exists")
		return
	var live := view.find_child("ScenarioDialogueVoice",true,false) as AudioStreamPlayer
	if live == null or not live.playing:
		_check(false,"legacy voice player running")
		return
	var ref := await _pcm()
	var before := live.get_playback_position()
	br.set_setting(VOICE,50)
	var half := await _pcm()
	var later := live.get_playback_position()
	br.set_setting(VOICE,0)
	var muted := await _pcm()
	print("BODY_PCM 100/50/0 ",ref," ",half," ",muted)
	_check(ref > .012,"legacy voice at 100")
	_check(absf(half - ref * .5) < .003,"legacy voice at 50")
	_check(muted < .002,"legacy voice at 0")
	_check(live.playing and later >= before and live.get_playback_position() >= later,"active voice not restarted by slider")
	_check(_press(view,"次へ") and live.stream is AudioStreamWAV and live.stream.mix_rate == 12000,"normal advance to next voiced line")
	_check(await _pcm() < .002 and live.playing,"new voice does not leak at 0")
	var history := view.find_child("StoryDialogueHistory",true,false) as Button
	_check(history != null,"history button exists")
	if history == null:
		return
	history.pressed.emit()
	_check(live.stream_paused and await _pcm() < .002,"history pauses live voice")
	var hold := live.get_playback_position()
	var replay := view.find_child("StoryDialogueHistoryReplay",true,false) as Button
	_check(replay != null and not replay.disabled,"history replay button available")
	if replay == null:
		return
	replay.pressed.emit()
	var history_player := view.find_child("StoryDialogueHistoryVoice",true,false) as AudioStreamPlayer
	var history_zero := await _pcm()
	br.set_setting(VOICE,50)
	var history_half := await _pcm()
	br.set_setting(VOICE,100)
	var history_full := await _pcm()
	print("HISTORY_PCM 0/50/100 ",history_zero," ",history_half," ",history_full)
	_check(history_player != null and history_player.playing and history_zero < .002,"new history replay does not leak at 0")
	_check(history_full > .012 and absf(history_half - history_full * .5) < .003,"history replay follows mid-play changes")
	_check(live.stream_paused and absf(live.get_playback_position() - hold) < .08,"history keeps live voice at paused position")
	view._history.get_ok_button().pressed.emit()
	_check(not history_player.playing and not live.stream_paused and absf(live.get_playback_position() - hold) < .12,"close history stops replay and resumes position")
	_check(await _pcm() > .012,"live voice heard after close")
