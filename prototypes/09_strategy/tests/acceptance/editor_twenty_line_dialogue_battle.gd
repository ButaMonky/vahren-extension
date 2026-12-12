# #1591 の受取先を VAHREN_DIALOGUE_RECEIVED で指定する。戦略の後続場面は対象外。
extends SceneTree

const Loader := preload("res://scripts/data_loader.gd")
const Map := preload("res://scripts/battle_map.gd")
const Sim := preload("res://scripts/battle_sim.gd")
const BattleCutscene := preload("res://scripts/battle_cutscene.gd")
const Message := preload("res://scripts/strategy/cutscene_message.gd")

var passed := 0
var failed := 0
var returned: Array[Dictionary] = []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.size = Vector2i(1920, 1080)
	var folder := OS.get_environment("VAHREN_DIALOGUE_RECEIVED").replace("\\", "/").simplify_path()
	var shot := _received_shot(folder)
	if not shot.is_empty():
		var game: Node = load("res://scenes/main.tscn").instantiate()
		game.paused = true
		root.add_child(game)
		game.set_process(false)
		game.sim = _fixture(shot)
		game._setup_battle_view()
		game.camera.position = game.view.map_center()
		game.paused = false
		game.gimmick_view.dialogue_ended.connect(func(track: Dictionary): returned.append(track))
		await _exercise(game, shot)
		game.queue_free()
		for i in 4:
			await process_frame
	print("配布した会話の戦闘中再生　成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed > 0 or returned.size() != 1))


func _received_shot(folder: String) -> Dictionary:
	if not _check(folder.is_absolute_path() and FileAccess.file_exists(folder.path_join("game.json")), "受取先の作品"):
		return {}
	var package: Dictionary = Loader.load_json(folder.path_join("game.json"))
	var path := folder.path_join(package.scenarios[0].source)
	var scenario: Dictionary = Loader.load_json(path)
	for event in scenario.events:
		if event.id != "night_dispatch":
			continue
		for node in event.nodes:
			if node.id == "briefing":
				var shot := BattleCutscene.copy_shot(node.shot, path)
				var voices := {}
				for track in shot.tracks:
					if track.kind == "text":
						var voice := String(track.voice).simplify_path()
						if not voice.begins_with(folder + "/") or not FileAccess.file_exists(voice):
							continue
						voices[voice] = true
				if _check(voices.size() == 20, "移設先の異なる20音源を参照"):
					return shot
	_check(false, "配布した夜の会話を取得")
	return {}


func _fixture(shot: Dictionary) -> Sim:
	var data := Loader.load_all()
	var map := Map.new()
	map.setup(Map.blank_dict(36, 24), data.terrains, data.rules, data.objects)
	var stage := {"time_limit_sec": 30, "squads": [
		{"team": 0, "leader": "soldier", "x": 5.5, "y": 5.5, "facing": [1, 0], "hold": true, "troops": []},
		{"team": 1, "leader": "soldier", "x": 30.5, "y": 20.5, "facing": [-1, 0], "hold": true, "troops": []}]}
	var cues := Loader.load_gimmicks(["intro"], {"intro": {"name": "夜の会話", "start": {"type": "time", "t": 0},
		"tracks": [{"type": "cutscene", "at": 0.2, "pause_battle": true, "shot": shot}]}})
	var sim := Sim.new()
	sim.setup(map, stage, data.units, data.rules, 42, cues, data.effects, data.move_types)
	sim.set_auto(0, false)
	sim.set_auto(1, false)
	return sim


func _exercise(game: Node, shot: Dictionary) -> void:
	var sim: Sim = game.sim
	var view = game.gimmick_view
	for i in 120:
		game._process(sim.dt)
		if view.dialogue_active():
			break
	var held := sim.tick
	var remaining := sim.remaining_seconds()
	var rows: Array = shot.tracks.filter(func(t): return t.kind == "text")
	rows.sort_custom(func(a, b): return a.start < b.start)
	if not _check(held > 0 and view.dialogue_active() and rows.size() == 20 and view._dialogue_stops.size() == 20,
			"進行中の戦闘から20行の待ちを含む会話を開始"):
		return
	for i in rows.size():
		var row: Dictionary = rows[i]
		var stop: float = view._dialogue_stops[i]
		var middle := lerpf(row.start, stop, 0.5)
		game._process(middle - view._dialogue_clock.t)
		var canvas = view._dialogue_canvas
		var key := "%d:%s%s" % [String(row.id).length(), row.id, Message.LINE_ID]
		var audio: AudioStreamPlayer = canvas._playing.get(key)
		if not _check(is_instance_valid(audio) and audio.stream is AudioStreamWAV and audio.playing,
				"%d行目の声を再生" % (i + 1)):
			return
		game._process(stop - view._dialogue_clock.t + 0.000001)
		game._process(0.25)
		if not _check(view.dialogue_active() and view._dialogue_clock.waiting and is_equal_approx(view._dialogue_clock.t, stop)
				and view._dialogue_continue.visible and sim.tick == held and sim.remaining_seconds() == remaining
				and returned.is_empty() and _matches(canvas, row), "%d行目の全文・話者・表情を表示して戦闘を停止" % (i + 1)):
			return
		if i == 9 and DisplayServer.get_name() != "headless" and not OS.get_environment("VAHREN_BATTLE_DIALOGUE_CAPTURE").is_empty():
			await process_frame
			await RenderingServer.frame_post_draw
			var image := root.get_texture().get_image()
			_check(image.get_size() == Vector2i(1920, 1080) and image.save_png(OS.get_environment("VAHREN_BATTLE_DIALOGUE_CAPTURE")) == OK, "10行目の実画面を保存")
		var action := "Enter" if i % 2 == 0 else "クリック"
		var input: Variant
		if i % 2 == 0:
			var keypress := InputEventKey.new()
			keypress.keycode = KEY_ENTER
			input = keypress
		else:
			var click := InputEventMouseButton.new()
			click.button_index = MOUSE_BUTTON_LEFT
			click.position = Vector2(960, 540)
			input = click
		input.pressed = true
		root.push_input(input, true)
		input = input.duplicate()
		input.pressed = false
		root.push_input(input, true)
		if not _check(not view.dialogue_active() or not view._dialogue_clock.waiting, "%d行目を%sで解除" % [i + 1, action]):
			return
	if view.dialogue_active():
		game._process(float(shot.duration) - view._dialogue_clock.t + 0.01)
	_check(not view.dialogue_active() and sim.tick == held and returned.size() == 1
		and returned[0].shot == shot, "終了通知が元の演出を一度返す")
	for i in 10:
		game._process(sim.dt)
	_check(sim.tick > held and returned.size() == 1 and not view.dialogue_active(), "重複せず元の戦闘が進む")


func _matches(canvas: Control, row: Dictionary) -> bool:
	var texts: Array = canvas._pose.get("texts", [])
	if texts.size() != 1 or row.expressions.is_empty() or not String(row.properties.text).ends_with("<p>"):
		return false
	for id in row.expressions:
		var found := false
		for portrait in canvas._pose.get("portraits", []):
			if portrait.id == id and portrait.pose.expression == row.expressions[id]:
				found = true
		if not found:
			return false
	var frame: Dictionary = texts[0]
	return canvas.is_visible_in_tree() and frame.id == row.id and frame.speaker == row.speaker and frame.voice == row.voice \
		and frame.visible_characters == -1 and frame.pose.text == String(row.properties.text).trim_suffix("<p>")


func _check(ok: bool, label: String) -> bool:
	if ok:
		passed += 1
	else:
		failed += 1
	print("OK " if ok else "NG ", label)
	return ok
