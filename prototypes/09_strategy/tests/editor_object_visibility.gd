# 物の種類ごとの表示の切り替え（エディターだけ。保存しない）
extends "res://tests/editor_split_overlays.gd"

func _initialize() -> void:
	await launch()
	ed.terrain_library_root = temp_dir.path_join("library")
	ed.replace_map(ed.BattleMap.blank_dict(24, 24), false)
	ed.set_mode("object")
	ed.set_view_mode("iso")
	await settle()
	ed.place_lift = -1
	ed.begin_edit()
	for x in range(4, 12): ed.place_object("road", Vector2i(x, 8))
	ed.place_object("town_house_red", Vector2i(6, 6))
	ed.place_object("ad_balloon", Vector2i(9, 9))
	ed.end_edit("準備")
	var map = ed.map
	var cell := Vector2i(5, 8)
	check("最初は道路が地形に描かれる", map.decal_at.has(cell.y * map.width + cell.x))
	var box: Node = ed.find_child("ObjectKindVisibility", true, false)
	check("表示の切り替えの欄がある", box != null)
	var cb: CheckBox = box.find_child("Show_decal", true, false) if box else null
	if OS.get_environment("SHOT") != "":
		ed.look_at_cell(Vector2(8, 8)); ed.set_zoom_scale(3.0)
		for i in 4: await settle()
		ed.get_viewport().get_texture().get_image().save_png("/tmp/shot_show.png")
	cb.button_pressed = false
	await settle()
	if OS.get_environment("SHOT") != "":
		for i in 3: await settle()
		ed.get_viewport().get_texture().get_image().save_png("/tmp/shot_nodecal.png")
	check("地面の物を隠すと、地形に描かない", not map.decal_at.has(cell.y * map.width + cell.x))
	check("隠しても物は消えない", map.objects.size() == 10)
	var saved: Dictionary = map.to_dict()
	check("隠す設定は保存しない", not saved.has("editor_hidden"))
	# 隠した種類は選べない
	var t = ed.tools[ed.tool_i]
	t._choose_mode(t.Mode.SELECT)
	await settle()
	t.object_selection.select_where(ed, func(_ob) -> bool: return true)
	var any_decal := false
	for k in t.object_selection.selected: any_decal = any_decal or map.objects[k].def.get("decal", false)
	check("隠した物は選ばない", not any_decal and t.object_selection.selected.size() == 2)
	ed.set_object_hidden("floating", true)
	ed.set_object_hidden("standing", true)
	await settle()
	if OS.get_environment("SHOT") != "": ed.get_viewport().get_texture().get_image().save_png("/tmp/shot_hide.png")
	check("立つ物と浮いた物も隠せる", map.editor_hidden.size() == 3)
	ed.set_object_hidden("decal", false)
	ed.set_object_hidden("floating", false)
	ed.set_object_hidden("standing", false)
	await settle()
	check("出し直すと道路がまた描かれる", map.decal_at.has(cell.y * map.width + cell.x))
	# 裏返した物が画面でも左右反対に描かれる（街灯）
	ed.begin_edit(); ed.place_object("street_lamp", Vector2i(14, 14)); ed.place_object("street_lamp", Vector2i(16, 14)); ed.end_edit("街灯")
	var lamp_k := -1
	for k in map.objects.size():
		if map.objects[k].id == "street_lamp" and int(map.objects[k].x) == 16: lamp_k = k
	check("街灯を裏返せる", t.Ops.flip(ed, [lamp_k]) == "")
	check("裏返した物の絵の名前", ed.view.ob_key(map.objects[lamp_k]).ends_with("|F"))
	if OS.get_environment("SHOT") != "":
		ed.look_at_cell(Vector2(15, 14)); ed.set_zoom_scale(4.0)
		for i in 5: await settle()
		ed.get_viewport().get_texture().get_image().save_png("/tmp/shot_flip.png")
	finish("物の表示の切り替え")
