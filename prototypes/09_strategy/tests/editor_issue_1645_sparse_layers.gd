extends "res://tests/editor_issue_1645_layer_edge_scroll.gd"


func _run() -> void:
	const Layers := preload("res://scripts/strategy/cutscene_layers.gd")
	_check(not Layers.valid_value(100000.5) and not Layers.valid_value(131072.5), "段番号は整数")
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(1920, 1080)
	await _settle()
	root.add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var scroll := board._timeline_scroll
	line = board._timeline
	scroll.custom_minimum_size.y = 321
	var path := OS.get_environment("VAHREN_BAND_CAPTURE")
	for extent in [Vector2i(1920, 1080), Vector2i(1366, 768)]:
		root.size = extent
		board.edit_shot({"duration": 8.0, "layer_order": "free", "tracks": [
			{"id": "gate", "kind": "text", "layer": 100000, "start": 1.0, "end": 4.0, "properties": {"text": "霧の渡し場"}}]})
		await _settle()
		scroll.scroll_vertical = 9999999
		await _settle()
		_check(line.rows.size() == 100003 and line.rows.occupied().size() == 1, "10万段に帯1本")
		_check(scroll.scroll_vertical == 99994 * 32, "先頭は99995段")
		var edge := Vector2(_grab(100000).x, scroll.size.y - 6)
		await _drag(edge)
		_check(line._band_layer == 100003, "10万3段へ案内")
		_mouse(edge, false, MOUSE_BUTTON_LEFT)
		await _settle()
		scroll.scroll_vertical = 9999999
		await _settle()
		print(extent, " 先頭 ", scroll.scroll_vertical / 32.0 + 1, " 帯 ", board.shot.tracks[0].layer, " 最終 ", line.rows.last_layer())
		_check(board.shot.tracks[0].layer == 100003 and line.rows.size() == 100006, "下に3段")
		_check(scroll.scroll_vertical == 99997 * 32, "先頭は99998段")
		if not path.is_empty():
			root.get_texture().get_image().save_png(path if extent.x == 1920 else path.get_basename() + "-small.png")
		board.undo_edit()
		await _settle()
		_check(board.shot.tracks[0].layer == 100000 and line.rows.size() == 100003, "元に戻す")
		line._expanded["gate"] = true
		line.sync_rows()
		line.refresh_height()
		await _settle()
		var extra: int = line.rows.property_count()
		_check(extra > 0 and line.layer_slot(100000) == 99999 and line.layer_slot(100001) == 100000 + extra, "項目行を数えない")
		_check(line.rows.at(100000).layer == 100000 and line.rows.at(100000 + extra).layer == 100001, "項目行の前後")
		line._expanded.clear()
		var box := Rect2(0, line.HEADER, line.size.x, 100000 * line.row_height)
		_check(line._boxed_ids(box, true) == {"gate": true}, "10万段の範囲選択")
		box.size.y -= line.row_height
		_check(line._boxed_ids(box, true).is_empty(), "範囲の直後は含めない")
	board.free()
	print("遠い段 成功 %d 失敗 %d" % [passed, failed])
	quit(int(failed > 0))
