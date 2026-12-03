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


var rotated_room: Array = []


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
	_verify_support(tool, target)
	for index in CASES.size():
		await _verify_case(tool, target, index)
	await _verify_split(tool, target)
	await _verify_battle()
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
	if index == 1:
		rotated_room = raw.objects.slice(count)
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
			and raw.objects[-1].has("prefab_pose"))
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



# マウスポインターを動かさず、描画ウィンドウへ実際の入力を送る。
func motion(pos: Vector2, previous: Vector2, held := false, ctrl := false, shift := false, alt := false) -> void:
	var event := InputEventMouseMotion.new()
	event.position = pos
	event.global_position = pos
	event.relative = pos - previous
	event.button_mask = MOUSE_BUTTON_MASK_LEFT if held else 0
	event.ctrl_pressed = ctrl
	event.shift_pressed = shift
	event.alt_pressed = alt
	root.push_input(event, true)
	await settle()


# 積む順序と置けない候補の扱いを、下見・配置・再読込で確認する。
func _verify_support(tool, target: Vector2i) -> void:
	var base := "prefab_test_support"
	var upper := "prefab_test_upper"
	ed.map.object_defs[base] = ed.map.object_defs[PARTS[0]].duplicate()
	ed.map.object_defs[upper] = ed.map.object_defs[PARTS[1]].duplicate()
	for id in [base, upper]:
		ed.map.object_defs[id].cells = [[0, 0], [1, 0], [2, 0]]
		ed.map.object_defs[id].anchor = [1.5, 0.5]
	ed.map.object_defs[base].walkable = true
	ed.map.object_defs[base].height = 8
	ed.map.object_defs[upper].lift = 0
	tool.prefab.prefabs[base] = {"size": [3, 1], "objects": [
		{"id": base, "x": 0, "y": 0, "footprint": [[0, 0], [1, 0], [2, 0]]},
		{"id": upper, "x": 0, "y": 0, "footprint": [[0, 0], [1, 0], [2, 0]]},
		{"id": upper, "x": 0, "y": 0, "footprint": [[0, 0], [1, 0], [2, 0]]}
	]}
	tool.prefab.choose(base)
	tool.prefab.rotate()
	var size_before: int = ed.map.objects.size()
	var plan: Array[Dictionary] = tool.prefab.placement_plan(ed, target)
	check("下見は地図に書かず、土台の上に屋根を8だけ持ち上げる",
		ed.map.objects.size() == size_before and plan.size() == 3 and plan[0].object.base == 0
		and plan[1].object.base == 8 and plan[0].reason.is_empty() and plan[1].reason.is_empty())
	check("同じ場所に重なる3つ目は下見で拒否する", plan[2].reason == "同じ高さに同じ物がある")
	var placed: Array = tool.prefab.place(ed, target)
	var actual: Array = ed.map.objects.slice(size_before)
	check("支持高と拒否結果は確定でも同じ", placed == [2, 1] and actual.size() == 2
		and actual[0].base == plan[0].object.base and actual[1].base == plan[1].object.base)
	var reopened = ed.BattleMap.new()
	reopened.setup(ed.map.to_dict(), ed.map.common_terrain_defs, ed.map.rules, ed.map.object_defs)
	check("再読込後も屋根の支持高を復元する", reopened.objects[-1].base == 8)
	ed.undo()
	check("地図外の部品は下見と確定の両方で拒否する",
		tool.prefab.placement_plan(ed, Vector2i(-1, -1))[0].reason == "地図の外"
		and tool.prefab.place(ed, Vector2i(-1, -1)) == [0, 3])
	tool.prefab.prefabs.erase(base)
	ed.map.object_defs.erase(base)
	ed.map.object_defs.erase(upper)



func _verify_split(tool, target: Vector2i) -> void:
	ed.split_view.set_enabled(true)
	for kind in ["top", "iso"]:
		tool.prefab.choose(ROOM)
		tool.prefab.rotate()
		ed.split_view.activate_kind(kind)
		ed.look_at_cell(Vector2(target) + Vector2(1.5, 2.0))
		await settle()
		var pane = ed.split_view.pane(kind)
		var input_point := pixel(target, kind)
		var picked: Vector2i = pane.pick(input_point - pane.global_position)
		var area: Rect2 = ed.split_view.area(kind).grow(-45)
		var expected := Rect2i(target, Vector2i(3, 4))
		check("2画面の" + kind + "ペインの画面位置から対象のマスを拾う", picked == target)
		# OSポインターを動かさず、同じ入力座標を実描画に渡す。
		ed.set_process(false)
		ed._hover = Vector2i(-1, -1)
		pane._marks.queue_redraw()
		var before := await snap(area)
		ed._hover = picked
		pane._marks.queue_redraw()
		var after := await snap(area)
		check("2画面の" + kind + "ペインで配置図を描く", before != after
			and _same_footprints(ed.map, tool.prefab.placed_objects(ed, picked), expected))
		ed.set_process(true)
		var count: int = ed.map.objects.size()
		await tap(input_point)
		check("2画面の" + kind + "ペインのクリックで下見の足跡どおり置く",
			_same_footprints(ed.map, ed.map.objects.slice(count), expected))
		if ed.map.objects.size() > count:
			ed.undo()
	ed.split_view.set_enabled(false)
	await settle()


# エディターが書き出した配置を通常戦闘に渡し、移動命令で新しい通り道を試す。
func _verify_battle() -> void:
	if rotated_room.size() != 2:
		check("90度の実物を戦闘に渡す", false)
		return
	var map: Dictionary = ed.BattleMap.blank_dict(26, 20)
	var origin := Vector2i(10, 7)
	map.world = "sakura_estate"
	map.objects = rotated_room.duplicate(true)
	for ob: Dictionary in map.objects:
		ob.x = origin.x
		ob.y = origin.y
	var path := temp_dir.path_join("trial_battle.json")
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		check("戦闘用の地図を保存する", false)
		return
	file.store_string(ed.BattleMap.dict_to_text(map))
	file.close()
	var stage := {"map": path, "_seed": 237, "sides": {"0": {"role": "attack"}, "1": {"role": "defend"}},
		"squads": [{"team": 0, "leader": "soldier", "x": 8.5, "y": 10.5, "facing": [1, 0], "troops": []},
		{"team": 1, "leader": "soldier", "x": 23.5, "y": 17.5, "facing": [-1, 0], "troops": []}]}
	var bridge := root.get_node("Bridge")
	bridge.battle_request = {"stage": stage}
	var game: Node = load("res://scenes/main.tscn").instantiate()
	game.paused = true
	root.remove_child(ed)
	root.add_child(game)
	bridge.battle_request.clear()
	await settle()
	var sim = game.sim
	var room: Array = [] if sim == null else sim.map.objects.filter(func(ob: Dictionary) -> bool: return ob.id in PARTS)
	check("通常戦闘が90度の部品2つを読み込む",
		sim != null and _same_footprints(sim.map, room, Rect2i(origin, Vector2i(3, 4))))
	check("通常戦闘の絵の支点も3×4の中心にそろう",
		room.size() == 2 and room.all(func(ob: Dictionary) -> bool:
			return game.view._object_render_anchor(ob).is_equal_approx(Vector2(origin) + Vector2(1.5, 2.0))))
	if sim != null and sim.squad_n >= 2:
		sim.set_auto(0, false)
		sim.set_auto(1, false)
		var unit: int = sim.squad_leader[0]
		var closed := origin + Vector2i(1, 3)
		var opened := origin + Vector2i(3, 2)
		check("通常戦闘でも新たに塞がる列と空く列の通行値が逆になる",
			sim.cell_props(sim.map.idx(closed))[0] == 0 and sim.cell_props(sim.map.idx(opened))[0] == 1)
		sim.order_move(0, Vector2(closed) + Vector2.ONE * 0.5)
		var entered := false
		for step in 160:
			sim.step()
			entered = entered or Vector2i(sim.pos[unit].floor()) == closed
		check("開く前の足跡では空いていた列に兵が入らない", not entered)
		sim.order_move(0, Vector2(opened) + Vector2.ONE * 0.5)
		for step in 260:
			sim.step()
			if Vector2i(sim.pos[unit].floor()) == opened:
				break
		check("回転後に空いた列には兵が実際に到達する", Vector2i(sim.pos[unit].floor()) == opened)
		game.view.on_step()
		game.camera.position = game.view.world(origin.x + 1.5, origin.y + 2.0, 4.0)
		game.camera.make_current()
		game.camera.force_update_scroll()
		await settle()
		await RenderingServer.frame_post_draw
		var capture := OS.get_environment("VAHREN_PREFAB_CAPTURE")
		if not capture.is_empty():
			check("戦闘画面をPNGに保存する", root.get_texture().get_image().save_png(capture) == OK)
	game.set_process(false)
	for player: AudioStreamPlayer in game.find_children("*", "AudioStreamPlayer", true, false):
		player.stop()
		player.stream = null
	game.queue_free()
	await settle()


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
