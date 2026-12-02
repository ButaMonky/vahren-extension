# つながる物：隣に同じ仲間（connect）がいる向きを link に入れ、絵が形（単独・端・まっすぐ・角・T字・十字）で変わることを確かめる。
extends "res://tests/editor_split_overlays.gd"

func _initialize() -> void:
	await launch()
	ed.terrain_library_root = temp_dir.path_join("library")
	ed.replace_map(ed.BattleMap.blank_dict(24, 24), false)
	ed.set_mode("object")
	await settle()
	# 十字：中心 (8,8) と上下左右
	var cross: Array[Vector2i] = [Vector2i(8, 8), Vector2i(9, 8), Vector2i(7, 8), Vector2i(8, 9), Vector2i(8, 7)]
	# L字：(14,4) から東へ2、南へ2
	var ell: Array[Vector2i] = [Vector2i(14, 4), Vector2i(15, 4), Vector2i(16, 4), Vector2i(14, 5), Vector2i(14, 6)]
	ed.begin_edit()
	ed.place_object_line("wall_stone", cross, 18, 0)
	ed.place_object_line("wall_stone", ell, 18, 0)
	ed.place_object_line("wall_stone", [Vector2i(4, 16)] as Array[Vector2i], 18, 0)
	# 塔と門も同じ仲間（castle）。柵（fence）は別の仲間
	ed.place_object_line("wall_tower", [Vector2i(17, 4)] as Array[Vector2i], 28, 0)
	ed.place_object_line("wall_wood", [Vector2i(5, 16)] as Array[Vector2i], -1, 0)
	ed.end_edit("つながる物の試験")
	await settle()
	var at := {}
	for ob in ed.map.objects:
		at[Vector2i(int(ob.x), int(ob.y))] = ob
	var BM = ed.BattleMap
	check("十字の中心は十字（%d）" % int(at[Vector2i(8, 8)].get("link", -1)), int(at[Vector2i(8, 8)].link) == 15 and BM.link_shape(15) == "十字")
	check("十字の東の先は西だけ＝端", int(at[Vector2i(9, 8)].link) == 4 and BM.link_shape(4) == "端")
	check("L字の角は東と南＝角", int(at[Vector2i(14, 4)].link) == 3 and BM.link_shape(3) == "角")
	check("L字の途中は東西＝まっすぐ", int(at[Vector2i(15, 4)].link) == 5 and BM.link_shape(5) == "まっすぐ")
	check("塔も仲間なので壁の端がつながる", int(at[Vector2i(16, 4)].link) == 5)
	check("ひとつだけの壁は単独（柵は別の仲間）", int(at[Vector2i(4, 16)].link) == 0 and int(at[Vector2i(5, 16)].link) == 0)
	check("T字の名前", BM.link_shape(7) == "T字" and BM.link_shape(10) == "まっすぐ" and BM.link_shape(12) == "角")
	# 絵の名前（アトラスの中の登録名）が形ごとに違い、絵も違う
	var k1: String = ed.view.ob_key(at[Vector2i(8, 8)])
	var k2: String = ed.view.ob_key(at[Vector2i(15, 4)])
	check("形ごとに絵の名前が違う（%s / %s）" % [k1, k2], k1 != k2 and k1.ends_with("|L15"))
	var a: Image = ed.view._ob_art(at[Vector2i(8, 8)])[0]
	var b: Image = ed.view._ob_art(at[Vector2i(4, 16)])[0]
	check("十字と単独で絵が違う", a.get_data() != b.get_data())
	check("描画の一覧に全部の形がそろう", ed.view.batch_has_all_objects())
	# 中心を消すと、まわりのつながりも変わる
	ed.begin_edit()
	ed.remove_object_at(Vector2i(8, 8))
	ed.end_edit("消す")
	await settle()
	var east = null
	for ob in ed.map.objects:
		if int(ob.x) == 9 and int(ob.y) == 8: east = ob
	check("隣を消すと端が単独になる", east != null and int(east.link) == 0)
	# 元に戻すとつながりも戻る
	ed.undo()
	await settle()
	for ob in ed.map.objects:
		if int(ob.x) == 9 and int(ob.y) == 8: east = ob
	check("元に戻すとつながりも戻る", east != null and int(east.get("link", -1)) == 4)
	# 「物を作る」で柵につながり方ごとの絵を入れる
	if OS.get_environment("SHOT") != "":
		ed.set_view_mode("iso")
		for i in 10: await process_frame
		root.get_viewport().get_texture().get_image().save_png("/tmp/shot_links.png")
	var lib := temp_dir.path_join("objlib")
	DirAccess.make_dir_recursive_absolute(lib.path_join("共通"))
	DirAccess.copy_absolute(ProjectSettings.globalize_path("res://library/共通/library.json"), lib.path_join("共通/library.json"))
	ed.object_library_root = lib
	ed.set_mode("object_maker")
	await settle()
	var maker = ed.object_maker
	maker.select_object("wall_wood")
	await settle()
	check("柵の仲間の名前が出る", maker.find_child("ObjectMakerConnect", true, false).text == "fence")
	check("つながり方の絵のボタンが15個", maker.find_child("ObjectMakerLinks", true, false).get_child_count() == 15)
	var png := temp_dir.path_join("fence_ew.png")
	var pic := Image.create_empty(36, 50, false, Image.FORMAT_RGBA8)
	pic.fill(Color(0.6, 0.4, 0.2))
	pic.save_png(png)
	check("東西（まっすぐ）の絵を取り込める", maker.import_link_image(5, png) and maker.draft.links["5"] == "objects/wall_wood_L5.png")
	check("保存できる", maker.save_current())
	var saved: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(lib.path_join("共通/library.json")))
	check("保存した links", saved.objects.wall_wood.links["5"] == "objects/wall_wood_L5.png")
	var def: Dictionary = saved.objects.wall_wood.duplicate(true)
	ed.Library._load_link_images(def, null, lib.path_join("共通"))
	check("読み込むとつながりの絵になる", def.has("_link_img") and def._link_img.has(5) and def._link_img[5].get_width() == 36)
	finish("つながる物")
