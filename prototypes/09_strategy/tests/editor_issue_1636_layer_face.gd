extends "res://tests/editor_issue_1636_marker_layer.gd"


func _press(control: Control) -> void:
	for down in [true, false]:
		var click := InputEventMouseButton.new()
		click.position = control.get_global_rect().get_center()
		click.global_position = click.position
		click.pressed = down
		click.button_index = MOUSE_BUTTON_LEFT
		root.push_input(click, true)
	await _settle()


func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	var fit := root.get_node("ScreenFit")
	if root.size_changed.is_connected(fit.fit):
		root.size_changed.disconnect(fit.fit)
	for extent in [Vector2i(1920,1080), Vector2i(1366,768)]:
		root.size = extent
		root.content_scale_size = extent
		await _settle()
		var board := Board.new()
		root.add_child(board)
		board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		board.edit_shot({"duration":8.0,"layer_order":"free","tracks":[]})
		var panel := board._layer_panel
		panel.show_layer(1)
		await _settle()
		var parent := panel.get_parent()
		while parent and not parent is HSplitContainer:
			parent = parent.get_parent()
		if parent and extent.y == 1080:
			parent.split_offset += int(panel.size.x) - 596
			await _settle()
			_check(panel.size.x == 596, "実機と同じ幅")
		var start := panel.global_position
		var capture := OS.get_environment("VAHREN_BAND_CAPTURE")
		var frame := root.get_texture().get_image()
		if not capture.is_empty():
			frame.get_region(Rect2i(panel.get_global_rect())).save_png(capture.replace(".png", "-%d.png" % extent.y))
		_check(panel._title.text == "Layer1" and panel._title.global_position.x == start.x + 24, "見出し")
		var index := 0
		var first: Control = panel._fields.X.get_parent().get_child(0).get_child(0)
		_check(first.size == Vector2(96,22), "項目名の寸法")
		for key: String in ["X","Y","音量","左右"]:
			var value: Control = panel._fields[key]
			var at: Vector2 = value.bar.global_position - start
			_check(value._display_number() == ["0","0","100.0","0.0"][index], key + " 桁")
			_check(at == Vector2(119, [54,78,126,150][index]) and value.bar.size.y == 22, key + " 位置 %s %s" % [at,value.bar.size])
			index += 1
		var x: Control = panel._fields.X
		_check(frame.get_pixelv(Vector2i(start)+Vector2i(121,60)).to_html(false) == "606060", "枠なしの数値欄")
		var hover := InputEventMouseMotion.new()
		hover.position = x.bar.get_global_rect().get_center()
		hover.global_position = hover.position
		root.push_input(hover, true)
		for down in [true, false]:
			var right := InputEventMouseButton.new()
			right.position = hover.position
			right.global_position = hover.position
			right.button_index = MOUSE_BUTTON_RIGHT
			right.pressed = down
			root.push_input(right, true)
		await _settle()
		var popup := board.find_child("StoryLayerPanelMenu", true, false) as PopupMenu
		_check(popup != null and popup.visible and popup.get_item_text(0) == "オプション", "Xの右クリック")
		if popup:
			popup.hide()
			await _settle()
		await _press(x.strip.get_child(2))
		_check(x.value == 1, "＋")
		await _press(x.bar)
		_check(x.get_line_edit().has_focus(), "整数の直接入力")
		x.get_line_edit().text = "27"
		x.get_line_edit().release_focus()
		await _settle()
		_check(x.value == 27, "整数確定")
		panel.show_layer(2)
		_check(x.value == 0, "別の段")
		panel.show_layer(1)
		_check(x.value == 27, "元の段")
		# show_layer はパネルを組み直すので、現在の分割を取得し直す。
		await _settle()
		parent = panel.get_parent()
		while parent and not parent is HSplitContainer:
			parent = parent.get_parent()
		if parent:
			parent.split_offset += int(panel.size.x) - 232
			await _settle()
		_check(panel.size.x <= 234 and panel.size.x >= 230, "狭幅 %s" % panel.size.x)
		var sound: Control = panel._fields["音量"]
		await _press(sound.strip.get_child(0))
		_check(sound._display_number() == "99.9", "狭幅で音量を下げる")
		await _press(panel._lock.get_parent().get_child(-1))
		_check(not panel.visible, "閉じる")
		board.free()
	print("レイヤー設定 成功 %d 失敗 %d" % [passed,failed])
	quit(int(failed > 0))
