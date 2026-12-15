extends "res://tests/editor_issue_1645_ctrl_selection.gd"


func _drag_box(start: Vector2, finish: Vector2, capture: String = "") -> void:
	_button(start, true, true, false, true)
	var motion := InputEventMouseMotion.new()
	motion.position = _timeline.get_global_transform_with_canvas() * finish
	motion.global_position = motion.position
	motion.button_mask = MOUSE_BUTTON_MASK_LEFT
	motion.ctrl_pressed = true
	motion.shift_pressed = true
	root.push_input(motion, true)
	_check(_timeline._box_from != Vector2.INF and not _timeline._box_range, "矩形を表示")
	if not capture.is_empty():
		await process_frame
		await RenderingServer.frame_post_draw
		var pos := Vector2i(_timeline.get_global_transform_with_canvas().origin.round())
		root.get_texture().get_image().get_region(Rect2i(pos, Vector2i(650, 120))).save_png(capture)
	_button(finish, false, true, false, true)


func _run() -> void:
	root.gui_embed_subwindows = true
	root.mode = Window.MODE_WINDOWED
	var fit := root.get_node("ScreenFit")
	if root.size_changed.is_connected(fit.fit):
		root.size_changed.disconnect(fit.fit)
	var capture := OS.get_environment("VAHREN_BAND_CAPTURE")
	for extent in [Vector2i(1920, 1080), Vector2i(1366, 768)]:
		root.size = extent
		root.content_scale_size = extent
		_board = Board.new()
		root.add_child(_board)
		_board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		var tracks := []
		for data in [["a",1,40,99], ["b",1,140,199], ["c",1,240,299], ["d",2,80,159], ["e",2,200,259], ["f",2,300,379]]:
			tracks.append({"id":data[0], "kind":"text", "layer":data[1], "start":data[2]/60.0, "end":(data[3]+1)/60.0, "properties":{"text":data[0]}})
		_board.edit_shot({"duration":10.0, "layer_order":"free", "tracks":tracks})
		_timeline = _board._timeline
		await process_frame
		await process_frame
		_timeline.set_scale_level(18)
		_timeline.scroll_to_time(0)
		await process_frame
		var start := _point(1, 20.0/60)
		var end := _point(2, 165.0/60)
		var f := _point(2, 330.0/60)
		var original: Dictionary = _board.shot.duplicate(true)
		var history: Dictionary = _board.get_edit_history()
		_click(f, false)
		await _drag_box(start, end, capture if extent.x == 1920 else "")
		_targets("abd")
		_click(f, false)
		await _drag_box(_point(2, 175.0/60), start)
		_targets("abd")
		_click(f, false)
		await _drag_box(Vector2(48, start.y), Vector2(48, end.y))
		_targets("abcdef")
		_click(f, false)
		_click(f)
		await _drag_box(start, end)
		_targets("abdf")
		_check(_board.shot == original and _board.get_edit_history() == history, "選択だけでは帯や履歴を変更しない")
		_board.free()
	print("Ctrl＋Shift矩形 成功 ", _passed, " 失敗 ", _failed)
	quit(int(_failed > 0))
