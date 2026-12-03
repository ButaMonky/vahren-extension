# 桜屋敷の組み物を回して置き、開き直した地図の通行を確認する。
extends "res://tests/editor_split_overlays.gd"

const MAP_PATH := "res://data/maps/sakura_estate.json"
const ROOM := "sakura_estate_room"
const PARTS := ["sakura_estate_foundation", "sakura_estate_roof"]
const CASES := [
	["0度", [], Vector2i(4, 3)],
	["90度", [KEY_R], Vector2i(3, 4)],
	["180度", [KEY_R, KEY_R], Vector2i(4, 3)],
	["270度", [KEY_R, KEY_R, KEY_R], Vector2i(3, 4)],
	["左右反転", [KEY_F], Vector2i(4, 3)],
	["上下反転", [KEY_V], Vector2i(4, 3)],
	["90度から左右反転", [KEY_R, KEY_F], Vector2i(3, 4)],
	["90度から上下反転", [KEY_R, KEY_V], Vector2i(3, 4)],
]


func _initialize() -> void:
	await launch()
	if ed.open_tab(MAP_PATH) < 0:
		check("桜屋敷を開く", false)
		await finish("組み物の回転と占有")
		return
	ed.set_mode("object")
	ed._height_ui.select_tool("object_prefab")
	await settle()
	var tool = ed.tools[ed._tool_numbers.tool_object]
	var target := _empty_square()
	check("桜屋敷に既存物のない空き地を見つける", target.x >= 0)
	if target.x < 0:
		await finish("組み物の回転と占有")
		return
	for index in CASES.size():
		await _verify_case(tool, target, index)
	await finish("組み物の回転と占有")


func _verify_case(tool, target: Vector2i, index: int) -> void:
	var list := ed.find_child("PrefabList", true, false) as ItemList
	var room := -1
	if list != null:
		for row in list.item_count:
			if list.get_item_metadata(row) == ROOM:
				room = row
				break
	check("座敷を一覧から選べる", room >= 0)
	if room < 0:
		return
	var entry: Array = CASES[index]
	var title: String = entry[0]
	var expected := Rect2i(target, entry[2])
	list.select(room)
	list.item_selected.emit(room)
	for code: Key in entry[1]:
		await key(code)
	check(title + "・キー操作で下見の幅と奥行きを変える", tool.prefab.clip.size == expected.size)
	for view: String in ["top", "iso"]:
		ed.set_view_mode(view)
		ed.look_at_cell(Vector2(target) + Vector2.ONE * 0.5)
		await settle()
		await motion(pos_at(target), root.get_mouse_position())
		var preview: Array = tool.prefab.placed_objects(ed, target)
		check(title + "・" + view + "の下見の土台と屋根が同じ足元",
			_same_footprints(ed.map, preview, expected))
	var count: int = ed.map.objects.size()
	await tap(pos_at(target))
	await settle()
	check(title + "・配置後も土台と屋根が下見どおりの足元",
		_same_footprints(ed.map, ed.map.objects.slice(count), expected))
	check(title + "・配置直後に塞がるマスと空くマス", _passage_matches(ed.map, expected))
	var path := temp_dir.path_join("room_%d.json" % index)
	check(title + "・現在の地図形式で書き出す", ed._export_map(path))
	var raw: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
	var reopened = ed.BattleMap.new()
	reopened.setup(raw, ed.map.common_terrain_defs, ed.map.rules, ed.map.object_defs)
	check(title + "・書き出しの再読込後も足元と通行が一致",
		_same_footprints(reopened, reopened.objects.slice(count), expected)
		and _passage_matches(reopened, expected))
	ed.undo()


func _empty_square() -> Vector2i:
	var occupied := {}
	for ob: Dictionary in ed.map.objects:
		for cell: Vector2i in ed.map.object_cells(ob):
			occupied[cell] = true
	for y in range(12, 28):
		for x in range(12, 36):
			var origin := Vector2i(x, y)
			var suitable := true
			for dy in 4:
				for dx in 4:
					var cell := origin + Vector2i(dx, dy)
					if occupied.has(cell) or ed.map.blocked[ed.map.idx(cell)] != 0 or ed.map.is_void(cell):
						suitable = false
			if suitable:
				return origin
	return Vector2i(-1, -1)


func _same_footprints(map, objects: Array, expected: Rect2i) -> bool:
	if objects.size() != PARTS.size():
		return false
	for index in PARTS.size():
		var part: Dictionary = objects[index]
		var cells: Array[Vector2i] = map.object_cells(part)
		if part.id != PARTS[index] or cells.size() != expected.get_area() or not cells.all(expected.has_point):
			return false
	return true


func _passage_matches(map, expected: Rect2i) -> bool:
	for y in 4:
		for x in 4:
			var cell := expected.position + Vector2i(x, y)
			if (map.blocked[map.idx(cell)] != 0) != expected.has_point(cell):
				return false
	return true
