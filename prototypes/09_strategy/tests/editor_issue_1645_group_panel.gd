extends "res://tests/editor_issue_1645_layer_view_menu.gd"


func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	root.gui_embed_subwindows = true
	var fit := root.get_node("ScreenFit")
	if root.size_changed.is_connected(fit.fit):
		root.size_changed.disconnect(fit.fit)
	var board := Board.new()
	root.add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var path := OS.get_environment("VAHREN_BAND_CAPTURE")
	for extent in [Vector2i(1920, 1080), Vector2i(1366, 768)]:
		root.size = extent
		root.content_scale_size = extent
		await _settle()
		var tracks := []
		for kind in ["group_control","camera_control","time_control_object","image_composite","text"]:
			tracks.append({"id":kind, "kind":kind, "layer":tracks.size()+1, "start":0.0, "end":4.0, "properties":{}})
		tracks.back().properties.text = "霧の渡し場"
		board.edit_shot({"duration":6.0, "layer_order":"free", "tracks":tracks})
		board.select_track(0)
		await _settle()
		var panel := board._inspector
		var rows: Dictionary = board._property_rows
		_check(panel.master.text == "グループ制御" and not panel.groups.has("drawing"), "制御帯の見出し")
		var visible := []
		for prop: String in rows:
			if rows[prop].input.is_visible_in_tree():
				visible.append(rows[prop].caption.text)
		_check(visible == ["X","Y","Z","X軸回転","Y軸回転","Z軸回転","拡大率","対象レイヤー数"], "順序 " + str(visible))
		_check(rows.layers.input._display_number() == "0" and rows.scale.input._display_number() == "100.000" and rows.x.input._display_number() == "0.00", "整数と桁数")
		_check(rows.layers.input.max_value == 1000 and rows.rotation_y.input.step == 0.01, "刻みと範囲")
		rows.layers.input._button("+")
		rows.scale.input._button("+")
		await _settle()
		_check(board._property_rows.layers.input._display_number() == "1" and board._property_rows.scale.input._display_number() == "100.001", "最小単位の増加")
		board._property_rows.rotation_x.input.value = 30.25
		await _settle()
		_check(board._current().properties.get("rotation_x") == 30.25 and board.Cuts.validate(board.shot).is_empty(), "X軸回転を編集")
		if path:
			root.get_texture().get_image().save_png(path if extent.x == 1920 else path.get_basename()+"-small.png")
		_check(board.undo_edit(), "取消")
		await _settle()
		_check(board._property_rows.rotation_x.input.value == 0.0, "X軸回転の復元")
		board._show_aux_bars(true)
		await _settle()
		_check(board._property_rows.opacity.input.is_visible_in_tree(), "補助表示で透明度")
		board._show_aux_bars(false)
		panel.groups.object.button.pressed.emit()
		await _settle()
		_check(not board._property_rows.x.input.is_visible_in_tree() and not board._property_rows.layers.input.is_visible_in_tree(), "まとめて閉じる")
		for i in [1,2,3,4]:
			board.select_track(i)
			await _settle()
			rows = board._property_rows
			if i < 4:
				_check(rows.layers.input._display_number() == "0" and rows.layers.input.max_value == 1000, "対象レイヤー数 " + str(i))
			if i == 1:
				_check(rows.target_layer.input._display_number() == "0" and rows.focus_layer.input._display_number() == "0", "目標と焦点は整数")
			if i == 2:
				_check(rows.position.input._display_number() == "0.000" and rows.frame_drop.input._display_number() == "0" and rows.repeat.input._display_number() == "0", "位置と整数欄")
			if i == 4:
				_check(panel.master.text.contains("標準描画") and rows.x.input._display_number().ends_with(".00"), "テキストは標準描画")
	board.free()
	print("グループ制御パネル 成功 %d 失敗 %d" % [passed, failed])
	quit(int(failed > 0))
