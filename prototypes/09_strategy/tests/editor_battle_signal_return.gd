# 同じ勝敗でも、実戦から持ち帰った合図で章の行き先が変わる。
extends SceneTree

const Data := preload("res://scripts/data_loader.gd")
const StrategyData := preload("res://scripts/strategy/strategy_data.gd")
const StrategyBattle := preload("res://scripts/strategy/strategy_battle.gd")
const Map := preload("res://scripts/battle_map.gd")
const SIGNAL_ID := "橋の崩落"
const BRIDGE_NAME := "峠の木橋"
const MAP_CUE := "gimmicks/signal-test.json"
const TARGET := "b15"

var passed := 0
var failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var with_signal := await _fight(true)
	var without_signal := await _fight(false)
	_check(not with_signal.is_empty() and with_signal == without_signal,
		"合図の有無で勝敗・刻み・戦闘照合値が変わらない")
	print("戦闘の合図で戦略へ帰還：成功 %d、失敗 %d" % [passed, failed])
	quit(1 if failed > 0 else 0)


func _fight(tagged: bool) -> Dictionary:
	var bridge := root.get_node("Bridge")
	var key := Time.get_ticks_usec()
	var map_path := "user://battle-signal-return-%d.json" % key
	var map: Dictionary = Map.blank_dict(40, 30)
	map.objects = [{"id": "bridge_wood", "x": 20, "y": 14, "h": 3, "event_name": BRIDGE_NAME}]
	var cue := {"format": "vahren-gimmick", "version": 1, "name": "橋の台本",
		"start": {"type": "time", "t": 0.2}, "tracks": []}
	if tagged:
		cue.result_signal = SIGNAL_ID
		cue.tracks = [{"type": "object_change", "at": 0.0, "object": BRIDGE_NAME, "to": "bridge_debris"}]
	map.gimmicks = [MAP_CUE]
	map.gimmick_scripts = {MAP_CUE: cue}
	var file := FileAccess.open(map_path, FileAccess.WRITE)
	if not _check(file != null, "試験用の戦場を作る"):
		return {}
	file.store_string(JSON.stringify(map))
	file.close()

	var scenario: Dictionary = Data.load_json("res://data/strategy/scenario.json")
	var story := _story_doc()
	scenario.events = [story]
	var core = StrategyData.make_core(scenario)
	core.new_game(690)
	var attack: Dictionary = core.make_attack(["p01"], TARGET)
	core.story = {"event": story.id, "node": "battle", "waiting": true, "base": TARGET, "context": {}}
	core.bases[TARGET]["battle_time_limit_sec"] = 1
	var stage := StrategyBattle.build_stage(core, attack, "attack")
	stage.map = map_path
	stage._seed = 691
	for i in stage.squads.size():
		var squad: Dictionary = stage.squads[i]
		squad.x = 7 if i == 0 else 28
		squad.y = 7 if i == 0 else 21
		squad.facing = [1, 0] if i == 0 else [-1, 0]
		squad.hold = true
	bridge.core = core
	bridge.battle_request = {"attack": attack, "stage": stage}
	bridge.battle_result = {}
	change_scene_to_file("res://scenes/main.tscn")
	await scene_changed
	var battle := current_scene
	battle.set_process(false)
	for i in 31:
		if battle.sim.winner != -1:
			break
		battle._process(battle.sim.dt)
	_check(battle.sim.winner == 2 and battle.sim.tick == 30 and battle.end_label.visible,
		"通常戦闘は同じ時刻に防衛側の勝利で終わる")
	_check(battle.sim.map.object_by_event_name(BRIDGE_NAME).get("id", "") == ("bridge_debris" if tagged else "bridge_wood"),
		"作った台本が実戦の橋を崩落させる")
	var result := {"winner": battle.sim.winner, "tick": battle.sim.tick, "hash": battle.sim.checksum()}
	_send_key(KEY_ENTER)
	var game := await _wait_for_strategy()
	DirAccess.remove_absolute(map_path)
	if not _check(game != null, "Enterで通常戦闘から戦略画面に戻る"):
		return {}
	game.set_process(false)
	var expected: Array = [SIGNAL_ID] if tagged else []
	_check(game.core.story.get("battle_signals", []) == expected and game.core.story.get("battle_timed_out") == true,
		"帰還した戦略に勝敗とは別の合図を保存する")
	if tagged:
		var slot := 100000 + int(key % 1000000000)
		var save_path: String = bridge.save_path(slot)
		if _check(not FileAccess.file_exists(save_path) and bridge.save_game(slot), "帰還後に戦略セーブを書き出す"):
			var saved: Dictionary = Data.load_json(save_path)
			_check(saved.get("story", {}).get("battle_signals", []) == expected, "セーブの帰還待ちに合図が入る")
			game._load_slot(slot)
			DirAccess.remove_absolute(save_path)
	else:
		game._resume_story_battle()
	var expected_branch := "collapsed" if tagged else "ordinary"
	var view: Node = game._story_view
	_check(view != null and view.flow.current_id == expected_branch
		and not game.core.story.has("battle_signals")
		and game.core.story.get("context", {}).get("battle_signals", []) == expected,
		"章のLuaで合図に応じて分岐し、帰還待ちは一度だけ消費される")
	bridge.core = null
	return result


func _story_doc() -> Dictionary:
	return {"id": "battle_signal_test", "name": "戦闘の合図", "start": "battle", "nodes": [
		{"id": "battle", "kind": "battle", "base": TARGET, "win": "bridge", "lose": "bridge", "timeout": "bridge"},
		{"id": "bridge", "kind": "branch", "lua": "return battle_signal('%s')" % SIGNAL_ID,
			"yes": "collapsed", "no": "ordinary"},
		{"id": "collapsed", "kind": "end", "text": "橋が崩れた"},
		{"id": "ordinary", "kind": "end", "text": "通常の帰還"},
	]}


func _send_key(code: Key) -> void:
	for pressed in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.pressed = pressed
		root.push_input(event, true)


func _wait_for_strategy() -> Node:
	var deadline := Time.get_ticks_msec() + 10000
	while Time.get_ticks_msec() < deadline:
		if current_scene != null and current_scene.scene_file_path == "res://scenes/strategy.tscn":
			return current_scene
		await process_frame
	return null


func _check(ok: bool, caption: String) -> bool:
	if ok:
		passed += 1
	else:
		failed += 1
		print("NG ", caption)
	return ok
