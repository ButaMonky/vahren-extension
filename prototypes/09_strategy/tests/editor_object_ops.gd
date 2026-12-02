# 選んだ物への操作：消す・動かす・回す・性質・入れ替え・写す・貼る・複製・すべて選ぶ
extends "res://tests/editor_split_overlays.gd"

func _tool():
	return ed.tools[ed.tool_i]

func _count(id: String) -> int:
	var n := 0
	for ob in ed.map.objects: if ob.id == id: n += 1
	return n

func _index_of(id: String, c: Vector2i) -> int:
	for k in ed.map.objects.size():
		var ob: Dictionary = ed.map.objects[k]
		if ob.id == id and int(ob.x) == c.x and int(ob.y) == c.y: return k
	return -1

func _initialize() -> void:
	await launch()
	ed.terrain_library_root = temp_dir.path_join("library")
	ed.replace_map(ed.BattleMap.blank_dict(30, 30), false)
	ed.set_mode("object")
	await settle()
	var t = _tool()
	t._choose_mode(t.Mode.SELECT)
	await settle()
	ed.place_lift = -1
	ed.begin_edit()
	ed.place_object("town_house_red", Vector2i(5, 5))
	ed.place_object("tree_round", Vector2i(10, 5))
	ed.place_object("tree_round", Vector2i(12, 5))
	ed.place_object("rock", Vector2i(14, 5)) if ed.map.object_defs.has("rock") else null
	ed.end_edit("準備")
	var house := _index_of("town_house_red", Vector2i(5, 5))
	check("準備：家がある", house >= 0)
	# 性質の欄
	t.object_selection.keep(ed, [house])
	t._update_selection_details()
	await settle()
	var insp: Node = t._inspector
	check("性質の欄ができる", insp != null and insp.get_child_count() > 2)
	# 動かす（矢印）
	t.selection_key(_ev(KEY_RIGHT))
	house = _index_of("town_house_red", Vector2i(6, 5))
	check("矢印で1マス動く", house >= 0)
	check("動かしたあとも選んだまま", t.object_selection.selected == [house])
	# 木にぶつかる所へは動かない
	for i in 3: t.selection_key(_ev(KEY_RIGHT))
	check("物にぶつかる所へは動かない", _index_of("town_house_red", Vector2i(9, 5)) < 0)
	house = _index_of("town_house_red", Vector2i(8, 5)) if _index_of("town_house_red", Vector2i(8, 5)) >= 0 else _index_of("town_house_red", Vector2i(7, 5))
	t.object_selection.keep(ed, [house])
	# 少しずらす
	t.selection_key(_ev(KEY_DOWN, true))
	check("Shift＋矢印で少しずれる", is_equal_approx(float(ed.map.objects[house].get("dy", 0.0)), 0.125))
	# 回す
	t.selection_key(_ev(KEY_Q))
	check("Q で回る", int(ed.map.objects[house].dir) == 1)
	# 高さ・浮かせる・大きさ
	var Ops = t.Ops
	check("高さを変えられる", Ops.set_value(ed, [house], "h", 30) == "" and ed.map.object_height(ed.map.objects[house]) == 30)
	check("浮かせられる", Ops.set_value(ed, [house], "lift", 20) == "" and ed.map.object_lift(ed.map.objects[house]) == 20)
	check("大きさを変えられる", Ops.set_value(ed, [house], "scale", 1.5, "大きさ") == "" and is_equal_approx(float(ed.map.objects[house].scale), 1.5))
	# 元に戻す：大きさの変更が1回で戻る
	ed.undo()
	check("元に戻すで1つ前に戻る", not ed.map.objects[house].has("scale"))
	# 種類の入れ替え
	var tree := _index_of("tree_round", Vector2i(10, 5))
	check("入れ替え（木→街灯）", Ops.replace(ed, [tree], "street_lamp") == "" and ed.map.objects[tree].id == "street_lamp")
	# 同じ種類をすべて選ぶ
	ed.begin_edit(); ed.place_object("tree_round", Vector2i(20, 20)); ed.end_edit("木")
	t.object_selection.keep(ed, [_index_of("tree_round", Vector2i(12, 5))])
	t.select_same()
	check("同じ種類をすべて選ぶ（2本）", t.object_selection.selected.size() == 2)
	# 写して貼る
	t.selection_key(_ev(KEY_C, false, true))
	check("Ctrl+C で写す", t.object_clipboard.size() == 2)
	ed._hover = Vector2i(3, 10)
	var before := _count("tree_round")
	t.selection_key(_ev(KEY_V, false, true))
	check("Ctrl+V でカーソルの所に貼る", _count("tree_round") == before + 2)
	check("貼った物を選んでいる", t.object_selection.selected.size() == 2)
	# 複製
	ed._hover = Vector2i(3, 2)
	t.selection_key(_ev(KEY_D, false, true))
	check("Ctrl+D で複製", _count("tree_round") == before + 4)
	# 消す
	t.selection_key(_ev(KEY_DELETE))
	check("Delete で消す", _count("tree_round") == before + 2 and t.object_selection.selected.is_empty())
	# 画面のキー入力の通り道でも届く（範囲の写しより先に物の操作が受け取る）
	t.object_selection.keep(ed, [_index_of("tree_round", Vector2i(20, 20))])
	var n0 := _count("tree_round")
	ed._unhandled_input(_ev(KEY_DELETE))
	check("キー入力の通り道で Delete が効く", _count("tree_round") == n0 - 1)
	# すべて選ぶ
	ed._unhandled_input(_ev(KEY_A, false, true))
	check("Ctrl+A ですべて選ぶ", t.object_selection.selected.size() == ed.map.objects.size())
	# 浮かせた物の移動は、物のあるマスへもできる
	ed.begin_edit(); ed.place_object("ad_balloon", Vector2i(20, 10)); ed.end_edit("気球")
	var b := _index_of("ad_balloon", Vector2i(20, 10))
	ed.begin_edit(); ed.place_object("tree_round", Vector2i(20, 20)); ed.end_edit("木")
	check("浮かせた物は、物のあるマスへも動かせる", Ops.move(ed, [b], Vector2i(0, 10)) == "")
	check("浮かせていない物は、物のあるマスへ動かせない", Ops.move(ed, [_index_of("street_lamp", Vector2i(10, 5))], Vector2i(2, 0)) != "")
	# 選ぶ対象を絞る：地面に描く物だけ
	ed.begin_edit(); ed.place_object("road", Vector2i(25, 25)); ed.place_object("road", Vector2i(26, 25)); ed.end_edit("道")
	t.object_selection.filter = 2
	t.selection_key(_ev(KEY_A, false, true))
	var only_decal: bool = t.object_selection.selected.size() == 2
	for k in t.object_selection.selected: only_decal = only_decal and ed.map.objects[k].id == "road"
	check("選ぶ対象を地面に描く物に絞れる", only_decal)
	t.object_selection.filter = 0
	# つかんでまとめて動かす（マウス）
	var lamp := _index_of("street_lamp", Vector2i(10, 5))
	t.object_selection.keep(ed, [lamp])
	t.group_drag_from = Vector2i(10, 5)
	ed._hover = Vector2i(10, 8)
	var up := InputEventMouseButton.new()
	up.ctrl_pressed = true
	up.button_index = MOUSE_BUTTON_LEFT
	up.pressed = false
	t.selection_pointer(up)
	check("つかんで動かせる", _index_of("street_lamp", Vector2i(10, 8)) >= 0)
	# 散らす道具の大きさのばらつき
	var sc = t.scatter
	sc.scale_jitter = 0.4
	sc.density = 1.0
	sc.gap = 0
	t.current = "tree_round"
	var n1 := ed.map.objects.size()
	ed.begin_edit()
	var cells: Array[Vector2i] = []
	for x in range(0, 6): for y in range(26, 30): cells.append(Vector2i(x, y))
	sc.begin()
	sc.apply(t, cells)
	ed.end_edit("散らす")
	var varied := false
	for k in range(n1, ed.map.objects.size()):
		if ed.map.objects[k].has("scale"): varied = true
	check("散らすとき大きさにばらつきが出る", varied)
	# 並びごと回す：横に並んだ2本の木が、縦の並びになる
	ed.begin_edit(); ed.place_object("tree_round", Vector2i(20, 2)); ed.place_object("tree_round", Vector2i(23, 2)); ed.end_edit("木")
	var pair := [_index_of("tree_round", Vector2i(20, 2)), _index_of("tree_round", Vector2i(23, 2))]
	check("並びごと回す", Ops.rotate_group(ed, pair, 1) == "" and _index_of("tree_round", Vector2i(20, 2)) >= 0 and _index_of("tree_round", Vector2i(20, 5)) >= 0)
	# 2×2 の家と街灯を一緒に回しても、足元の形が保たれる
	ed.begin_edit(); ed.place_object("town_house_blue", Vector2i(24, 12)); ed.place_object("street_lamp", Vector2i(27, 12)); ed.end_edit("組")
	var grp := [_index_of("town_house_blue", Vector2i(24, 12)), _index_of("street_lamp", Vector2i(27, 12))]
	var r: String = Ops.rotate_group(ed, grp, 1)
	var cells_ok := true
	if r == "":
		var hb: Dictionary = ed.map.objects[grp[0]]
		var lp: Dictionary = ed.map.objects[grp[1]]
		cells_ok = int(lp.y) > int(hb.y)
	check("家と街灯をまとめて回せる（%s）" % r, r == "" and cells_ok)
	# 裏返す：木は裏返り、絵も左右反対になる。保存にも残る
	var tr2 := _index_of("tree_round", Vector2i(20, 5))
	t.object_selection.keep(ed, [tr2])
	t.selection_key(_ev(KEY_F))
	check("F で裏返す", bool(ed.map.objects[tr2].get("flip", false)))
	var art_a: Image = ed.view._ob_art(ed.map.objects[tr2])[0]
	var plain: Dictionary = ed.map.objects[tr2].duplicate(); plain.erase("flip")
	var art_b: Image = ed.view._ob_art(plain)[0]
	var mirrored: Image = art_b.duplicate(); mirrored.flip_x()
	check("裏返した絵は左右反対", art_a.get_data() == mirrored.get_data())
	var saved_flip := false
	for o in ed.map.to_dict().objects:
		if o.id == "tree_round" and int(o.x) == 20 and int(o.y) == 5: saved_flip = bool(o.get("flip", false))
	check("裏返しは保存に残る", saved_flip)
	ed.begin_edit(); ed.place_object("stairs_stone", Vector2i(28, 15)); ed.end_edit("階段")
	check("向きのある物は裏返さない", Ops.flip(ed, [_index_of("stairs_stone", Vector2i(28, 15))]) != "")
	# 置いた物の一覧
	t._choose_mode(t.Mode.SELECT)
	await settle()
	var census: ItemList = ed.find_child("ObjectCensus", true, false)
	check("置いた物の一覧がある", census != null and census.item_count > 3)
	if census != null:
		for i in census.item_count:
			if census.get_item_metadata(i) == "street_lamp":
				census.select(i)
				census.item_selected.emit(i)
		var all_lamps: bool = t.object_selection.selected.size() == _count("street_lamp")
		check("一覧を押すとその種類をすべて選ぶ", all_lamps and _count("street_lamp") > 0)
	if OS.get_environment("SHOT") != "":
		ed.set_view_mode("iso")
		ed.set_zoom_scale(2.0)
		var h := -1
		for k in ed.map.objects.size(): if ed.map.objects[k].id == "town_house_red": h = k
		ed.look_at_cell(Vector2(ed.map.objects[h].x, ed.map.objects[h].y))
		t.object_selection.keep(ed, [h])
		t._inspector_key = [null]
		t._update_selection_details()
		t.group_drag_from = Vector2i(ed.map.objects[h].x, ed.map.objects[h].y)
		ed._hover = t.group_drag_from + Vector2i(0, 3)
		for i in 6: await settle()
		ed.queue_redraw()
		await settle()
		ed.get_viewport().get_texture().get_image().save_png("/tmp/shot_ops.png")
		t.group_drag_from = Vector2i(-1, -1)
	finish("選んだ物への操作")

func _ev(code: int, shift := false, ctrl := false) -> InputEventKey:
	var k := InputEventKey.new()
	k.keycode = code
	k.pressed = true
	k.shift_pressed = shift
	k.ctrl_pressed = ctrl
	return k
