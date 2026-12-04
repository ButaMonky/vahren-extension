# 山道の開通から、戦略地図・保存・通常戦闘までを通す。
extends SceneTree

const Loader := preload("res://scripts/data_loader.gd")
const Strategy := preload("res://scripts/strategy/strategy_data.gd")
const Authoring := preload("res://scripts/strategy/scenario_authoring.gd")
const Inspector := preload("res://scripts/strategy/scenario_project_inspector.gd")
const Flow := preload("res://scripts/strategy/scenario_event.gd")
const MapEditor := preload("res://scripts/strategy/strategy_map_editor.gd")
const EventEditor := preload("res://scripts/strategy/scenario_event_editor.gd")
const ORIGIN := "cedar_town"
const DESTINATION := "cloud_post"
const LEADER := "guide"
const ROUTE := [ORIGIN, DESTINATION]
var _passed := 0
var _failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.size = Vector2i(1920, 1080)
	var data: Dictionary = Loader.load_json("res://data/strategy/mountain_pass.json")
	_check(Authoring.validate(data).is_empty(), "見本が作品として有効")
	var issues: Array[Dictionary] = Inspector.inspect(data)
	_check(not issues.any(func(issue: Dictionary) -> bool: return issue.get("route") == "event"),
		"作品検査はLua変更から結末への経路を認識する")
	_test_graph(data)
	_test_effect(data)
	await _test_authoring(data)
	await _test_campaign(data)
	print("山道の開通　成功 %d、失敗 %d" % [_passed, _failed])
	quit(int(_failed > 0))


func _test_graph(data: Dictionary) -> void:
	var core = Strategy.make_core(data)
	core.new_game(37)
	_check(not core.can_attack([LEADER], DESTINATION).is_empty(), "開通前の山道から出撃できない")
	_check(ROUTE not in core.active_road_pairs and not core.roads[DESTINATION].has(ORIGIN),
		"開通前の山道が描画と双方向の接続に出ない")
	core.faction("blue").money = 0
	_check(core.cpu_next("blue").get("to", "") != DESTINATION, "開通前にCPUが山道を選ばない")
	var legacy: Dictionary = core.to_dict()
	core.open_roads([ROUTE])
	_check(core.cpu_next("blue").get("to", "") == DESTINATION, "開通後はCPUも山道から出撃候補を選ぶ")
	_check(core.can_attack([LEADER], DESTINATION).is_empty() and ROUTE in core.active_road_pairs
		and core.roads[DESTINATION].count(ORIGIN) == 1, "開通後は出撃・表示・逆方向が同じ接続を使う")
	core.from_dict(legacy)
	_check(not core.can_attack([LEADER], DESTINATION).is_empty(), "開通記録のない保存は新規の開通状態を持ち越さない")
	var invalid := data.duplicate(true)
	invalid.closed_roads.append([ORIGIN, "unknown"])
	_check(not Authoring.validate(invalid).is_empty(), "存在しない開通待ちの道を作品検査で拒否する")


func _test_effect(data: Dictionary) -> void:
	var core = Strategy.make_core(data)
	core.new_game(37)
	var flow := Flow.new()
	flow.open_roads = core.open_roads
	var document: Dictionary = data.events[0].duplicate(true)
	document.start = "open"
	var unbound := Flow.new()
	_check(not unbound.start(document) and not unbound.problem.is_empty(), "適用先を接続しない再生は変更を成功と扱わない")
	document.nodes[3].lua += "\nopen_road('cedar_town', 'missing')"
	_check(not flow.start(document) and flow.problem.contains("missing"), "不正な道のIDを作者に示す")
	_check(ROUTE not in core.active_road_pairs, "同じ場面に不正な要求があるとき、正しい要求も適用しない")
	document.nodes[3].lua = "open_road('cedar_town', 'cloud_post'); while true do end"
	_check(not flow.start(document) and ROUTE not in core.active_road_pairs, "Luaが命令数を超えた場合も開通しない")
	_check(Flow.evaluate_condition("open_road('cedar_town', 'cloud_post'); return true", {}) is String,
		"条件のLuaから戦略を変更できない")
	document.nodes[3].lua = "open_road('cedar_town', 'cloud_post'); open_road('cloud_post', 'cedar_town')"
	_check(flow.start(document) and flow.start(document) and core.active_road_pairs.count(ROUTE) == 1
		and core.roads[ORIGIN].count(DESTINATION) == 1, "同じ場面と逆向きの指定を繰り返しても道が重複しない")


func _test_authoring(data: Dictionary) -> void:
	var workshop := MapEditor.new()
	var draft := data.duplicate(true)
	draft.erase("closed_roads")
	workshop.initial_data = draft
	root.add_child(workshop)
	workshop.selected = ORIGIN
	workshop.action = "closed_road"
	workshop.map_pressed(DESTINATION, Vector2.ZERO)
	_check(workshop.doc.data.get("closed_roads", []) == [ROUTE], "地図制作で既存の道を開通待ちにできる")
	workshop._change_map_history(false)
	_check(workshop.doc.data.get("closed_roads", []).is_empty(), "取り消すと開通待ちの指定が消える")
	workshop._change_map_history(true)
	_check(workshop.doc.data.get("closed_roads", []) == [ROUTE], "やり直すと開通待ちの指定が戻る")
	workshop.queue_free()
	await process_frame

	var editor := EventEditor.new()
	editor.scenario = data
	root.add_child(editor)
	editor.select_node(3)
	var edit := editor.find_child("ScenarioEffectLua", true, false) as CodeEdit
	_check(edit != null and edit.text.contains("open_road"), "イベント制作でLua変更を直接編集できる")
	var before := JSON.stringify(data)
	editor._play(true)
	if _check(editor._preview != null and editor._preview.flow.current_id == "opened", "選んだLua変更から通常の下見を続ける"):
		_press(editor._preview, "閉じる")
	_check(JSON.stringify(data) == before, "開通の下見を閉じても作品の初期状態は同じ")
	editor.queue_free()
	await process_frame


func _test_campaign(data: Dictionary) -> void:
	change_scene_to_file("res://scenes/strategy.tscn")
	await scene_changed
	var game := current_scene
	game.set_process(false)
	var bridge := root.get_node("Bridge")
	game._workshop_scenario = data
	game._start_new("blue")
	if not _check(_press(game._story_view, "今日は引き返す"), "通常プレイで不成立の選択肢を押す"):
		return
	_check(game.core.story.node == "blocked" and not game.core.can_attack([LEADER], DESTINATION).is_empty(),
		"不成立なら通常プレイでも山道は閉じたまま")
	_press(game._story_view, "閉じる")
	game._open_story("the_pass")
	if not _check(_press(game._story_view, "古道を調べる"), "成立の選択肢から演出を始める"):
		return
	_check(game.core.story.node == "scout" and ROUTE not in game.core.active_road_pairs, "演出に入った直後は未開通")
	var slot := 1800 + OS.get_process_id()
	while FileAccess.file_exists(bridge.save_path(slot)):
		slot += 1
	var path: String = bridge.save_path(slot)
	var resumed: bool = bridge.save_game(slot) and bridge.load_game(slot)
	if not _check(resumed, "演出の途中で通常の保存枠に保存して再開できる"):
		_remove_save(path)
		return
	game._after_load()
	if not _check(_press(game._story_view, "次へ"), "再開した演出の「次へ」でスキップできる"):
		_remove_save(path)
		return
	_check(game.core.story.node == "opened" and game.core.active_road_pairs.count(ROUTE) == 1,
		"演出を飛ばしても道は一度だけ開通する")
	_press(game._story_view, "閉じる")
	resumed = bridge.save_game(slot) and bridge.load_game(slot)
	if not _check(resumed, "開通後の戦略セーブを通常の保存枠から読み戻せる"):
		_remove_save(path)
		return
	var session = bridge.core
	var saved: Dictionary = Loader.load_json(path)
	saved.opened_roads.append(["missing", DESTINATION])
	var file := FileAccess.open(path, FileAccess.WRITE)
	if _check(file != null, "不正な開通記録を試すために保存枠を書き換える"):
		file.store_string(JSON.stringify(saved))
		file.close()
		_check(not bridge.load_game(slot) and "missing" in bridge.load_problem and bridge.core == session,
			"不正な開通記録は読み込みを中断して、現在の戦略状態を保つ")
	_remove_save(path)
	game._after_load()
	game.selected_base = ORIGIN
	game.picked = [LEADER]
	game.mode = "attack"
	_check(game._targets().has(DESTINATION), "再開した戦略地図が山道の先を出撃候補にする")
	game.on_map_click(game.base_pos(DESTINATION), MOUSE_BUTTON_LEFT)
	if not _check(_press(game.dialog, "戦う（戦闘画面へ）"), "山道の先をクリックして通常の戦闘を選べる"):
		return
	await scene_changed
	_check(current_scene.scene_file_path == "res://scenes/main.tscn"
		and bridge.battle_request.get("attack", {}).get("to") == DESTINATION,
		"山道から通常戦闘のシーンを開始する")


func _press(parent: Node, title: String) -> bool:
	if parent == null:
		return false
	for button: Button in parent.find_children("*", "Button", true, false):
		if button.text == title and not button.disabled:
			button.pressed.emit()
			return true
	return false


func _remove_save(path: String) -> void:
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(path)


func _check(ok: bool, title: String) -> bool:
	if ok:
		_passed += 1
	else:
		_failed += 1
		push_error(title)
	return ok
