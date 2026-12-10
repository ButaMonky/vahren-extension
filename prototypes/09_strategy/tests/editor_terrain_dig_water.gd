# #811：地形の筆で水を塗ると、一筆で塗った所を同じ水面にそろえ、まわりより少し低くする（岸ができる）。
extends "res://tests/editor_gimp_keys.gd"

func paint(tool, cells: Array[Vector2i]) -> void:
	ed._hover = cells[0]
	ed._begin_stroke()
	for c in cells:
		ed._hover = c
		tool.apply([c] as Array[Vector2i])
	ed._end_stroke()


func _initialize() -> void:
	await settle()
	root.size = Vector2i(1920, 1080)
	await start_editor()
	await fresh_map()
	ed.set_mode("terrain")
	var tool = ed.tools[ed._tool_numbers.tool_terrain]
	ed._select_tool(ed._tool_numbers.tool_terrain)
	await settle()
	check("設定に「水を塗ると少し掘る」がある（既定オン）", ed.find_child("TerrainDigWater", true, false) != null and tool.settings.dig_water)
	var a := Vector2i(10, 10)
	var b := Vector2i(11, 10)
	var c := Vector2i(12, 10)
	var bank := Vector2i(10, 11)
	for cell in [a, b, c, bank]: ed.set_cell(cell, "grass", 20, -1)
	ed.set_cell(b, "", 18, -1)
	tool.select_terrain("water")
	paint(tool, [a, b, c] as Array[Vector2i])
	check("水になる", ed.map.terrain[ed.map.idx(a)] == "water" and ed.map.terrain[ed.map.idx(c)] == "water")
	var levels := [ed.map.h_at(a), ed.map.h_at(b), ed.map.h_at(c)]
	check("一筆で塗った水は同じ水面（いちばん低い 18 − 2 = 16）：%s" % str(levels), levels == [16, 16, 16])
	check("まわりの地面（岸）はそのまま 20", ed.map.h_at(bank) == 20)
	var d := Vector2i(13, 10)
	ed.set_cell(d, "grass", 30, -1)
	paint(tool, [c, d] as Array[Vector2i])
	check("前からある水につなげると、その水面に合わせる（%d, %d）" % [ed.map.h_at(c), ed.map.h_at(d)], ed.map.h_at(c) == 16 and ed.map.h_at(d) == 16)
	ed.undo()
	check("元に戻すと高さも戻る（%d）" % ed.map.h_at(d), ed.map.h_at(d) == 30)
	tool.settings.dig_water = false
	var e := Vector2i(14, 10)
	ed.set_cell(e, "grass", 25, -1)
	paint(tool, [e] as Array[Vector2i])
	check("オフなら高さはそのまま（%d）" % ed.map.h_at(e), ed.map.h_at(e) == 25 and ed.map.terrain[ed.map.idx(e)] == "water")
	tool.settings.dig_water = true
	tool.select_terrain("rock")
	var f := Vector2i(15, 10)
	ed.set_cell(f, "grass", 25, -1)
	paint(tool, [f] as Array[Vector2i])
	check("水でない地形では掘らない", ed.map.h_at(f) == 25)
	print("水を塗ると少し掘る試験：成功 %d、失敗 %d" % [ok, ng])
	quit(0 if ng == 0 else 1)
