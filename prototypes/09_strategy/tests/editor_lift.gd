extends "res://tests/editor_split_overlays.gd"
# 浮かせる高さと、同じマスに重ねて置ける物

func _initialize() -> void:
	await launch()
	ed.terrain_library_root = temp_dir.path_join("library")
	ed.replace_map(ed.BattleMap.blank_dict(30, 30), false)
	ed.set_mode("object")
	await settle()
	var map = ed.map
	check("アドバルーンの定義がある", map.object_defs.has("ad_balloon"))
	var c := Vector2i(6, 6)
	ed.place_lift = -1
	check("家を置ける", ed.place_object("town_house_red", c))
	check("同じマスにアドバルーンを置ける", ed.place_object("ad_balloon", c))
	var balloon: Dictionary = {}
	for ob in map.objects:
		if ob.id == "ad_balloon": balloon = ob
	check("アドバルーンは定義の高さで浮く", map.object_lift(balloon) == 40)
	check("重ねて置ける物として扱う", map.overlaps_freely(balloon))
	check("同じ物を同じマスに二重には置かない", not ed.place_object("ad_balloon", c))
	var tree_c := Vector2i(10, 6)
	check("木を置ける", ed.place_object("tree_round", tree_c))
	ed.place_lift = 25
	check("浮かせた家を、物のあるマスに置ける", ed.place_object("town_house_blue", tree_c))
	var lifted: Dictionary = {}
	for ob in map.objects:
		if ob.id == "town_house_blue": lifted = ob
	if not lifted.is_empty():
		check("置いたときの浮かせる高さが入る", int(lifted.get("lift", 0)) == 25)
		var cell := Vector2i(lifted.x, lifted.y)
		check("浮かせた物の下は通れる", map._open(cell))
	ed.place_lift = 0
	check("浮かせない普通の家は、家のあるマスに置けない", not ed.place_object("town_house_red", c))
	# 保存と読み込みで浮かせる高さが残る
	var dict: Dictionary = map.to_dict()
	var saved_lift := -1
	for o in dict.objects:
		if o.id == "town_house_blue": saved_lift = int(o.get("lift", -1))
	check("保存に浮かせる高さが入る", lifted.is_empty() or saved_lift == 25)
	ed.place_lift = -1
	await settle()
	if OS.get_environment("SHOT") == "1":
		ed.view.camera_to_cell(c) if ed.view.has_method("camera_to_cell") else null
		await settle()
		ed.get_viewport().get_texture().get_image().save_png("/tmp/shot_lift.png")
	finish("浮かせる高さと重ねて置ける物")
