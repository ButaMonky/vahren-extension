# 章で退却路を変え、同じ通常戦闘から帰還した守備隊長の行き先を比べる。
extends SceneTree

const Data := preload("res://scripts/data_loader.gd")
const Strategy := preload("res://scripts/strategy/strategy_data.gd")
const Battle := preload("res://scripts/strategy/strategy_battle.gd")
const Map := preload("res://scripts/battle_map.gd")
const SCENARIO := "res://data/strategy/bridge_repair.json"
const MAP_CUE := "gimmicks/retreat-route-test.json"
const CHAPTER := "retreat_route_test"
const TARGET := "tower"

var passed := 0
var failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if DisplayServer.get_name() != "headless":
		root.mode = Window.MODE_WINDOWED
		root.borderless = true
		root.size = Vector2i(1920, 1080)
	var map_path := "user://chapter-retreat-route-%d.json" % Time.get_ticks_usec()
	if _check(_write_map(map_path), "退却だけを比較するため、同じ静かな戦場を用意する"):
		var baseline := await _fight(map_path, "baseline")
		var changed := await _fight(map_path, "changed")
		var trapped := await _fight(map_path, "trapped")
		_check(not baseline.is_empty() and baseline == changed and baseline == trapped,
			"同じ種の通常戦闘は、退却路を変えても勝敗・刻み・照合値が一致する")
	DirAccess.remove_absolute(map_path)
	print("章で変えた退却路と実戦帰還：成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed > 0))


func _write_map(path: String) -> bool:
	var raw: Dictionary = Map.blank_dict(40, 30)
	var cue := {"format": "vahren-gimmick", "version": 1, "name": "占領後の退却先を確かめる",
		"start": {"type": "time", "t": 0}, "tracks": [{"type": "battle_finish", "at": 0.2, "side": "attack"}]}
	raw.gimmicks = [MAP_CUE]
	raw.gimmick_scripts = {MAP_CUE: cue}
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(JSON.stringify(raw))
	file.close()
	return true


func _fight(map_path: String, mode: String) -> Dictionary:
	var changed := mode == "changed"
	var trapped := mode == "trapped"
	var bridge := root.get_node("Bridge")
	var scenario: Dictionary = Data.load_json(SCENARIO)
	scenario.retreat_routes = [["depot", TARGET], [TARGET, "pass"]]
	for site: Dictionary in scenario.bases:
		if site.id == "depot":
			site.owner = "coast"
		elif site.id == TARGET:
			site.maps = {"default": map_path}
	scenario.events = [_chapter(mode)]
	for faction: Dictionary in scenario.factions:
		faction.player = faction.id == "ferrymen"
	var core = Strategy.make_core(scenario)
	core.new_game(695)
	core.weather["center"] = "clear"
	bridge.core = core
	bridge.battle_request = {}
	bridge.battle_result = {}
	change_scene_to_file("res://scenes/strategy.tscn")
	await scene_changed
	var strategy := current_scene
	strategy.set_process(false)
	strategy._open_story(CHAPTER)
	var story: Node = strategy._story_view
	if not _check(story != null and story.flow.problem.is_empty() and story.flow.current_id == "front",
			"戦略の章でLuaを反映し、灯台への出撃場面に進む"):
		return {}
	story.battle_requested.emit(TARGET)
	var attack: Dictionary = core.make_attack(["mio"], TARGET)
	if not _check(not attack.has("error") and "toki" in attack.get("defenders", []),
			"占領戦の守備隊に退却を確かめるトキがいる"):
		return {}
	attack.seed = 695
	var stage := Battle.build_stage(core, attack, "attack")
	for i in stage.squads.size():
		var squad: Dictionary = stage.squads[i]
		squad.x = 7 if i == 0 else 28
		squad.y = 7 if i == 0 else 21
		squad.facing = [1, 0] if i == 0 else [-1, 0]
		squad.hold = true
	strategy._fight(attack, stage)
	await scene_changed
	var battle := current_scene
	battle.set_process(false)
	for i in 12:
		if battle.sim.winner != -1:
			break
		battle._process(battle.sim.dt)
	_check(battle.sim.winner == 0 and battle.end_label.visible,
		"戦闘の台本で攻め側勝利となり、帰還の案内が出る")
	var result := {"winner": battle.sim.winner, "tick": battle.sim.tick, "hash": battle.sim.checksum()}
	_enter()
	var game := await _wait_for_strategy()
	if not _check(game != null, "Enterで占領結果を戦略に持ち帰る"):
		return {}
	game.set_process(false)
	var destination := TARGET if trapped else "depot" if changed else "pass"
	_check(game.core.bases[TARGET].owner == "ferrymen" and game.core.persons.toki.base == destination
		and game.core.persons.toki.faction == ("" if trapped else "coast") and game.core.persons.toki.troops == 7,
		"北岬の灯台が占領され、トキの生存兵7人が %s に退却する" % destination)
	if trapped:
		_check(game.core.bases.depot.owner == "coast" and game.core.bases.pass.owner == "coast",
			"味方の拠点が二つ残っていても、到達する接続がなければ退却しない")
	var retreat_label := "退却先なし" if trapped else "退却先：" + String(game.core.bases[destination].name)
	var matching_label := false
	for label: Label in game.dialog.find_children("*", "Label", true, false):
		if "トキ" in label.text and retreat_label in label.text:
			matching_label = true
	_check(matching_label, "戦闘の結果画面でトキの退却先を読める")
	game._close_dialog()
	if _check(game.core.story.get("battle_won") == true, "占領結果を章へ渡す"):
		game._resume_story_battle()
	_check(game._story_view != null and game._story_view.flow.current_id == ("stranded" if trapped else "warehouse" if changed else "fence"),
		"帰還後の章のLuaがトキの実際の退却先を読む")
	if changed:
		await _capture()
	bridge.core = null
	return result


func _chapter(mode: String) -> Dictionary:
	var route := "-- 初期の退却路を使う"
	if mode != "baseline":
		route = 'set_retreat_route("tower", "pass", false)'
	if mode == "changed":
		route += '\nset_retreat_route("tower", "depot", true)'
	return {"id": CHAPTER, "name": "灯台からの退却", "start": "route", "nodes": [
		{"id": "route", "kind": "lua_effect", "lua": route, "next": "front"},
		{"id": "front", "kind": "battle", "base": TARGET, "win": "destination", "lose": "wrong"},
		{"id": "destination", "kind": "branch", "lua": 'return person_base("toki") == "depot"',
			"yes": "warehouse", "no": "check_escape"},
		{"id": "check_escape", "kind": "branch", "lua": 'return person_base("toki") == "pass"',
			"yes": "fence", "no": "stranded"},
		{"id": "stranded", "kind": "end", "text": "逃げられる味方の拠点がなく、トキは灯台で在野になった。"},
		{"id": "warehouse", "kind": "end", "text": "北岬の灯台を占領した。守備隊長トキは生存兵を連れて港の倉へ退却した。"},
		{"id": "fence", "kind": "end", "text": "北岬の灯台を占領した。守備隊長トキは生存兵を連れて迂回路の柵へ退却した。"},
		{"id": "wrong", "kind": "end", "text": "占領できなかった。"},
	]}


func _enter() -> void:
	for pressed in [true, false]:
		var event := InputEventKey.new()
		event.keycode = KEY_ENTER
		event.pressed = pressed
		root.push_input(event, true)


func _wait_for_strategy() -> Node:
	var deadline := Time.get_ticks_msec() + 10000
	while Time.get_ticks_msec() < deadline:
		if current_scene != null and current_scene.scene_file_path == "res://scenes/strategy.tscn":
			return current_scene
		await process_frame
	return null


func _capture() -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty() or DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	_check(image.get_size() == Vector2i(1920, 1080) and image.save_png(args[0]) == OK,
		"退却した先を読む通常画面を1920×1080で保存する")


func _check(ok: bool, caption: String) -> bool:
	if ok:
		passed += 1
	else:
		failed += 1
		print("NG ", caption)
	return ok
