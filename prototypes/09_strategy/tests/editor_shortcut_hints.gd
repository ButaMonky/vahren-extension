extends "res://tests/editor_gimp_keys.gd"

func send_arrow(code: Key, echo := false, dedicated := false) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.pressed = true
	event.echo = echo
	event.ctrl_pressed = dedicated
	event.alt_pressed = dedicated
	root.push_input(event, true)

func _initialize() -> void:
	await settle()
	temp_dir = OS.get_temp_dir().path_join("shortcut-hints-%d" % OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(temp_dir)
	await start_editor()
	await fresh_map()
	for current_mode: String in ["height", "terrain"]:
		ed.set_mode(current_mode)
		await settle()
		var menu := get_popup("選択")
		for pair in [["すべて選択",KEY_MASK_CTRL | KEY_A],["選択の解除",KEY_MASK_CTRL | KEY_MASK_SHIFT | KEY_A],["選択範囲の反転",KEY_MASK_CTRL | KEY_I],["クイックマスク",KEY_MASK_SHIFT | KEY_Q]]:
			var row := index_of(menu, pair[0])
			check(current_mode + " " + pair[0], menu.get_item_accelerator(row) == pair[1] and menu.get_item_tooltip(row).contains(OS.get_keycode_string(pair[1])))
		check("キーのない項目は空欄", menu.get_item_accelerator(index_of(menu,"穴の削除")) == 0)
		await settle()
		if current_mode == "height":
			await RenderingServer.frame_post_draw
			menu.get_texture().get_image().save_png("user://shortcut-menu.png")
		menu.hide()
		var views := get_popup("表示")
		check("等倍はモードに応じたキー", views.get_item_accelerator(index_of(views,"1:1")) == (KEY_1 if current_mode == "height" else KEY_MASK_ALT | KEY_1))
		views.hide()
		var button := ed._height_ui.options.get_parent().find_child("Group_brush",true,false) as Button
		if not button: button = ed.find_child("Group_brush",true,false) as Button
		check("道具の説明に筆のキー", button != null and button.tooltip_text.contains("（P）"))
		if button:
			button.pressed.emit()
			button.grab_focus()
		var before := ed.camera.position
		send_arrow(KEY_RIGHT)
		var after := ed.camera.position
		send_arrow(KEY_RIGHT, true)
		check("道具を選んだ直後も右矢印の押下と長押しで連続移動", after.x > before.x and ed.camera.position.x > after.x)
	ed.split_view.set_enabled(true)
	ed.split_view.set_linked(false)
	for kind: String in ["top", "iso"]:
		ed.split_view.activate_kind(kind)
		await settle()
		var before := ed.split_view.center(kind)
		var other := "iso" if kind == "top" else "top"
		var idle := ed.split_view.center(other)
		send_arrow(KEY_UP)
		await settle()
		check("2画面で操作中の画面だけ移動 " + kind, not before.is_equal_approx(ed.split_view.center(kind)) and idle.is_equal_approx(ed.split_view.center(other)))
	ed._height_ui.select_tool("move")
	var before := ed.camera.position
	send_arrow(KEY_LEFT, false, true)
	check("移動道具でも専用キーで画面移動", ed.camera.position.x < before.x)
	var field := LineEdit.new()
	ed._ui.add_child(field)
	field.text = "地形"
	field.grab_focus()
	before = ed.camera.position
	send_arrow(KEY_RIGHT)
	send_arrow(KEY_RIGHT, false, true)
	check("文字入力中は地図を動かさない", ed.camera.position == before)
	ed.queue_free()
	await settle()
	DirAccess.remove_absolute(temp_dir)
	print("キー表示と画面移動：成功 %d、失敗 %d" % [ok,ng])
	quit(int(ng>0))
