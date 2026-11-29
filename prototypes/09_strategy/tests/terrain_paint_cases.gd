# 地形の描画を同じ小地図で繰り返し、種・塗る先・勾配を比較する。
# 地形以外への書き込みも記録し、表示中の編集地図は試験に使わない。
extends RefCounted

const EngineScript := preload("res://scripts/editor/terrain_paint_engine.gd")
const BattleMap := preload("res://scripts/battle_map.gd")

class Surface:
	var map := BattleMap.new()
	var selection_mask := EditorSelectionMask.new(Vector2i(64,40))
	var selection_ui := preload("res://scripts/editor/height_selection_ui.gd").new()
	var layer_stack := preload("res://scripts/editor/layer_stack.gd").new()
	var data := {"terrains": {}}
	var mode := "terrain"
	var changed_other := false

	# 地形モードと同じく、選択量が半分に達したマスにだけ書く。
	func set_cell(cell: Vector2i, terrain: String, height: int, edge: int) -> void:
		if height != -1 or edge != -1: changed_other = true
		if not selection_mask.active or selection_mask.value(cell) >= 0.5:
			map.terrain[map.idx(cell)] = terrain

	# 対称なしの筆を使う。
	func symmetry_cells(cells: Array[Vector2i]) -> Array[Vector2i]:
		return cells


# 画面操作の試験と同じ集計関数へ、項目名と成否を返す。
static func run(ed, check: Callable) -> void:
	var canvas := Surface.new()
	if ed != null: canvas.data = ed.data
	var map := canvas.map
	map.width = 64
	map.height = 40
	map.terrain.resize(map.width * map.height)
	map.heights.resize(map.terrain.size())
	map.heights.fill(64)
	var cells: Array[Vector2i] = []
	for y in map.height:
		for x in map.width: cells.append(Vector2i(x,y))
	var pen := EngineScript.new()
	pen.config.scatter = 30
	pen.begin()
	map.terrain.fill("grass")
	pen.paint(canvas, cells, "sand")
	var first := map.terrain.duplicate()
	var n := first.count("sand")
	check.call("まばら30%の分布", n > 0.25 * cells.size() and n < 0.35 * cells.size())
	pen.begin()
	pen.paint(canvas, cells, "sand")
	check.call("同じ種の重ね塗りは増えない", map.terrain == first)
	map.terrain.fill("grass")
	pen.config.seed += 1
	pen.begin()
	pen.paint(canvas, cells, "sand")
	check.call("別の種で異なる散らばり方", map.terrain != first)
	pen.config.accumulate = true
	pen.begin()
	pen.paint(canvas, cells, "sand")
	n = map.terrain.count("sand")
	pen.begin()
	pen.paint(canvas, cells, "sand")
	check.call("重ねるたびに増やす", map.terrain.count("sand") > n)
	map.terrain.fill("grass")
	pen.begin()
	pen.airbrush(canvas, cells, "sand", 0.1)
	n = map.terrain.count("sand")
	pen.airbrush(canvas, cells, "sand", 0.2)
	check.call("エアブラシは押し続けると増える", n > 0 and map.terrain.count("sand") > n)
	pen.config.scatter = 100
	pen.config.accumulate = false
	var targets: Array[Vector2i] = [Vector2i.ZERO, Vector2i.RIGHT, Vector2i(2,0), Vector2i(3,0)]
	for mode: String in ["unset","only","except"]:
		for i in 4: map.terrain[i] = ["unset","grass","forest","sand"][i]
		pen.config.target = mode
		pen.config.ids = ["grass","forest"]
		pen.begin()
		pen.paint(canvas, targets, "river")
		var expected: Array = {"unset":["river","grass","forest","sand"], "only":["unset","river","river","sand"],
			"except":["river","grass","forest","river"]}[mode]
		check.call("塗る先の制限 " + mode, map.terrain.slice(0,4) == expected)
	pen.config.target = "all"
	map.terrain.fill("grass")
	pen.gradient(canvas, Vector2(0.5,0.5),Vector2(63.5,0.5),"forest","sand")
	var front := 0
	var back := 0
	var ends := true
	for y in map.height:
		var row := y * map.width
		ends = ends and map.terrain[row] == "forest" and map.terrain[row+63] == "sand"
		front += map.terrain.slice(row,row+16).count("forest")
		back += map.terrain.slice(row+48,row+64).count("sand")
	check.call("勾配の両端と始点側・終点側の混合率", ends and front > 480 and back > 480)
	pen.config.gradient_map = 2
	pen.config.gradient_shape = "radial"
	pen.gradient(canvas, Vector2(2.5,2.5), Vector2(12.5,2.5),"forest","sand")
	check.call("円形と逆向きの高さマップ", map.terrain[map.idx(Vector2i(2,2))] == "sand"
		and map.terrain[map.idx(Vector2i(2,12))] == "forest")
	var curve := preload("res://scripts/editor/repeat_curve.gd").new()
	curve.configure(PackedVector2Array([Vector2(0,1),Vector2(1,0)]), PackedByteArray([0,0]))
	pen.gradient(canvas, Vector2(0.5,0.5), Vector2(63.5,0.5),"forest","sand",
		{"gradient_curved":true, "gradient_curve":curve})
	check.call("編集した曲線を地形の混合率に使う", map.terrain[0] == "sand" and map.terrain[63] == "forest")
	map.terrain.fill("grass")
	canvas.selection_mask.set_value(targets[1], 1.0)
	canvas.selection_mask.set_value(targets[2], 0.49)
	pen.fill(canvas, targets[0], "forest")
	check.call("塗りつぶしは選択の半分以上のマスだけ", map.terrain.count("forest") == 1 and map.terrain[1] == "forest")
	canvas.selection_mask.clear()
	map.terrain.fill("grass")
	map.terrain[0] = "forest"
	pen.config.merge({"target":"only", "ids":["grass"], "scatter":30}, true)
	pen.begin()
	pen.fill(canvas, Vector2i.ZERO, "sand")
	check.call("塗りつぶしにもまばらと地形の制限を適用", map.terrain[0] == "forest"
		and map.terrain.count("sand") > 0.25 * cells.size() and map.terrain.count("sand") < 0.35 * cells.size())
	pen.config.merge({"target":"all","scatter":100}, true)
	map.terrain.fill("grass")
	map.terrain[0] = "sand"
	map.terrain[1] = "sand"
	map.terrain[3] = "sand"
	pen.config.fill = "similar"
	canvas.selection_ui.range_config = {"near":false,"terrain":true,"ids":["sand"]}
	pen.fill(canvas, targets[0], "forest")
	check.call("似た所は複合条件につながる範囲だけ", map.terrain.slice(0,4) == ["forest","forest","grass","sand"])
	pen.set_stamp_source(canvas, targets[1])
	pen.stamp(canvas, [targets[2], targets[3]], targets[2])
	check.call("複写元を上書きしてもスタンプの並びを保つ", map.terrain.slice(2,4) == ["forest","grass"])
	map.terrain.fill("grass")
	var line := {"closed":false,"nodes":[[4.5,4.5,0,0,0,0],[12.5,4.5,0,0,0,0]]}
	pen.stroke_path(canvas, [line], "sand", 3)
	check.call("パスを筆の幅でなぞる", map.terrain[map.idx(Vector2i(8,3))] == "sand"
		and map.terrain[map.idx(Vector2i(8,4))] == "sand" and map.terrain[map.idx(Vector2i(8,6))] == "grass")
	check.call("すべての道具で高さと岸を保つ", not canvas.changed_other and map.heights.count(64) == cells.size())
