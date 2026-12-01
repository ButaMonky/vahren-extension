# 物のモードの道具箱・物のパレット・散らすブラシ・消すブラシを、実際の画面とブラシの入口で確かめる。
extends "res://tests/editor_split_overlays.gd"

func cells_around(c: Vector2i, r: int) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for y in range(c.y - r, c.y + r + 1):
		for x in range(c.x - r, c.x + r + 1):
			out.append(Vector2i(x, y))
	return out

func positions() -> Array:
	var out := []
	for ob in ed.map.objects: out.append([ob.id, ob.x, ob.y])
	out.sort()
	return out

func _initialize() -> void:
	await launch()
	ed.terrain_library_root = temp_dir.path_join("library")
	var raw: Dictionary = ed.BattleMap.blank_dict(32, 24)
	ed.replace_map(raw, false)
	ed.set_mode("object")
	await settle()
	var wb = ed._height_ui
	check("物のモードで新しい画面（道具箱）が出る", wb._left.visible and wb.menu_bar.visible)
	check("物の道具が道具箱に並ぶ", ed.find_child("Group_object_place", true, false) != null and ed.find_child("Group_object_scatter", true, false) != null)
	check("物のパレットが出て、地形のパレットは隠れる", wb.object_palette_view.is_visible_in_tree() and not wb.palette_view.is_visible_in_tree())
	check("物のモードのメニューに色・レイヤーが無い", not wb.menu_bar.get_children().any(func(c): return c is MenuButton and c.text in ["色", "レイヤー"]))
	var tool = ed.tools[ed._tool_numbers.tool_object]
	# パレットの絵を押すと置く物になる
	var tile: Button = ed.find_child("ObjectPaletteTile_house", true, false)
	check("パレットに家の絵がある（文字なし）", tile != null and tile.text == "")
	if tile != null:
		await tap(tile.get_global_rect().get_center())
		check("パレットで選んだ物が置く物になる", tool.current == "house" and wb.object_palette.selected == "house")
	# 散らす
	wb.select_tool("object_scatter")
	await settle()
	check("散らす道具に切り替わる", tool.mode == tool.Mode.SCATTER and wb.selected_id == "object_scatter" and tool.uses_brush())
	check("散らす設定が出る", ed.find_child("ScatterDensity", true, false) != null and ed.find_child("ScatterMix", true, false) != null)
	tool.current = "tree_round"
	tool.scatter.density = 0.3
	tool.scatter.gap = 0
	tool.scatter.seed = 7
	tool.scatter.mix_group = false
	ed.begin_edit()
	tool.scatter.begin()
	tool.apply(cells_around(Vector2i(16, 12), 5))
	ed._flush()
	ed.end_edit("散らす")
	var first := positions()
	var count := first.size()
	check("密度30%%で121マスに約30%%置く（%d個）" % count, count >= 20 and count <= 55)
	check("散らした物はすべて丸い木", first.all(func(p): return p[0] == "tree_round"))
	ed.history.undo()
	check("元に戻すで全部消える", ed.map.objects.is_empty())
	tool.scatter.begin()
	tool.apply(cells_around(Vector2i(16, 12), 5))
	check("同じ種なら同じ配置", positions() == first)
	ed.map.objects.clear()
	tool.scatter.seed = 8
	tool.scatter.begin()
	tool.apply(cells_around(Vector2i(16, 12), 5))
	check("種を変えると違う配置", positions() != first)
	ed.map.objects.clear()
	tool.scatter.gap = 2
	tool.scatter.density = 1.0
	tool.scatter.begin()
	tool.apply(cells_around(Vector2i(16, 12), 5))
	var spaced := true
	for a in ed.map.objects:
		for b in ed.map.objects:
			if a != b and maxi(absi(a.x - b.x), absi(a.y - b.y)) <= 2: spaced = false
	check("間隔2マスを空ける", spaced and ed.map.objects.size() > 3)
	ed.map.objects.clear()
	tool.scatter.gap = 0
	tool.scatter.density = 1.0
	tool.scatter.mix_group = true
	tool.scatter.begin()
	tool.apply(cells_around(Vector2i(16, 12), 3))
	var kinds := {}
	for ob in ed.map.objects: kinds[ob.id] = true
	check("組を混ぜると2種類以上の物を置く", kinds.size() >= 2 and kinds.keys().all(func(k): return k in wb.object_palette.ids()))
	# 消す
	wb.select_tool("object_erase")
	await settle()
	check("消す道具に切り替わる", tool.mode == tool.Mode.ERASE and tool.uses_brush())
	var before: int = ed.map.objects.size()
	tool.begin_stroke(Vector2i(16, 12))
	tool.apply(cells_around(Vector2i(16, 12), 1))
	var after: int = ed.map.objects.size()
	check("筆の中の物だけ消える（%d→%d）" % [before, after], after < before and after > 0)
	tool.scatter.erase_current_only = true
	tool.current = "__none__"
	tool.apply(cells_around(Vector2i(16, 12), 5))
	check("選んだ物だけ消すでは、ほかの物は残る", ed.map.objects.size() == after)
	tool.scatter.erase_current_only = false
	# ほかの道具
	wb.select_tool("object_select")
	check("物を選ぶ道具", tool.mode == tool.Mode.SELECT)
	wb.select_tool("fort")
	check("砦を作る道具", ed.tool_i == ed._tool_numbers.tool_fort and wb.selected_id == "fort")
	wb.select_tool("object_place")
	check("物を置く道具", ed.tool_i == ed._tool_numbers.tool_object and tool.mode == tool.Mode.PLACE)
	# 高さモードへ戻しても今まで通り
	ed.set_mode("height")
	await settle()
	check("高さモードでは物のパレットが隠れる", not wb.object_palette_view.is_visible_in_tree())
	ed.set_mode("object")
	await settle()
	check("物のモードに戻ると前の道具", wb.selected_id == "object_place")
	await finish("物のパレットと散らす")
