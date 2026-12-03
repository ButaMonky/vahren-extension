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
	_verify_asymmetric(tool, target)
	_verify_legacy_fixture()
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



# 非対称の足跡なら 180 度と単独の反転も、外接寸法だけでは合格しない。
func _verify_asymmetric(tool, target: Vector2i) -> void:
	var id := "prefab_test_asymmetric"
	ed.map.object_defs[id] = ed.map.object_defs[PARTS[0]].duplicate()
	var def: Dictionary = ed.map.object_defs[id]
	def.cells = [[0, 0], [1, 0], [2, 0], [0, 1]]
	def.anchor = [0.75, 0.5]
	tool.prefab.prefabs[id] = {"size": [3, 2], "objects": [{
		"id": id, "x": 0, "y": 0, "dx": 0.125, "dy": -0.25, "footprint": def.cells
	}]}
	var offsets := [
		[[0, 0], [1, 0], [2, 0], [0, 1]],
		[[0, 0], [1, 0], [1, 1], [1, 2]],
		[[2, 0], [0, 1], [1, 1], [2, 1]],
		[[0, 0], [0, 1], [0, 2], [1, 2]],
		[[0, 0], [1, 0], [2, 0], [2, 1]],
		[[0, 0], [0, 1], [1, 1], [2, 1]],
		[[0, 0], [1, 0], [0, 1], [0, 2]],
		[[1, 0], [1, 1], [0, 2], [1, 2]]
	]
	var anchors := [Vector2(0.875, 0.25), Vector2(1.75, 0.875), Vector2(2.125, 1.75),
		Vector2(0.25, 2.125), Vector2(2.125, 0.25), Vector2(0.875, 1.75),
		Vector2(0.25, 0.875), Vector2(1.75, 2.125)]
	var source_count: int = ed.map.objects.size()
	for index in CASES.size():
		tool.prefab.choose(id)
		for code: Key in CASES[index][1]:
			if code == KEY_R:
				tool.prefab.rotate()
			else:
				tool.prefab.flip(code == KEY_F, code == KEY_V)
		var ob: Dictionary = tool.prefab.placed_objects(ed, target)[0]
		var cells: Array[Vector2i] = ed.map.object_cells(ob)
		var expected: Array[Vector2i] = []
		for pair: Array in offsets[index]:
			expected.append(target + Vector2i(pair[0], pair[1]))
		var title: String = CASES[index][0]
		check(title + "・非対称な足跡は全マス一致", cells.size() == expected.size()
			and cells.all(func(cell: Vector2i) -> bool: return expected.has(cell)))
		var anchor: Vector2 = _object_anchor(ed.map, ob)
		check(title + "・非対称な絵の支点と微調整位置", anchor.is_equal_approx(Vector2(target) + anchors[index]))
		var saved: Array = tool.prefab.place(ed, target)
		var raw: Dictionary = ed.map.to_dict()
		var reopened = ed.BattleMap.new()
		reopened.setup(raw, ed.map.common_terrain_defs, ed.map.rules, ed.map.object_defs)
		var placed: bool = int(saved[0]) == 1 and reopened.objects.size() == source_count + 1
		var loaded: Dictionary = reopened.objects[-1] if placed else {}
		var loaded_cells: Array[Vector2i] = reopened.object_cells(loaded) if placed else []
		check(title + "・置いた足跡と支点が保存・再読込で一致", placed
			and loaded_cells.size() == expected.size()
			and loaded_cells.all(func(cell: Vector2i) -> bool: return expected.has(cell))
			and _object_anchor(reopened, loaded).is_equal_approx(anchor)
			and bool(raw.objects[-1].has("prefab_pose")) == (index != 0))
		ed.undo()
	tool.prefab.prefabs.erase(id)
	ed.map.object_defs.erase(id)


func _object_anchor(map, ob: Dictionary) -> Vector2:
	if map.has_method("object_plane_anchor"):
		return map.object_plane_anchor(ob)
	var original: Array = ob.def.get("anchor", [0.5, 0.5])
	return Vector2(ob.x + ob.dx + original[0], ob.y + ob.dy + original[1])


# 旧式の向きと絵だけの反転がある作品も、既定の占有と書き出しを保つ。
func _verify_legacy_fixture() -> void:
	var legacy: Dictionary = ed.map.to_dict()
	for version in [1, 2]:
		legacy.version = version
		legacy.objects = [{"id": PARTS[0], "x": 5, "y": 6, "dir": 1, "angle": 37.0, "flip": true}]
		var reopened = ed.BattleMap.new()
		reopened.setup(legacy, ed.map.common_terrain_defs, ed.map.rules, ed.map.object_defs)
		var ob: Dictionary = reopened.objects[0]
		var cells: Array[Vector2i] = reopened.object_cells(ob)
		var expected := Rect2i(5, 6, 4, 3)
		check("旧 v%d・見た目の向きは通行・支点・保存値に影響しない" % version,
			cells.size() == 12 and cells.all(expected.has_point)
			and _object_anchor(reopened, ob).is_equal_approx(Vector2(7.0, 7.5))
			and reopened.to_dict().objects == legacy.objects)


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
