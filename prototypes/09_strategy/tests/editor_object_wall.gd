# 「城壁を引く」：角を置いて囲うと、壁・角の塔・内側の階段ができ、階段で壁の上まで登れることを確かめる。
extends "res://tests/editor_split_overlays.gd"

func _initialize() -> void:
	await launch()
	ed.terrain_library_root = temp_dir.path_join("library")
	ed.replace_map(ed.BattleMap.blank_dict(40, 32), false)
	ed.set_mode("object")
	await settle()
	var wb = ed._height_ui
	wb.select_tool("object_wall")
	await settle()
	var tool = ed.tools[ed._tool_numbers.tool_object]
	check("城壁を引く道具に切り替わる", tool.mode == tool.Mode.WALL and wb.selected_id == "object_wall")
	check("壁の設定が出る", ed.find_child("WallKind", true, false) != null and ed.find_child("WallHeight", true, false) != null)
	# 斜めの線もすき間なくつながる
	var diag: Array[Vector2i] = tool.wall.line(Vector2i(0, 0), Vector2i(4, 4))
	var gapless := true
	for i in range(1, diag.size()):
		var d: Vector2i = diag[i] - diag[i - 1]
		if absi(d.x) + absi(d.y) != 1: gapless = false
	check("斜めの線は縦横につながる（すき間なし）", gapless and diag.back() == Vector2i(4, 4))
	# 四角く囲う
	var w = tool.wall
	w.wall_id = "wall_stone"
	w.height = 18
	w.towers = true
	w.tower_gap = 0
	w.stairs = true
	w.stairs_gap = 10
	for c in [Vector2i(10, 8), Vector2i(26, 8), Vector2i(26, 22), Vector2i(10, 22)]:
		check("角を置く", not w.add(c))
	check("最初の角を押すと囲う合図", w.add(Vector2i(10, 8)))
	var result: Dictionary = tool.build_wall(true)
	var walls := 0
	var towers := 0
	var stairs := []
	for ob in ed.map.objects:
		match ob.id:
			"wall_stone": walls += 1
			"wall_tower": towers += 1
			"stairs_stone": stairs.append(ob)
	check("角の4つに塔（%d）" % towers, towers == 4 and result.towers == 4)
	check("壁が周りを囲う（%d）" % walls, walls == (16 + 14) * 2 - 4)
	check("内側に階段ができる（%d 本）" % result.stairs, result.stairs >= 2 and stairs.size() >= 2)
	var inside := true
	for s in stairs:
		if not (s.x > 10 and s.x < 26 and s.y > 8 and s.y < 22): inside = false
	check("階段はすべて囲いの内側", inside)
	# 階段の一番高い段は壁と同じ高さで、段の差は登れる差以下
	var step: int = int(ed.data["rules"]["max_step"])
	var top_ok := false
	var steps_ok := true
	for s in stairs:
		if int(s.h) == 18: top_ok = true
	var hs := []
	for s in stairs: hs.append(int(s.h))
	hs.sort()
	for i in range(1, hs.size()):
		if hs[i] - hs[i - 1] > step and hs[i] != hs[i - 1]: steps_ok = steps_ok and (hs[i] - hs[i - 1] <= step)
	check("一番上の段は壁と同じ高さ", top_ok)
	check("1段の差は登れる差（%d）以下" % step, hs.min() <= step and steps_ok)
	ed.history.undo()
	check("元に戻すで1回分（壁・塔・階段）が消える", ed.map.objects.is_empty())
	# 開いた線と門
	w.clear()
	w.add(Vector2i(5, 28))
	w.gates[Vector2i(8, 28)] = true
	w.add(Vector2i(12, 28))
	result = tool.build_wall(false)
	var gate := false
	for ob in ed.map.objects:
		if ob.id == "gate_wood" and ob.x == 8 and ob.y == 28: gate = true
	check("Ctrl で置いた所は門になる", gate and result.gates == 1)
	check("開いた線では階段を付けない", result.stairs == 0)
	# 物があるマスは見送る
	ed.map.objects.clear()
	ed.place_object("house", Vector2i(16, 4))
	w.clear()
	w.add(Vector2i(12, 4))
	w.add(Vector2i(22, 4))
	result = tool.build_wall(false)
	check("家のマスは見送る（%d）" % result.skipped, result.skipped >= 1)
	await finish("城壁を引く")
