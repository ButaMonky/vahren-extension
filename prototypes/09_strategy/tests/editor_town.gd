# 街並み：建物の自動の絵（民家・商店・ビルなど）と、道に沿って並べる道具を確かめる。
extends "res://tests/editor_split_overlays.gd"

const BlockArt := preload("res://scripts/block_art.gd")

func _initialize() -> void:
	await launch()
	ed.terrain_library_root = temp_dir.path_join("library")
	ed.replace_map(ed.BattleMap.blank_dict(30, 30), false)
	ed.set_mode("object")
	await settle()
	var defs: Dictionary = ed.map.object_defs
	# 建物の絵
	var a: Array = BlockArt.make(defs["town_house_red"], 14, 0)
	var b: Array = BlockArt.make(defs["town_building"], 36, 0)
	var c: Array = BlockArt.make(defs["town_building"], 20, 0)
	check("建物の絵ができる（民家 %s）" % str(a[0].get_size()), a[0].get_width() == 68 and a[0].get_height() > 40)
	check("高さを変えるとビルの絵も高くなる", b[0].get_height() - c[0].get_height() == 32)
	check("足元の点は足元の真ん中（2×2 なら絵の横の真ん中）", absf(a[1].x - a[0].get_width() * 0.5) < 1.0)
	# 道路の十字と、道に沿って並べる
	var road: Array[Vector2i] = []
	for x in range(2, 28): road.append(Vector2i(x, 14))
	for y in range(2, 28):
		if y != 14: road.append(Vector2i(14, y))
	ed.begin_edit()
	ed.place_object_line("road", road, -1, 0)
	ed.end_edit("道路")
	var wb = ed._height_ui
	wb.select_tool("object_along")
	await settle()
	var tool = ed.tools[ed._tool_numbers.tool_object]
	check("道に沿って並べる道具になる", tool.mode == tool.Mode.ALONG and ed.find_child("AlongSpacing", true, false) != null)
	tool.along_spacing = 4
	tool.along_offset = 1
	tool.along_sides = 0
	var sites: Array[Vector2i] = tool.along_sites(Vector2i(3, 14), Vector2i(26, 14))
	check("両側に並ぶ（%d か所）" % sites.size(), sites.size() == 12 and sites.has(Vector2i(3, 13)) and sites.has(Vector2i(3, 15)) and sites.has(Vector2i(7, 13)))
	tool.along_sides = 2
	check("片側（右・手前）だけ", tool.along_sites(Vector2i(3, 14), Vector2i(26, 14)).all(func(p): return p.y == 15))
	var vert: Array[Vector2i] = tool.along_sites(Vector2i(14, 3), Vector2i(14, 26))
	check("縦の道では左右（x）に離れる", vert.all(func(p): return p.x == 15))
	tool.along_sides = 0
	ed.begin_edit()
	var n: int = ed.place_object_line("street_lamp", tool.along_sites(Vector2i(3, 14), Vector2i(26, 14)), -1, 0)
	ed.place_object_line("tree_round", tool.along_sites(Vector2i(14, 3), Vector2i(14, 12)), -1, 0)
	ed.end_edit("街灯")
	check("街灯を並べられる（%d 個）" % n, n >= 10)
	# 建物を置く（2×2・3×3）
	ed.begin_edit()
	var ok1: bool = ed.place_object("town_house_red", Vector2i(4, 10), -1, 0)
	var ok2: bool = ed.place_object("town_shop", Vector2i(8, 10), -1, 0)
	var ok3: bool = ed.place_object("town_building", Vector2i(17, 10), -1, 0)
	var ok4: bool = ed.place_object("town_hall", Vector2i(17, 17), -1, 0)
	var ok5: bool = ed.place_object("town_row", Vector2i(4, 17), -1, 0)
	var ok6: bool = ed.place_object("town_building_brick", Vector2i(21, 10), -1, 0)
	var ok7: bool = ed.place_object("town_tower", Vector2i(10, 18), -1, 0)
	var ok8: bool = ed.place_object("town_house_blue", Vector2i(4, 4), -1, 0)
	ed.end_edit("建物")
	check("建物を置ける", ok1 and ok2 and ok3 and ok4 and ok5 and ok6 and ok7 and ok8)
	check("建物は通れない", ed.map.blocked[ed.map.idx(Vector2i(18, 18))] == 1)
	check("建物の絵が描く一覧にそろう", ed.view.batch_has_all_objects() or (func(): ed.view.rebuild_batch(); return ed.view.batch_has_all_objects()).call())
	# 物を作る：建物の欄
	var lib := temp_dir.path_join("objlib")
	DirAccess.make_dir_recursive_absolute(lib.path_join("共通"))
	DirAccess.copy_absolute(ProjectSettings.globalize_path("res://library/共通/library.json"), lib.path_join("共通/library.json"))
	ed.object_library_root = lib
	if OS.get_environment("SHOT") != "":
		for p in [Vector2i(9, 4), Vector2i(10, 4), Vector2i(9, 5), Vector2i(10, 5), Vector2i(9, 6), Vector2i(10, 6)]:
			ed.begin_edit(); ed.place_object("road_plaza", p, -1, 0); ed.end_edit("広場")
		ed.begin_edit()
		ed.place_object("crosswalk", Vector2i(13, 14), -1, 1)
		ed.place_object("crosswalk", Vector2i(15, 14), -1, 1)
		ed.place_object("crosswalk", Vector2i(14, 13), -1, 0)
		ed.place_object("crosswalk", Vector2i(14, 15), -1, 0)
		ed.end_edit("横断歩道")
		# アドバルーン（浮かせて、建物の上に重ねる）
		ed.begin_edit(); ed.place_object("ad_balloon", Vector2i(17, 11), -1, 0); ed.place_object("ad_balloon", Vector2i(11, 17), -1, 0); ed.end_edit("アドバルーン")
		ed.set_view_mode("iso")
		ed.set_zoom_scale(2.0)
		ed.look_at_cell(Vector2(14.5, 13.5))
		ed._hover = Vector2i(-5, -5)
		for i in 12: await process_frame
		root.get_viewport().get_texture().get_image().save_png("/tmp/shot_town.png")
	ed.set_mode("object_maker")
	await settle()
	ed.object_maker.select_object("town_house_red")
	await settle()
	check("物を作る：建物の欄（屋根の形）", ed.object_maker.find_child("ObjectMakerRoofKind", true, false) != null)
	var kinds: OptionButton = ed.object_maker.find_child("ObjectMakerRoofKind", true, false)
	kinds.select(2)
	kinds.item_selected.emit(2)
	check("屋根の形を変えると中身が変わる", ed.object_maker.draft.block.building.roof_kind == "flat")
	check("下見の絵ができる", ed.object_maker.preview_texture() != null)
	finish("街並み")
