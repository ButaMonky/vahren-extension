extends "res://tests/editor_issue_1645_layer_edge_scroll.gd"


func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(1920, 1080)
	await _settle()
	root.add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var scroll := board._timeline_scroll
	line = board._timeline
	var path := OS.get_environment("VAHREN_BAND_CAPTURE")
	for extent in [Vector2i(1920, 1080), Vector2i(1366, 768)]:
		root.size = extent
		scroll.custom_minimum_size.y = 175
		board.edit_shot({"duration": 8.0, "layer_order": "free", "tracks": []})
		await _settle()
		for step in [-1, 1, 1, -1]:
			line._view_drag.step_height(line, step)
			await _settle()
			scroll.scroll_vertical = 99999
			await _settle()
			_check(line.rows.size() == ceili((scroll.size.y - line.HEADER) / line.row_height), "行高に追従")
			_check(scroll.scroll_vertical == 0 and board.shot.tracks.is_empty(), "空のまま余分に送らない")
		var original: int = line.rows.size()
		scroll.custom_minimum_size.y = 321
		await _settle()
		print(extent, " ", scroll.size, " 行 ", original, " → ", line.rows.size())
		_check(line.rows.size() == 9 and original < 9, "パネルを広げる")
		var shot := {"duration": 8.0, "layer_order": "free", "tracks": [
			{"id": "gate", "kind": "text", "layer": 1, "start": 1.0, "end": 4.0, "properties": {"text": "霧の渡し場"}}]}
		board.edit_shot(shot)
		await _settle()
		var label := Vector2(45, line.HEADER + 16)
		_mouse(label, true, MOUSE_BUTTON_LEFT)
		await _drag(label + Vector2(0, 32))
		_check(line._order_drag and line.rows.size() == 9, "段名を移動中も空き行を表示")
		await _drag(label)
		_mouse(label, false, MOUSE_BUTTON_LEFT)
		await _settle()
		_check(not line._order_drag and line.rows.size() == 9 and board.shot.tracks[0].layer == 1, "元に戻して離す")
		if not path.is_empty() and extent.x == 1920:
			root.get_texture().get_image().save_png(path.get_basename() + "-initial.png")
		shot.tracks[0].layer = 8
		board.edit_shot(shot)
		await _settle()
		scroll.scroll_vertical = 99999
		await _settle()
		_check(line.rows.size() == 11 and scroll.scroll_vertical == 64, "Layer8で3～11")
		var edge := Vector2(_grab(8).x, scroll.size.y - 6)
		await _drag(edge)
		_mouse(edge, false, MOUSE_BUTTON_LEFT)
		await _settle()
		scroll.scroll_vertical = 99999
		await _settle()
		_check(board.shot.tracks[0].layer == 11 and line.rows.size() == 14 and scroll.scroll_vertical == 160, "Layer11で6～14")
		if not path.is_empty():
			root.get_texture().get_image().save_png(path if extent.x == 1920 else path.get_basename() + "-small.png")
		board.undo_edit()
		await _settle()
		_check(line.rows.size() == 11, "取り消して縮小")
		board.redo_edit()
		await _settle()
		_check(line.rows.size() == 14, "やり直して拡張")
		board.edit_shot({"duration": 8.0, "layer_order": "free", "tracks": []})
		scroll.custom_minimum_size.y = 175
		await _settle()
		_check(line.rows.size() == original and scroll.scroll_vertical == 0, "元の高さに戻す")
	board.free()
	print("表示レイヤー 成功 %d 失敗 %d" % [passed, failed])
	quit(int(failed > 0))

