# 再開発が街のIDや戦場を保ち、Lua変更と保存・再開を通ることを確かめる。
extends SceneTree

const Loader := preload("res://scripts/data_loader.gd")
const Strategy := preload("res://scripts/strategy/strategy_data.gd")
const Flow := preload("res://scripts/strategy/scenario_event.gd")
const EventEditor := preload("res://scripts/strategy/scenario_event_editor.gd")
const StrategyBattle := preload("res://scripts/strategy/strategy_battle.gd")
const Core := preload("res://scripts/strategy/core.gd")

const FROM := "b01"
const TOWN := "b05"
const NEW_NAME := "翠鉄の市"
const REDEVELOP := "redevelop_town('b05', '翠鉄の市', 'city')"
const OPEN := "open_road('b01', 'b05')"
var _passed := 0
var _failed := 0


# オートロードの準備ができてから作品を開く。
func _initialize() -> void:
	_run.call_deferred()


# 既存の鉄の町を、台本から同じ街として再開発する。
func _run() -> void:
	if DisplayServer.get_name() != "headless":
		root.mode = Window.MODE_WINDOWED
		root.borderless = true
		root.size = Vector2i(1920, 1080)
	var data := _fixture(REDEVELOP)
	_validation(data)
	await _author(data)
	await _play(data)
	_finish()


# 同じ自動進行中の開通と再開発を、一括で検査してから反映する。
func _validation(data: Dictionary) -> void:
	var core = Strategy.make_core(data)
	core.new_game(599)
	var flow := Flow.new()
	flow.apply_world_changes = core.apply_world_changes
	var original: Dictionary = core.bases[TOWN].duplicate(true)
	var original_hash: String = core.state_hash()
	var legacy: Dictionary = JSON.parse_string(JSON.stringify(core.to_dict()))
	for invalid: String in [
		"redevelop_town('missing', '名前', 'city')",
		"redevelop_town('b04', '名前', 'city')",
		"redevelop_town('b05', '', 'city')",
		"redevelop_town('b05', '名前', 'missing')",
		"redevelop_town('b05', true, 'city')",
		"redevelop_town('b05', '一行目\\n二行目', 'city')",
	]:
		var invalid_doc: Dictionary = data.events[0].duplicate(true)
		invalid_doc.nodes[1]["lua"] = OPEN + "\n" + invalid
		_check(not flow.start(invalid_doc) and core.state_hash() == original_hash,
			"不正な変更を拒否し、同じ進行の開通や改名を残さない　" + invalid)
	var invalid_road: Dictionary = data.events[0].duplicate(true)
	invalid_road.nodes[1]["lua"] = "open_road('b01', 'missing')"
	_check(not flow.start(invalid_road) and core.state_hash() == original_hash,
		"不正な開通がある場合にも先の再開発を残さない")
	_check(Flow.evaluate_condition(REDEVELOP + "\nreturn true", {}) is String,
		"条件用のLuaから街を変更できない")
	_check(flow.start(data.events[0]) and flow.current().base == TOWN and core.bases[TOWN].name == NEW_NAME
		and Core.base_appearance(core.bases[TOWN]) == "city", "Lua変更で同じIDの街を改名し、市街の絵にする")
	var revised: Dictionary = core.bases[TOWN].duplicate(true)
	revised["name"] = original.name
	revised.erase("map_appearance")
	_check(revised == original, "持ち主、戦闘地図、種類、座標、収入などを保つ")
	_check(core.can_attack(["p01"], TOWN).is_empty() and core.roads[FROM].count(TOWN) == 1
		and core.roads[TOWN].count(FROM) == 1, "開通した道は元のIDのまま双方向に出撃できる")
	_check(flow.start(data.events[0]) and core.roads[FROM].count(TOWN) == 1, "同じ変更を適用しても道は増えない")
	_check(core.from_dict(legacy).is_empty() and core.bases[TOWN].name == original.name
		and Core.base_appearance(core.bases[TOWN]) == "town", "再開発前の保存には従来の名前と外観が出る")


# 作者の画面で見本を下見し、実際の初期データには何も書かない。
func _author(data: Dictionary) -> void:
	var before := JSON.stringify(data)
	var editor := EventEditor.new()
	editor.scenario = data
	root.add_child(editor)
	editor.select_node(0)
	await process_frame
	var script := editor.find_child("ScenarioEffectLua", true, false) as CodeEdit
	_check(script != null and REDEVELOP in script.text, "作者画面のLua変更で再開発を書ける")
	await _capture("town-redevelopment-author.png")
	editor._play(true)
	var preview := editor._preview
	_check(preview != null and preview.flow.current_id == "mission" and _contains_text(preview, NEW_NAME),
		"下見は新しい名前と外観を案内して旧IDの出撃場面へ進む")
	_check(JSON.stringify(data) == before, "下見は作品の名前、外観、道を書き換えない")
	editor.queue_free()
	await process_frame


# 通常の戦略画面で改名し、同じセーブと出撃の入口を使う。
func _play(data: Dictionary) -> void:
	var bridge := root.get_node("Bridge")
	var core = Strategy.make_core(data)
	core.new_game(599)
	core.turn_index = core.turn_order.find(core.player_faction())
	var original_stage := StrategyBattle.build_stage(core, core.make_attack(["p01"], TOWN), "attack")
	bridge.core = core
	bridge.settings["auto_battle_default"] = false
	change_scene_to_file("res://scenes/strategy.tscn")
	await scene_changed
	var game := current_scene
	game.on_map_click(game.base_pos(TOWN), MOUSE_BUTTON_LEFT)
	await process_frame
	await _capture("town-redevelopment-before.png")
	game._open_story("renewal")
	_check(_press(game._story_view, "戦略地図へ"), "再開発後に既存の出撃場面から戦略へ戻る")
	_check(game.core.story.get("base") == TOWN and NEW_NAME in game.hint.text
		and game.base_title.text == NEW_NAME and "外観：市街" in game.base_info.text,
		"右欄と出撃案内には改名した街と外観が表示される")
	var records: Array = game._roster_rows("all", -1, true)
	_check(records.any(func(row): return row.person.base == TOWN and row.cells[2] == NEW_NAME),
		"人材一覧は元の拠点IDを使って新しい街名を表示")
	await process_frame
	await _capture("town-redevelopment-after.png")
	var slot := 2000 + OS.get_process_id()
	while FileAccess.file_exists(bridge.save_path(slot)):
		slot += 1
	var save_path: String = bridge.save_path(slot)
	if _check(bridge.save_game(slot) and bridge.load_game(slot), "通常の戦略セーブ枠に保存して読み直せる"):
		game._after_load()
		game.on_map_click(game.base_pos(TOWN), MOUSE_BUTTON_LEFT)
		_check(game.core.bases[TOWN].name == NEW_NAME and Core.base_appearance(game.core.bases[TOWN]) == "city"
			and game.base_title.text == NEW_NAME and game.core.story.base == TOWN, "読み直しても街名・外観・待機中の目標が残る")
	if FileAccess.file_exists(save_path):
		DirAccess.remove_absolute(save_path)
	game.on_map_click(game.base_pos(FROM), MOUSE_BUTTON_LEFT)
	for index in game.person_list.item_count:
		if game.person_list.get_item_metadata(index) == "p01":
			game.person_list.select(index)
			game.person_list.multi_selected.emit(index, true)
			break
	game.buttons.attack.pressed.emit()
	game.on_map_click(game.base_pos(TOWN), MOUSE_BUTTON_LEFT)
	_check(game.dialog != null and _contains_text(game.dialog, NEW_NAME), "通常の出撃確認でも新しい街名を表示")
	if game.dialog != null and _press(game.dialog, "戦う（戦闘画面へ）"):
		await scene_changed
		_check(bridge.battle_request.attack.to == TOWN and bridge.battle_request.stage.map == original_stage.map
			and NEW_NAME in bridge.battle_request.stage.name and current_scene.sim != null,
			"戦闘画面は従来と同じ地図を新しい街名で開く")
	else:
		_check(false, "出撃確認から通常戦闘へ進める")
	bridge.core = null


# 指定した文言が画面のラベルに表示されているかを調べる。
func _contains_text(parent: Node, value: String) -> bool:
	for label: Label in parent.find_children("*", "Label", true, false):
		if value in label.text:
			return true
	return false


# 普段の画面と同じボタンの信号を使う。
func _press(parent: Node, caption: String) -> bool:
	if parent == null:
		return false
	for button: Button in parent.find_children("*", "Button", true, false):
		if button.text == caption:
			button.pressed.emit()
			return true
	return false


# 描画した画面を、必要な試験の実行時だけファイルへ出す。
func _capture(filename: String) -> void:
	var args := OS.get_cmdline_user_args()
	if DisplayServer.get_name() == "headless" or args.is_empty():
		return
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	_check(image.get_size() == Vector2i(1920, 1080) and image.save_png(args[0].path_join(filename)) == OK,
		"1920×1080の実画面を保存する")


# 既存作品のコピーで、再開発後も同じIDへ出撃する台本を作る。
func _fixture(source: String) -> Dictionary:
	var data: Dictionary = Loader.load_json("res://data/strategy/scenario.json")
	data.roads.append([FROM, TOWN])
	data["closed_roads"] = [[FROM, TOWN]]
	data["events"] = [{"id": "renewal", "start": "renew", "name": "鉄の町の再開発", "nodes": [
		{"id": "renew", "kind": "lua_effect", "lua": source, "next": "route"},
		{"id": "route", "kind": "lua_effect", "lua": OPEN, "next": "mission"},
		{"id": "mission", "kind": "battle", "base": TOWN, "win": "won", "lose": "lost",
			"text": "指定された街へ出撃してください。"},
		{"id": "won", "kind": "end", "text": "勝利"},
		{"id": "lost", "kind": "end", "text": "敗北"}]}]
	return data


# 失敗と成功を数える。
func _check(ok: bool, label: String) -> bool:
	if ok:
		_passed += 1
	else:
		_failed += 1
		print("NG ", label)
	return ok


# 試験を終了する。
func _finish() -> void:
	print("街の再開発　成功 %d、失敗 %d" % [_passed, _failed])
	quit(int(_failed > 0))
