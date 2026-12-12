# 物の名前の欄（#1436 段階③a）。見出し・例の文と、本物のマウス・キー入力で名前が付くことを確かめる。
extends SceneTree

const MapData := preload("res://scripts/battle_map.gd")
var ok := 0
var ng := 0


func check(label: String, passed: bool) -> void:
	if passed:
		ok += 1
	else:
		ng += 1
	print("OK " if passed else "NG ", label)


func _mouse(pos: Vector2, pressed: bool) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = pressed
	e.position = pos
	e.global_position = pos
	root.push_input(e)


func _key(code: Key, text := "") -> void:
	for down in [true, false]:
		var e := InputEventKey.new()
		e.keycode = code
		e.physical_keycode = code
		e.pressed = down
		if down and not text.is_empty():
			e.unicode = text.unicode_at(0)
		root.push_input(e)


func _initialize() -> void:
	await process_frame
	var ed = load("res://scenes/editor.tscn").instantiate()
	root.add_child(ed)
	for i in 4:
		await process_frame
	ed.replace_map(MapData.blank_dict(32, 24), false)
	ed.set_mode("object")
	var tool = ed.tools[ed.tool_i]
	tool._choose_mode(tool.Mode.SELECT)
	ed.begin_edit()
	ed.place_object("tree_round", Vector2i(5, 5))
	ed.end_edit("試験の準備")
	tool.object_selection.keep(ed, [0])
	tool._update_selection_details()
	for i in 3:
		await process_frame
	var field: LineEdit = tool._inspector.find_child("ObjectEventName", true, false)
	check("名前の欄がある", field != null)
	if field != null:
		check("例の文は「例：北の門（空欄でも可）」", field.placeholder_text == "例：北の門（空欄でも可）")
		var heading := false
		for l in tool._inspector.find_children("*", "Label", true, false):
			if l.text == "名前（イベント・勝ち条件で使う）":
				heading = true
		check("見出しは「名前（イベント・勝ち条件で使う）」", heading)
		# 欄が画面の外にあるので、横の巻き取り枠を欄の位置まで送ってからクリックする（画面の送りだけで、値は入れない）。
		var n: Node = field
		while n != null and not n is ScrollContainer:
			n = n.get_parent()
		if n != null:
			(n as ScrollContainer).ensure_control_visible(field)
		for i in 3:
			await process_frame
		# 画面の縮小（ウィンドウと基準の大きさの比）を掛けて、本物のクリックと同じ位置にする。
		var center: Vector2 = root.get_final_transform() * field.get_global_rect().get_center()
		var move := InputEventMouseMotion.new()
		move.position = center
		move.global_position = center
		root.push_input(move)
		await process_frame
		_mouse(center, true)
		_mouse(center, false)
		await process_frame
		var focus := root.gui_get_focus_owner()
		check("クリックで欄に入力の焦点が来る", focus == field)
		for ch in "北の門":
			_key(KEY_NONE, ch)
			await process_frame
		check("文字キーで欄に「北の門」が入る", is_instance_valid(field) and field.text == "北の門")
		_key(KEY_ENTER)
		await process_frame
		check("Enter で物の名前が付く", ed.map.object_by_event_name("北の門").get("x", -1) == 5)
	ed.queue_free()
	for i in 3:
		await process_frame
	print("物の名前の欄：成功 %d、失敗 %d" % [ok, ng])
	quit(int(ng > 0))
