# 地面に描く物（道路・横断歩道・止まれ）：地形の模様に混ざり、通り方をふさがず、ほかの物と重ねて置け、雪の下に隠れることを確かめる。
extends "res://tests/editor_split_overlays.gd"

func _initialize() -> void:
	await launch()
	ed.terrain_library_root = temp_dir.path_join("library")
	ed.replace_map(ed.BattleMap.blank_dict(24, 24), false)
	ed.set_mode("object")
	await settle()
	var road: Array[Vector2i] = []
	for x in range(3, 18): road.append(Vector2i(x, 10))
	for y in range(4, 20):
		if y != 10: road.append(Vector2i(10, y))
	ed.begin_edit()
	var n: int = ed.place_object_line("road", road, -1, 0)
	ed.end_edit("道路")
	await settle()
	check("道路を引ける（%d マス）" % n, n == road.size())
	var m = ed.map
	check("十字路は十字につながる", _link_at(m, Vector2i(10, 10)) == 15)
	check("道の途中はまっすぐ", _link_at(m, Vector2i(5, 10)) == 5 and _link_at(m, Vector2i(10, 6)) == 10)
	check("道路は通り方をふさがない", m.blocked[m.idx(Vector2i(5, 10))] == 0 and m.obj_add[m.idx(Vector2i(5, 10))] == 0)
	# 地形の模様に混ざる
	var tb = ed.view.renderer.terrain_blend
	var plain: Image = tb.tile_for(Vector2i(2, 2))
	var on_road: Image = tb.tile_for(Vector2i(5, 10))
	check("道路のマスは地面の模様が変わる", plain.get_data() != on_road.get_data())
	check("道路は物の絵（スプライト）にならない", ed.view.batch_has_all_objects() and not ed.view._obj_slot.keys().any(func(k): return String(k).begins_with("road")))
	# 重ねて置ける：道路の上に止まれ・横断歩道、木も置ける
	ed.begin_edit()
	var a: bool = ed.place_object("stop_ja", Vector2i(10, 12), -1, 0)
	var b: bool = ed.place_object("crosswalk", Vector2i(11, 10), -1, 1)
	var c: bool = ed.place_object("tree_round", Vector2i(5, 10), -1, 0)
	var dup: bool = ed.place_object("road", Vector2i(5, 10), -1, 0)
	ed.end_edit("重ねる")
	await settle()
	check("道路の上に止まれ・横断歩道を置ける", a and b)
	check("道路の上に木も置ける", c)
	check("同じマスに同じ道路は重ねない", not dup)
	check("止まれは縦に3マス", m.decal_at.get(m.idx(Vector2i(10, 14)), []).any(func(o): return o.id == "stop_ja") and not m.decal_at.get(m.idx(Vector2i(10, 15)), []).any(func(o): return o.id == "stop_ja"))
	# 横向き（向き 1）は足元の縦横が入れ替わる
	ed.begin_edit()
	ed.place_object("stop_ja", Vector2i(4, 9), -1, 1)
	ed.end_edit("横向き")
	check("横向きの止まれは横に3マス", m.decal_at.has(m.idx(Vector2i(6, 9))) and not m.decal_at.has(m.idx(Vector2i(4, 11))))
	var with_stop: Image = tb.tile_for(Vector2i(10, 13))
	var only_road: Image = tb.tile_for(Vector2i(10, 17))
	check("止まれのマスは文字が混ざる", with_stop.get_data() != only_road.get_data())
	# 雪（かぶせる地形）の下に隠れる
	var cover_id := ""
	for id in m.terrain_defs:
		if m.terrain_defs[id].get("can_cover", false): cover_id = id
	if cover_id != "":
		m.set_cover_at(Vector2i(5, 10), cover_id)
		var snowy: Image = tb.tile_for(Vector2i(5, 10))
		var snow_plain := Vector2i(2, 3)
		m.set_cover_at(snow_plain, cover_id)
		check("雪をかぶせると道路は隠れる（%s）" % cover_id, snowy.get_data() == tb.tile_for(snow_plain).get_data())
		m.set_cover_at(Vector2i(5, 10), "")
		m.set_cover_at(snow_plain, "")
	else:
		check("かぶせる地形が見つからない", false)
	# 元に戻す
	ed.undo()
	ed.undo()
	await settle()
	check("元に戻すと止まれも消える", not m.decal_at.get(m.idx(Vector2i(10, 14)), []).any(func(o): return o.id == "stop_ja"))
	# 下見の絵
	check("パレットの絵ができる", ed.object_image("stop_ja").get_width() > 0 and ed.object_image("road").get_width() == 32)
	if OS.get_environment("SHOT") != "":
		ed.begin_edit()
		ed.place_object("stop_ja", Vector2i(10, 12), -1, 0)
		ed.place_object("crosswalk", Vector2i(11, 10), -1, 1)
		ed.place_object("crosswalk", Vector2i(9, 10), -1, 1)
		ed.place_object("stop_line", Vector2i(10, 11), -1, 0)
		for p in [Vector2i(13, 8), Vector2i(14, 8), Vector2i(13, 7), Vector2i(14, 7)]: ed.place_object("road_plaza", p, -1, 0)
		ed.place_object("house_small", Vector2i(12, 12), -1, 0)
		ed.place_object("tree_round", Vector2i(8, 8), -1, 0)
		ed.end_edit("見本")
		ed.set_view_mode("iso")
		ed.set_zoom_scale(3.0)
		ed.look_at_cell(Vector2(10.5, 10.5))
		ed._hover = Vector2i(-5, -5)
		for i in 12: await process_frame
		root.get_viewport().get_texture().get_image().save_png("/tmp/shot_decals.png")
	finish("地面に描く物")


func _link_at(m, c: Vector2i) -> int:
	for ob in m.objects:
		if ob.id == "road" and int(ob.x) == c.x and int(ob.y) == c.y: return int(ob.get("link", -1))
	return -1
