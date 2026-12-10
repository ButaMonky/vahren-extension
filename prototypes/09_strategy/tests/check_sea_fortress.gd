# 隠れた城の公開、進軍経路、保存と通常の攻城を確認する。
extends SceneTree

const Data := preload("res://scripts/strategy/strategy_data.gd")
const Flow := preload("res://scripts/strategy/scenario_event.gd")
const Loader := preload("res://scripts/data_loader.gd")
const Authoring := preload("res://scripts/strategy/scenario_authoring.gd")
const MapEditor := preload("res://scripts/strategy/strategy_map_editor.gd")
const EventEditor := preload("res://scripts/strategy/scenario_event_editor.gd")
const CastleCore := preload("res://scripts/strategy/core.gd")
const KEEP := "tide_keep"
const WEST := "west_slip"
const EAST := "east_slip"
const SHOAL := "shoal_mooring"
const SIEGE := "maps/siege_tide_keep.json"
const RAISE := "reveal_fortress('tide_keep', 'west_slip')"
const MOVE_RAZU := "move_person('razu', 'shoal_mooring', 'tide_keep')"
const MOVE_MURO := "move_person('muro', 'shoal_mooring', 'tide_keep')"

var _passed := 0
var _failed := 0


# オートロードが整ってから試験を始める。
func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if DisplayServer.get_name() != "headless":
		root.mode = Window.MODE_WINDOWED
		root.borderless = true
		root.size = Vector2i(1920, 1080)
	var fixture := _fixture()
	var problem := Authoring.validate(fixture)
	_check(problem.is_empty(), "独立した試験作品の形式と参照を検査する　" + problem)
	_validation(fixture)
	if _failed == 0:
		await _author(fixture)
		await _play(fixture)
	print("海上の城　成功 %d、失敗 %d" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)


# 出現前後、誤った経路・戦場指定、同じ変更の再適用を検査する。
func _validation(fixture: Dictionary) -> void:
	var core = Data.make_core(fixture)
	core.new_game(601)
	_check(KEEP not in core.roads[WEST] and KEEP not in core.faction_bases("red"), "公開前は道路と勢力の領地から城を除く")
	var flow := Flow.new()
	flow.apply_world_changes = core.apply_world_changes
	_check(flow.start(fixture.events[0]) and flow.current_id == "arrival" and not core.is_base_visible(KEEP),
		"本番と同じ台本では、演出の開始で城が公開されない")
	var original: String = core.state_hash()
	for invalid: String in [
		"reveal_fortress('tide_keep', 'missing')",
		"reveal_fortress('b04', 'west_slip')",
		"reveal_fortress('tide_keep', 'east_slip')",
		"move_person('muro', 'b04', 'tide_keep')",
		"move_person('missing', 'shoal_mooring', 'tide_keep')",
	]:
		var broken: Dictionary = fixture.events[0].duplicate(true)
		broken.nodes[1].lua += "\n" + invalid
		_check(flow.start(broken) and not flow.next() and core.state_hash() == original,
			"誤った公開・配置指定を一括で退ける　" + invalid)
	var base: Dictionary = core.bases[KEEP]
	base.maps.default = "maps/not_found.json"
	var before_invalid_map: String = core.state_hash()
	_check(flow.start(fixture.events[0]) and not flow.next() and core.state_hash() == before_invalid_map
		and "戦場" in flow.problem, "存在しない戦場は公開も守備隊配置も取り消す")
	base.maps.default = SIEGE
	_check(core.apply_world_changes({"fortress_changes": [["move", "razu", SHOAL, KEEP]]}) != ""
		and core.state_hash() == original, "公開前の城へ守備隊だけを配置できない")
	var razu: Dictionary = core.persons.razu.duplicate(true)
	razu.base = KEEP
	_check(flow.start(fixture.events[0]) and flow.next(), "演出の後にLuaで公開できる")
	_check(core.persons.razu == razu and core.persons_in(KEEP, "red").size() == 2,
		"ラズとムロは同じ所属・兵で城へ移る")
	_check(KEEP in core.roads[WEST] and KEEP not in core.roads[EAST] and WEST not in core.roads[KEEP],
		"選んだ側からだけ城への道を通れる")
	var revealed: String = core.state_hash()
	_check(flow.start(fixture.events[0]) and flow.next() and core.state_hash() == revealed,
		"同じ公開をやり直しても、経路や部隊が重複しない")
	var alternate := fixture.duplicate(true)
	alternate.events[0].nodes[1].lua = String(alternate.events[0].nodes[1].lua).replace(WEST, EAST)
	var east_core = Data.make_core(alternate)
	east_core.new_game(601)
	flow.apply_world_changes = east_core.apply_world_changes
	_check(flow.start(alternate.events[0]) and flow.next() and KEEP in east_core.roads[EAST]
		and KEEP not in east_core.roads[WEST] and EAST not in east_core.roads[KEEP],
		"東の回は東からだけ公開し、西と逆方向を通さない")


# 通常の戦略・戦闘を使い、出現前だけ見えない独立した城を置く。
func _fixture() -> Dictionary:
	var fixture: Dictionary = Loader.load_json("res://data/strategy/scenario.json")
	var template: Dictionary = fixture.bases[0]
	for base: Dictionary in [
		{"id": WEST, "name": "水門台", "owner": "blue", "x": 1030.0, "y": 500.0},
		{"id": EAST, "name": "山明かり台", "owner": "blue", "x": 1320.0, "y": 418.0},
		{"id": SHOAL, "name": "浅瀬の係留所", "owner": "red", "x": 1240.0, "y": 640.0},
		{"id": KEEP, "name": "返し潮の灯台城", "owner": "red", "x": 1180.0, "y": 515.0,
			"kind": "castle", "hidden_until_revealed": true, "maps": {"default": SIEGE}},
	]:
		fixture.bases.append(base.merged(template))
	for approach: String in [WEST, EAST]:
		fixture.roads.append([approach, KEEP])
	fixture.persons[0].base = WEST
	for id: String in ["razu", "muro"]:
		var person: Dictionary = fixture.persons[0].duplicate(true)
		person.merge({"id": id, "name": "狭潮のラズ" if id == "razu" else "門守のムロ",
			"base": SHOAL, "faction": "red"}, true)
		fixture.persons.append(person)
	var existing_shot: Dictionary = Loader.load_json("res://data/strategy/watergate_night.json")
	var shot: Dictionary = existing_shot.nodes[0].shot.duplicate(true)
	for track: Dictionary in shot.tracks:
		if track.kind == "caption":
			track.properties.text = "水面が揺れ、灯台城が姿を現す。"
	fixture["events"] = [{"id": "raise_keep", "name": "灯台城の浮上", "start": "arrival", "nodes": [
		{"id": "arrival", "kind": "shot", "shot": shot, "next": "raise"},
		{"id": "raise", "kind": "lua_effect", "lua": "%s\n%s\n%s" % [RAISE, MOVE_RAZU, MOVE_MURO], "next": "siege"},
		{"id": "siege", "kind": "battle", "base": KEEP, "text": "浮上した城へ出撃しよう。", "win": "end", "lose": "end"},
		{"id": "end", "kind": "end", "text": "ここまで確認しました。"}]}]
	return fixture


# 地図編集で非公開を設定し、作品保存と台本の下見で確かめる。
func _author(fixture: Dictionary) -> void:
	var map_editor := MapEditor.new()
	map_editor.initial_data = fixture.duplicate(true)
	root.add_child(map_editor)
	await process_frame
	map_editor.map_pressed(KEEP, Vector2(1180, 515))
	await process_frame
	var hidden := map_editor.find_child("StrategyHiddenFortress", true, false) as CheckBox
	if _check(hidden != null and hidden.button_pressed, "地図編集は城の初期非公開を表示する"):
		hidden.button_pressed = false
		_check(not map_editor.doc.get_base(KEEP).has(CastleCore.HIDDEN_FORTRESS), "地図編集で非公開を解除できる")
		hidden.button_pressed = true
		_check(map_editor.doc.get_base(KEEP).get(CastleCore.HIDDEN_FORTRESS, false), "地図編集で非公開を指定できる")
	var path := "user://sea-fortress-author-%d.json" % OS.get_process_id()
	var reopened := Authoring.new()
	var saved := map_editor.doc.save(path)
	var opened := reopened.open(path) if saved == OK else saved
	_check(saved == OK and opened == OK and reopened.get_base(KEEP).get(CastleCore.HIDDEN_FORTRESS, false),
		"作品の通常の保存と読込で非公開の指定が残る　" + map_editor.doc.problem + reopened.problem)
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(path)
	map_editor.queue_free()
	await process_frame

	var author := EventEditor.new()
	author.scenario = fixture.duplicate(true)
	root.add_child(author)
	author.select_node(0)
	await process_frame
	# 演出を選ぶと旧レイヤー順が更新されるため、下見の直前を比較元にする。
	var before_preview := author.scenario.duplicate(true)
	author._play(true)
	var preview := author._preview
	_check(preview != null and preview.flow.current_id == "arrival", "作者の下見は城を公開する前に演出を開く")
	if preview != null:
		_check(_press(preview, "次へ") and preview.flow.current_id == "siege"
			and _contains_text(preview, "城の公開の下見") and _contains_text(preview, "門守のムロ"),
			"演出をスキップしても公開予定と守備隊配置を確認できる")
	_check(author.scenario == before_preview and author.scenario.bases == fixture.bases
		and author.scenario.persons == fixture.persons, "下見を進めても作品の拠点と人材はそのまま")
	author.queue_free()
	await process_frame


# 通常プレイで演出を流し、公開済みの城へ既存の戦闘入口から攻め込む。
func _play(fixture: Dictionary) -> void:
	var bridge := root.get_node("Bridge")
	var core = Data.make_core(fixture)
	core.new_game(601)
	core.turn_index = core.turn_order.find(core.player_faction())
	bridge.core = core
	bridge.settings["auto_battle_default"] = false
	change_scene_to_file("res://scenes/strategy.tscn")
	await scene_changed
	var game := current_scene
	game.on_map_click(game.base_pos(WEST), MOUSE_BUTTON_LEFT)
	game.on_map_click(game.base_pos(KEEP), MOUSE_BUTTON_LEFT)
	_check(game.selected_base == WEST and game.core.can_attack(["p01"], KEEP) != ""
		and [WEST, KEEP] not in game.core.active_road_pairs, "出現前の城を選べず、道も出撃先も現れない")
	await process_frame
	await _capture("sea-fortress-before.png")
	var slot := 2200 + OS.get_process_id()
	while FileAccess.file_exists(bridge.save_path(slot)):
		slot += 1
	var path: String = bridge.save_path(slot)
	if _check(bridge.save_game(slot) and bridge.load_game(slot), "公開前の通常セーブを作って読み直す"):
		game._after_load()
		_check(not game.core.is_base_visible(KEEP) and KEEP not in game.core.roads[WEST], "公開前の状態で再開する")

	game._open_story("raise_keep")
	var live = game._story_view
	_check(live != null and live.flow.current_id == "arrival" and not game.core.is_base_visible(KEEP),
		"通常プレイで水門の演出が始まっても、城と道はまだ現れない")
	await create_timer(0.5).timeout
	if live != null:
		_check(live.flow.current_id == "arrival" and not game.core.is_base_visible(KEEP),
			"演出の途中に城の状態を先に変更しない")
	await _capture("sea-fortress-arrival.png")
	var deadline := Time.get_ticks_msec() + 6200
	while live != null and live.flow.current_id == "arrival" and Time.get_ticks_msec() < deadline:
		await process_frame
	if _check(live != null and live.flow.current_id == "siege" and game.core.is_base_visible(KEEP),
			"演出の自動終了のあとだけ城が現れて出撃を待つ"):
		_check(_press(live, "戦略地図へ") and game.core.story.base == KEEP,
			"台本で公開した城を通常の戦略から攻められる")
		game.on_map_click(game.base_pos(KEEP), MOUSE_BUTTON_LEFT)
		_check(game.selected_base == KEEP and "灯台城" in game.base_title.text
			and game.core.active_road_pairs.has([WEST, KEEP]) and not game.core.active_road_pairs.has([EAST, KEEP]),
			"城をクリックでき、選んだ進軍元からだけ接続を表示する")
		await process_frame
		await _capture("sea-fortress-after.png")
		if _check(bridge.save_game(slot) and bridge.load_game(slot), "公開後の通常セーブを作って読み直す"):
			game._after_load()
			_check(game.core.is_base_visible(KEEP) and game.core.fortress_approach(WEST, KEEP)
				and WEST not in game.core.roads[KEEP] and KEEP not in game.core.roads[EAST]
				and game.core.persons.muro.base == KEEP and game.core.story.base == KEEP,
				"再開後は選んだ道・配置・出撃待ちが残る")
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(path)
	game.on_map_click(game.base_pos(WEST), MOUSE_BUTTON_LEFT)
	for index in game.person_list.item_count:
		if game.person_list.get_item_metadata(index) == "p01":
			game.person_list.select(index)
			game.person_list.multi_selected.emit(index, true)
			break
	game.buttons.attack.pressed.emit()
	game.on_map_click(game.base_pos(KEEP), MOUSE_BUTTON_LEFT)
	if _check(game.dialog != null and _contains_text(game.dialog, "門守のムロ")
			and _press(game.dialog, "戦う（戦闘画面へ）"), "通常の出撃確認から城の戦闘へ入る"):
		await scene_changed
		var sim = current_scene.sim
		_check(bridge.battle_request.attack.to == KEEP and bridge.battle_request.attack.from == WEST
			and bridge.battle_request.stage.map == SIEGE and is_instance_valid(sim)
			and sim.structures.list.filter(func(row): return row.ob.id == "gate_wood").size() == 2,
			"通常の戦闘画面で灯台城の地図と二つの城門が読み込まれる")
	bridge.core = null


# 画面のボタンから操作する。
func _press(parent: Node, title: String) -> bool:
	for button: Button in parent.find_children("*", "Button", true, false):
		if button.text == title:
			button.pressed.emit()
			return true
	return false


# 表示しているラベルから戦略情報を探す。
func _contains_text(parent: Node, value: String) -> bool:
	return parent.find_children("*", "Label", true, false).any(func(label): return value in label.text)


# 描画された戦略地図と演出を試験の引数で指定された場所に書く。
func _capture(filename: String) -> void:
	var args := OS.get_cmdline_user_args()
	if DisplayServer.get_name() == "headless" or args.is_empty():
		return
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	_check(image.get_size() == Vector2i(1920, 1080) and image.save_png(args[0].path_join(filename)) == OK,
		"1920×1080の画面を保存する")


func _check(ok: bool, label: String) -> bool:
	if ok:
		_passed += 1
	else:
		_failed += 1
		print("NG ", label)
	return ok
