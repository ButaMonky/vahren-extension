# 戦略の現在値をイベントのLuaが参照する。
extends SceneTree

const Flow := preload("res://scripts/strategy/scenario_event.gd")
const Loader := preload("res://scripts/data_loader.gd")
const Editor := preload("res://scripts/strategy/scenario_event_editor.gd")
const Battle := preload("res://scripts/strategy/strategy_battle.gd")
var passed := 0
var failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.size = Vector2i(1920, 1080)
	var facts := {"faction": "blue", "world": {
		"base_owners": {"fort": "red"}, "person_bases": {"pilot": "west"},
		"year": 2, "month": 4, "season": "spring"}}
	var source := "return base_owner('fort') == 'blue' and person_base('pilot') == 'west' and year() == 2 and month() == 4 and season_id() == 'spring'"
	_check(_condition_is(source, facts, false), "敵の砦では成立しない")
	facts.world.base_owners.fort = "blue"
	_check(_condition_is(source, facts, true), "奪還後は同じLuaが成立する")
	_check(_condition_is("return base_owner('missing') == nil and person_base('missing') == nil", facts, true),
		"存在しないIDをnilで調べられる")
	_check(_condition_is("return base_owner('fort') == nil and season_id() == nil", {"faction": "blue"}, true),
		"戦略状態のない下見はデータの欠落をnilで区別する")
	await _run_campaign()
	print("戦略の現在値をLua条件で読む　成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed > 0))


func _run_campaign() -> void:
	var data: Dictionary = Loader.load_json("res://data/strategy/city_workshop.json")
	var source := "return base_owner('workshop_city') == 'blue' and person_base('pilot') == 'workshop_city'"
	data.events = [{"id": "gate", "start": "before", "nodes": [
		{"id": "before", "kind": "dialogue", "text": "渡し場へ", "next": "branch"},
		{"id": "branch", "kind": "branch", "lua": source, "yes": "captured", "no": "waiting"},
		{"id": "captured", "kind": "end", "text": "砦を確保"},
		{"id": "waiting", "kind": "end", "text": "砦は敵の手にある"}]}]
	data.intro_events = {"blue": "gate"}
	var units: Dictionary = Loader.load_json("res://data/units.json")
	data.unit_defs = {
		"world_test_captain": units.archer.merged({"hp": 250, "atk": 60, "range": 10, "cooldown": 0.2}, true),
		"world_test_guard": units.soldier.merged({"hp": 3, "atk": 0, "speed": 0}, true),
	}
	for person: Dictionary in data.persons:
		if person.id == "pilot":
			person.leader = "world_test_captain"
		elif person.id == "keeper":
			person.leader = "world_test_guard"
			person.troops = 0
	for base: Dictionary in data.bases:
		if base.id == "workshop_city":
			base.battle_gimmicks = []
	var editor := Editor.new()
	editor.scenario = data
	root.add_child(editor)
	editor.select_node(1)
	var check := editor.find_child("ScenarioConditionCheck", true, false) as Button
	var result := editor.find_child("ScenarioConditionResult", true, false) as Label
	if not _check(check != null and result != null, "作者向けのLua条件を開く"):
		editor.queue_free()
		return
	check.pressed.emit()
	_check(result.text.contains("不成立") and result.text.contains("waiting"),
		"下見のLuaは作品の開始時の拠点を参照する")
	var capture := OS.get_environment("VAHREN_LUA_WORLD_CAPTURE")
	if not capture.is_empty():
		await RenderingServer.frame_post_draw
		_check(root.get_texture().get_image().save_png(capture) == OK, "1920×1080の戦略状態の下見を撮影")
	editor.queue_free()
	await process_frame

	change_scene_to_file("res://scenes/strategy.tscn")
	await scene_changed
	var game := current_scene
	game.set_process(false)
	game._workshop_scenario = data
	game._start_new("blue")
	if not _check(game._story_view != null and game.core.story.node == "before", "通常の章が会話から始まる"):
		return
	game._story_view._advance()
	_check(game.core.story.node == "waiting", "戦闘前の通常プレイでは不成立")
	game._close_story()
	game._open_story("gate")
	var bridge := root.get_node("Bridge")
	var slot := 1600 + OS.get_process_id()
	while FileAccess.file_exists(bridge.save_path(slot)):
		slot += 1
	var path: String = bridge.save_path(slot)
	var saved_before: bool = bridge.save_game(slot) and bridge.load_game(slot)
	if not _check(saved_before, "出撃前の戦略セーブを通常の保存枠から読む"):
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)
		return
	game._after_load()
	var attack: Dictionary = game.core.make_attack(["pilot"], "workshop_city")
	var stage := Battle.build_stage(game.core, attack, "attack")
	var outcome := Battle.run_auto(stage)
	if not _check(outcome.get("winner") == "attack", "再開した作品の通常の自動戦闘で勝つ"):
		DirAccess.remove_absolute(path)
		return
	game.core.apply_battle(attack, outcome)
	_check(game.core.bases.workshop_city.owner == "blue" and game.core.persons.pilot.base == "workshop_city",
		"通常の勝敗処理で拠点と人材の居場所が変わる")
	var loaded: bool = bridge.save_game(slot) and bridge.load_game(slot)
	DirAccess.remove_absolute(path)
	if not _check(loaded, "決着後も通常の保存枠を読み戻す"):
		return
	game._after_load()
	if not _check(game._story_view != null and game.core.story.node == "before"
			and not game.core.story.context.has("world"), "戦略の値は場面の保存に複製せず、再開できる"):
		return
	game._story_view._advance()
	_check(game.core.story.node == "captured", "再開した本番のLuaは決着後の拠点と人材を参照する")
	bridge.core = null


func _check(ok: bool, label: String) -> bool:
	if ok:
		passed += 1
	else:
		failed += 1
		print("NG: " + label)
	return ok


func _condition_is(source: String, facts: Dictionary, value: bool) -> bool:
	var result: Variant = Flow.evaluate_condition(source, facts)
	return result is bool and result == value
