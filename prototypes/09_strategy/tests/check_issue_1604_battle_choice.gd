# #1604 同じ選択帯を戦略イベントと戦闘で再生し、分岐と結果を比べる。
extends SceneTree

const Loader := preload("res://scripts/data_loader.gd")
const Map := preload("res://scripts/battle_map.gd")
const Sim := preload("res://scripts/battle_sim.gd")
const Player := preload("res://scripts/strategy/scenario_event_view.gd")
const Choice := preload("res://scripts/strategy/cutscene_choice.gd")

var failed := 0
var returned: Array[Dictionary] = []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.size = Vector2i(1920, 1080)
	var north := Choice.default_item(0, 2, "north", "北へ")
	var south := Choice.default_item(1, 2, "south", "南へ")
	south.goto = "南門"
	var shot := {"duration": 6.0, "markers": [{"name": "南門", "kind": "label", "time": 4.0}],
		"tracks": [{"id": "gate", "kind": "choice", "start": 2.0, "end": 2.5, "layer": 1,
			"properties": {"result_name": "route"}, "keys": {}, "items": [north, south]}]}
	for keyboard in [true, false]:
		shot.tracks[0].properties.default_index = 0 if keyboard else 1
		var expected := {"route": "south" if keyboard else "north"}
		var player := Player.new()
		root.add_child(player)
		player.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		var doc := {"id": "gate", "name": "門", "start": "a", "nodes": [
			{"id": "a", "kind": "shot", "title": "門", "shot": shot, "next": "b"},
			{"id": "b", "kind": "end", "text": "終"}]}
		_check(player.begin(doc, {}, {}), "戦略で開始")
		player.set_process(false)
		player._process(3.0)
		_choose(keyboard)
		player._process(0.3)
		var destination: float = player._clock
		_check(is_equal_approx(destination, 4.0 if keyboard else 2.5), "戦略の目印移動と通常進行")
		_check(player.flow.context.get("choice_results") == expected, "戦略で決定")
		player.free()
		var game: Node = load("res://scenes/main.tscn").instantiate()
		game.paused = true
		root.add_child(game)
		game.set_process(false)
		game.sim = _fixture(shot)
		game._setup_battle_view()
		game.camera.position = game.view.map_center()
		game.paused = false
		returned.clear()
		game.gimmick_view.dialogue_ended.connect(func(track: Dictionary): returned.append(track))
		_battle(game, keyboard, expected, destination)
		game.queue_free()
		for i in 4:
			await process_frame
	print("#1604 失敗 %d" % failed)
	quit(int(failed > 0))


func _battle(game: Node, keyboard: bool, expected: Dictionary, destination: float) -> void:
	var sim: Sim = game.sim
	var view = game.gimmick_view
	for i in 120:
		game._process(sim.dt)
		if view.dialogue_active():
			break
	var held := sim.tick
	game._process(3.0)
	if not _check(held > 0 and view.dialogue_active() and view._dialogue_clock.waiting
			and not view._dialogue_continue.visible, "選択待ちでは次へを隠す"):
		return
	if not _restore(game, {}):
		return
	_click(Vector2(50, 50))
	view.continue_dialogue()
	game._process(8.0)
	if not _check(view.dialogue_active() and view._dialogue_clock.waiting and sim.tick == held
			and view._dialogue_clock.choices.is_empty(), "場外クリックと次へで進まず戦闘停止"):
		return
	_choose(keyboard)
	game._process(0.1)
	if not _check(view.dialogue_active() and view._dialogue_clock.waiting and view._dialogue_clock.choices == expected,
			"決定を記録し表示中は待つ") or not _restore(game, expected):
		return
	_choose(not keyboard)
	game._process(0.2)
	if not _check(view.dialogue_active() and not view._dialogue_clock.waiting
			and is_equal_approx(view._dialogue_clock.t, destination) and view._dialogue_clock.choices == expected,
			"決定を変えず残りの表示時間が過ぎたら戦略と同じ秒へ進む"):
		return
	game._process(6.1)
	_check(not view.dialogue_active() and sim.tick == held and returned.size() == 1
		and returned[0].get("choice_results") == expected and game.dialogue_choice_results == expected
		and view.dialogue_state().completed.size() == 1, "戦闘へ結果を一度だけ渡す")
	for i in 10:
		game._process(sim.dt)
	_check(sim.tick > held and returned.size() == 1 and game.dialogue_choice_results == expected, "戦闘再開")
	var saved: Dictionary = JSON.parse_string(JSON.stringify(game._battle_view_state()))
	game._setup_battle_view()
	game._restore_battle_view(saved)
	game._process(sim.dt)
	_check(not view.dialogue_active() and returned.size() == 1 and game.dialogue_choice_results == expected,
		"終了後の復元でも結果を保持し通知を繰り返さない")


func _restore(game: Node, expected: Dictionary) -> bool:
	var view = game.gimmick_view
	var saved: Dictionary = JSON.parse_string(JSON.stringify(game._battle_view_state()))
	game._setup_battle_view()
	game._restore_battle_view(saved)
	return _check(view.dialogue_active() and view._dialogue_clock.waiting
		and view._dialogue_clock.choices == expected and returned.is_empty(), "選択待ちを復元")


func _choose(keyboard: bool) -> void:
	if keyboard:
		for code in [KEY_DOWN, KEY_ENTER]:
			var event := InputEventKey.new()
			event.keycode = code
			_press(event)
	else:
		_click(Vector2(960, 504))


func _click(point: Vector2) -> void:
	var event := InputEventMouseButton.new()
	event.position = point
	event.global_position = point
	event.button_index = MOUSE_BUTTON_LEFT
	_press(event)


func _press(event: InputEvent) -> void:
	event.pressed = true
	root.push_input(event, true)
	event = event.duplicate()
	event.pressed = false
	root.push_input(event, true)


func _check(ok: bool, label: String) -> bool:
	if not ok:
		failed += 1
	print("OK " if ok else "NG ", label)
	return ok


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
