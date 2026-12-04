# 勢力の指揮交代と、指定した拠点・人材の移管を確認する。
extends SceneTree

const Loader := preload("res://scripts/data_loader.gd")
const Strategy := preload("res://scripts/strategy/strategy_data.gd")
const Flow := preload("res://scripts/strategy/scenario_event.gd")
const EventEditor := preload("res://scripts/strategy/scenario_event_editor.gd")
const Authoring := preload("res://scripts/strategy/scenario_authoring.gd")

const WATCH := "shore_watch"
const ORDER := "sill_order"
const TOWER := "signal_post"
const RETAIN := "salt_store"
const SET_LEADER := "set_faction_leader('shore_watch', 'haku')"
const MOVE_BASE := "transfer_base('signal_post', 'shore_watch', 'sill_order')"
const MOVE_REN := "transfer_person('ren', 'shore_watch', 'sill_order')"
const OPEN := "open_road('b01', 'signal_post')"
var _passed := 0
var _failed := 0


# オートロードの準備後に試験する。
func _initialize() -> void:
	_run.call_deferred()


# 見本を用いて台本、作者画面、通常プレイを確認する。
func _run() -> void:
	if DisplayServer.get_name() != "headless":
		root.mode = Window.MODE_WINDOWED
		root.borderless = true
		root.size = Vector2i(1920, 1080)
	var sample := _fixture()
	_check(Authoring.validate(sample).is_empty(), "試験の作品を通常の作品として読み込める　" + Authoring.validate(sample))
	_test_changes(sample)
	if _failed == 0:
		await _test_author(sample)
		await _test_game(sample)
	print("勢力の引き継ぎ　成功 %d、失敗 %d" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)


# #641・#642 の氏名と役割を、既存の地図上で使う試験用作品を組み立てる。
func _fixture() -> Dictionary:
	var sample: Dictionary = Loader.load_json("res://data/strategy/scenario.json")
	var roster: Dictionary = Loader.load_json("res://data/strategy/fixtures/returning_tide_roster.json")
	for faction: Dictionary in sample.factions:
		faction["player"] = faction.id == "red"
		match faction.id:
			"red":
				faction.id = WATCH
				faction.name = "潮見の番衆"
				faction.capital = RETAIN
				faction["leader_person"] = "osagi"
			"green":
				faction.id = ORDER
				faction.name = "潮門衆"
	for base: Dictionary in sample.bases:
		if base.owner == "red":
			base.owner = WATCH
		elif base.owner == "green":
			base.owner = ORDER
		match base.id:
			"b05":
				base.id = TOWER
				base.name = "潮汐の合図塔"
			"b04":
				base.id = RETAIN
				base.name = "塩蔵"
	for pair: Array in sample.roads:
		for i in pair.size():
			pair[i] = { "b05": TOWER, "b04": RETAIN }.get(pair[i], pair[i])
	sample.roads.append(["b01", TOWER])
	sample["closed_roads"] = [["b01", TOWER]]
	sample.persons = sample.persons.filter(func(person): return person.faction not in ["red", "green"])
	sample["unit_defs"] = roster.unit_defs
	sample["battle_skills"] = roster.battle_skills
	for person: Dictionary in roster.persons:
		if person.id in ["osagi", "ren", "haku", "razu"]:
			var copy := person.duplicate(true)
			copy["base"] = TOWER if person.id == "ren" else ("b07" if person.id == "razu" else RETAIN)
			sample.persons.append(copy)
	sample["events"] = [{"id": "watch_takeover", "name": "番衆の引き継ぎ", "start": "command", "nodes": [
		{"id": "command", "kind": "lua_effect", "lua": SET_LEADER, "next": "transfer"},
		{"id": "transfer", "kind": "lua_effect", "lua": "%s\n%s\n%s" % [MOVE_BASE, MOVE_REN, OPEN], "next": "mission"},
		{"id": "mission", "kind": "battle", "base": TOWER, "text": "合図塔の状況を確かめよう。", "win": "finish", "lose": "finish"},
		{"id": "finish", "kind": "end", "text": "引き継ぎが終わった。"}]}]
	return sample


# 誤った組み合わせは、指揮、所属、道のいずれにも変更を残さない。
func _test_changes(sample: Dictionary) -> void:
	var core = Strategy.make_core(sample)
	core.new_game(600)
	var flow := Flow.new()
	flow.apply_world_changes = core.apply_world_changes
	var before: String = core.state_hash()
	var invalid := [
		"transfer_base('missing', 'shore_watch', 'sill_order')",
		"transfer_base('signal_post', 'blue', 'sill_order')",
		"transfer_person('ren', 'shore_watch', 'missing')",
		"transfer_person('ren', 'shore_watch', true)",
		"set_faction_leader('shore_watch', 'razu')",
		"transfer_person('haku', 'shore_watch', 'sill_order')",
		"open_road('b01', 'missing')",
	]
	for line: String in invalid:
		core.new_game(600)
		var attempt: Dictionary = sample.events[0].duplicate(true)
		attempt.nodes[1].lua += "\n" + line
		_check(not flow.start(attempt) and core.state_hash() == before, "誤った指定で全変更を取り消す　" + line)
	_check(Flow.evaluate_condition(SET_LEADER + "\nreturn true", {}) is String, "Lua条件から指揮を変更できない")
	core.new_game(600)
	var ren: Dictionary = core.persons.ren.duplicate(true)
	var tower: Dictionary = core.bases[TOWER].duplicate(true)
	var osagi: Dictionary = core.persons.osagi.duplicate(true)
	var retained: Dictionary = core.bases[RETAIN].duplicate(true)
	ren.faction = ORDER
	tower.owner = ORDER
	if not _check(flow.start(sample.events[0]), "指揮・拠点・人材と開通をまとめて指示できる"):
		print(flow.problem)
		return
	_check(core.faction(WATCH).leader_person == "haku" and core.player_faction() == WATCH,
		"番衆の指揮だけを変え、プレイヤーの所属を保つ")
	_check(core.persons.ren == ren and core.bases[TOWER] == tower, "指定した塔とレンのみ、部隊・所在・IDを保って移す")
	_check(core.persons.osagi == osagi and core.bases[RETAIN] == retained and core.bases.b01.owner == "blue",
		"オサギ、塩蔵、指定外の領地を残す")
	_check(TOWER in core.roads.b01 and core.persons_in(TOWER, ORDER).map(func(p): return p.id) == ["ren"]
		and core.persons_in(TOWER, WATCH).is_empty(), "新しい道と所属を出撃候補に反映する")
	var attack: Dictionary = core.make_attack(["haku"], TOWER)
	_check(attack.defender == ORDER and attack.defenders == ["ren"], "戦略の出撃は移管後の守備隊を参照する")
	var after: String = core.state_hash()
	_check(flow.start(sample.events[0]) and core.state_hash() == after, "同じ引き継ぎを再実行しても変化しない")
	var other = Strategy.make_core(sample)
	other.new_game(600)
	other.bases[TOWER].owner = "blue"
	var conquered: String = other.state_hash()
	flow.apply_world_changes = other.apply_world_changes
	_check(not flow.start(sample.events[0]) and other.state_hash() == conquered, "すでに別勢力が手に入れた塔を上書きしない")
	# 補充や内政を候補から外し、移管先のAIが新しい塔からレンを出すところを確認する。
	core.faction(ORDER).money = 0
	for id: String in core.faction_bases(ORDER):
		core.roads[id] = []
	core.roads[TOWER] = ["b01"]
	for person: Dictionary in core.persons_in("b01", "blue"):
		person.faction = ""
	var command: Dictionary = core.cpu_next(ORDER)
	_check(command.get("type") == "attack" and command.get("persons") == ["ren"] and command.get("to") == "b01",
		"潮門衆のAIは新しい塔からレンの隊を出撃させる")
	_test_last_base(sample)


# 最後の拠点を移しても、指定していない人材の所属と部隊はそのまま残る。
func _test_last_base(sample: Dictionary) -> void:
	var core = Strategy.make_core(sample)
	core.new_game(600)
	var transfers: Array = []
	for id: String in core.faction_bases(WATCH):
		transfers.append(["base", id, WATCH, ORDER])
	var before: Dictionary = core.persons.osagi.duplicate(true)
	_check(core.apply_world_changes({"faction_changes": transfers}).is_empty()
		and not core.faction(WATCH).alive and core.game_over == "lose"
		and core.player_faction() == WATCH and core.persons.osagi == before,
		"最後の拠点を失った元の勢力は敗北し、指定外の部隊は移管されない")
	core.faction(WATCH).money = 1000
	_check(core.cpu_next(WATCH).type == "end", "操作が残っていても拠点を失った勢力はAIの番を終える")


# 作者の下見で内容を確認し、作品に書き戻さない。
func _test_author(sample: Dictionary) -> void:
	var original := JSON.stringify(sample)
	var editor := EventEditor.new()
	editor.scenario = sample
	root.add_child(editor)
	editor.select_node(0)
	await process_frame
	editor._play(true)
	var preview := editor._preview
	_check(preview != null and preview.flow.current_id == "mission" and _contains_text(preview, "引き上げ役のハク")
		and _contains_text(preview, "潮汐の合図塔") and _contains_text(preview, "副番のレン"), "作者の下見で三つの指定対象を表示する")
	_check(JSON.stringify(sample) == original, "下見で作品の勢力や所属を書き換えない")
	await process_frame
	await process_frame
	var within_view := true
	for button: Button in preview.find_children("*", "Button", true, false):
		within_view = within_view and root.get_visible_rect().encloses(button.get_global_rect())
	_check(within_view, "下見の変更一覧と戦闘結果の全ボタンが画面内に収まる")
	await _capture("faction-takeover-preview.png")
	editor.queue_free()
	await process_frame


# 元の勢力で遊んだまま、戦略画面、通常セーブ、出撃確認を通る。
func _test_game(sample: Dictionary) -> void:
	var bridge := root.get_node("Bridge")
	var core = Strategy.make_core(sample)
	core.new_game(600)
	core.turn_index = core.turn_order.find(WATCH)
	bridge.core = core
	change_scene_to_file("res://scenes/strategy.tscn")
	await scene_changed
	var game := current_scene
	game.on_map_click(game.base_pos(TOWER), MOUSE_BUTTON_LEFT)
	await process_frame
	await _capture("faction-takeover-before.png")
	game._open_story("watch_takeover")
	_check(_press(game._story_view, "戦略地図へ"), "台本から戦略地図へ戻る")
	_check("指揮 引き上げ役のハク" in game.top_label.text and "潮門衆" in game.base_info.text,
		"元のプレイヤー勢力の新しい指揮役と塔の持ち主が画面に出る")
	var roster: Array = game._roster_rows("all", -1, true)
	_check(roster.any(func(row): return row.person.id == "ren" and row.cells[1] == "潮門衆"),
		"人材一覧はレンの新しい所属を表示する")
	await process_frame
	await _capture("faction-takeover-after.png")
	var slot := 2000 + OS.get_process_id()
	while FileAccess.file_exists(bridge.save_path(slot)):
		slot += 1
	var path: String = bridge.save_path(slot)
	if _check(bridge.save_game(slot), "通常の戦略セーブを作る") and _check(bridge.load_game(slot), "通常の戦略セーブを読み直せる　" + bridge.load_problem):
		game._after_load()
		_check(game.core.faction(WATCH).leader_person == "haku" and game.core.bases[TOWER].owner == ORDER
			and game.core.persons.ren.faction == ORDER and game.core.story.base == TOWER,
			"読み直しても指揮・所有・所属と待機中の戦闘が残る")
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(path)
	game.on_map_click(game.base_pos(RETAIN), MOUSE_BUTTON_LEFT)
	for i in game.person_list.item_count:
		if game.person_list.get_item_metadata(i) == "haku":
			game.person_list.select(i)
			game.person_list.multi_selected.emit(i, true)
			break
	game.buttons.attack.pressed.emit()
	game.on_map_click(game.base_pos(TOWER), MOUSE_BUTTON_LEFT)
	_check(game.dialog != null and _contains_text(game.dialog, "守り：潮門衆") and _contains_text(game.dialog, "副番のレン"),
		"通常の出撃確認では、潮門衆のレンが守備側に入る")
	bridge.core = null


# 通常のプレイで使う画面上のボタンを押す。
func _press(parent: Node, caption: String) -> bool:
	if parent == null:
		return false
	for button: Button in parent.find_children("*", "Button", true, false):
		if button.text == caption:
			button.pressed.emit()
			return true
	return false


# 表示中の文言を探す。
func _contains_text(parent: Node, value: String) -> bool:
	for label: Label in parent.find_children("*", "Label", true, false):
		if value in label.text:
			return true
	return false


# 実際に描画された画面を保存する。
func _capture(filename: String) -> void:
	var args := OS.get_cmdline_user_args()
	if DisplayServer.get_name() == "headless" or args.is_empty():
		return
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	_check(image.get_size() == Vector2i(1920, 1080) and image.save_png(args[0].path_join(filename)) == OK,
		"1920×1080の画面を保存する")


# 失敗を表示して集計する。
func _check(ok: bool, detail: String) -> bool:
	if ok:
		_passed += 1
	else:
		_failed += 1
		print("NG ", detail)
	return ok
