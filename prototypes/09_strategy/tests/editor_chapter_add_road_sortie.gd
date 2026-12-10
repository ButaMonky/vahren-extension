# 章で初めてつないだ通常道を、戦略の地図・保存・通常出撃で確かめる。
extends SceneTree

const Data := preload("res://scripts/data_loader.gd")
const Strategy := preload("res://scripts/strategy/strategy_data.gd")
const Map := preload("res://scripts/battle_map.gd")
const SCENARIO := "res://data/strategy/bridge_repair.json"
const CHAPTER := "road_test"
const FROM := "depot"
const TO := "tower"
const BATTLEFIELD := "新道の灯台戦場"
const ROAD_COLOR := Color(0.86, 0.74, 0.5)

var passed := 0
var failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var rendered := DisplayServer.get_name() != "headless"
	if rendered:
		root.mode = Window.MODE_WINDOWED
		root.borderless = true
		root.size = Vector2i(1920, 1080)
	var id := Time.get_ticks_usec()
	var path := "user://chapter-add-road-%d.json" % id
	var file := FileAccess.open(path, FileAccess.WRITE)
	if _check(file != null, "新道の行き先に固有の戦場を作る"):
		var map: Dictionary = Map.blank_dict(40, 30)
		map.name = BATTLEFIELD
		file.store_string(JSON.stringify(map))
		file.close()
		await _play(path, 100000 + int(id % 1000000000), rendered)
		DirAccess.remove_absolute(path)
	var bridge := root.get_node("Bridge")
	bridge.core = null
	bridge.battle_request = {}
	print("章で新しい道から通常出撃：成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed > 0))


func _play(path: String, slot: int, rendered: bool) -> void:
	var scenario: Dictionary = Data.load_json(SCENARIO)
	scenario.events = [_chapter()]
	scenario.intro_events = {"ferrymen": CHAPTER}
	for faction: Dictionary in scenario.factions:
		faction.player = faction.id == "ferrymen"
	for person: Dictionary in scenario.persons:
		if person.id == "mio":
			person.base = FROM
	for site: Dictionary in scenario.bases:
		if site.id == TO:
			site.maps = {"default": path}
	var core = Strategy.make_core(scenario)
	core.new_game(695)
	core.weather["center"] = "clear"
	var bridge := root.get_node("Bridge")
	bridge.core = core
	bridge.battle_request = {}
	bridge.battle_result = {}
	change_scene_to_file("res://scenes/strategy.tscn")
	await scene_changed
	var game := current_scene
	game.set_process(false)
	_check(not core.is_road_active(FROM, TO) and not core.is_road_active(TO, FROM)
		and not core.can_attack(["mio"], TO).is_empty(),
		"初期は倉から灯台へ直接出撃できない")
	var before: Image
	if rendered:
		await RenderingServer.frame_post_draw
		before = root.get_texture().get_image()

	game._open_story(CHAPTER)
	var story: Node = game._story_view
	if not _check(story != null and story.flow.problem.is_empty() and story.flow.current_id == "linked",
			"章で道を新設し、同じ章のLuaが往復の開通を読む"):
		return
	if not _check(_press(story, "閉じる"), "章を閉じて戦略地図へ戻る"):
		return
	await process_frame
	_check(core.is_road_active(FROM, TO) and core.is_road_active(TO, FROM) and core.can_attack(["mio"], TO).is_empty(),
		"新道は双方向に通れ、港を経ずに灯台が通常の出撃候補になる")
	if rendered:
		await RenderingServer.frame_post_draw
		var after := root.get_texture().get_image()
		_check(_line_pixels(game, before, after) >= 2, "地図の画素に新しい通常道の線が描かれる")
		var args := OS.get_cmdline_user_args()
		if not args.is_empty():
			_check(after.get_size() == Vector2i(1920, 1080) and after.save_png(args[0]) == OK,
				"新しい道が出た戦略地図を1920×1080で撮る")

	var save_path: String = bridge.save_path(slot)
	if not _check(not FileAccess.file_exists(save_path) and bridge.save_game(slot), "開通後を戦略セーブに保存する"):
		return
	game._load_slot(slot)
	DirAccess.remove_absolute(save_path)
	if not _check(game.core != core and game.core.is_road_active(FROM, TO) and game.core.is_road_active(TO, FROM),
			"通常のロードで新道が両方向とも残る"):
		return

	game.on_map_click(game.base_pos(FROM), MOUSE_BUTTON_LEFT)
	for i in game.person_list.item_count:
		if game.person_list.get_item_metadata(i) == "mio":
			game.person_list.select(i)
			break
	game._on_button("attack")
	if not _check(game.mode == "attack" and TO in game._targets(), "倉のミオを選び、通常の出撃操作で灯台を選べる"):
		return
	game.on_map_click(game.base_pos(TO), MOUSE_BUTTON_LEFT)
	if not _check(game.dialog != null and _press(game.dialog, "戦う（戦闘画面へ）"),
			"地図から出撃確認を開き、実際に戦うボタンを押す"):
		return
	await scene_changed
	var battle := current_scene
	battle.set_process(false)
	_check(battle.scene_file_path == "res://scenes/main.tscn" and battle.sim.map.name == BATTLEFIELD
		and bridge.battle_request.attack.from == FROM and bridge.battle_request.attack.to == TO,
		"新道を通った部隊が、指定した灯台の戦場に出撃する")


func _chapter() -> Dictionary:
	return {"id": CHAPTER, "name": "倉から灯台に通じる道", "start": "build", "nodes": [
		{"id": "build", "kind": "lua_effect", "lua": 'add_road("depot", "tower")', "next": "inspect"},
		{"id": "inspect", "kind": "branch",
			"lua": 'return road_is_open("depot", "tower") and road_is_open("tower", "depot")',
			"yes": "linked", "no": "missing"},
		{"id": "linked", "kind": "end", "text": "港の倉から北岬の灯台まで、新しい道が通じた。"},
		{"id": "missing", "kind": "end", "text": "道がつながらなかった。"},
	]}


func _line_pixels(game: Node, before: Image, after: Image) -> int:
	var matches := 0
	var transform: Transform2D = game.overlay.get_global_transform_with_canvas()
	for weight: float in [0.25, 0.50, 0.75]:
		var sample := Vector2i((transform * game.base_pos(FROM).lerp(game.base_pos(TO), weight)).round())
		var new_line := false
		for y in range(-1, 2):
			for x in range(-1, 2):
				var point := sample + Vector2i(x, y)
				if _road_color(after.get_pixelv(point)) and not _road_color(before.get_pixelv(point)):
					new_line = true
		matches += int(new_line)
	return matches


func _road_color(pixel: Color) -> bool:
	return absf(pixel.r - ROAD_COLOR.r) < 0.04 and absf(pixel.g - ROAD_COLOR.g) < 0.04 \
		and absf(pixel.b - ROAD_COLOR.b) < 0.04


func _press(node: Node, caption: String) -> bool:
	for button: Button in node.find_children("*", "Button", true, false):
		if button.text == caption and not button.disabled:
			button.pressed.emit()
			return true
	return false


func _check(ok: bool, caption: String) -> bool:
	if ok:
		passed += 1
	else:
		failed += 1
		print("NG ", caption)
	return ok
