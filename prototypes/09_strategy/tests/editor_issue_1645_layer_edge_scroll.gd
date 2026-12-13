extends "res://tests/editor_issue_1645_layer_scroll.gd"


func _drag(point: Vector2) -> void:
	var e := InputEventMouseMotion.new()
	e.position = board._timeline_scroll.get_global_transform_with_canvas() * point
	e.global_position = e.position
	e.button_mask = MOUSE_BUTTON_MASK_LEFT
	root.push_input(e, true)
	await _settle()


func _grab(layer: int) -> Vector2:
	var at := Vector2(line.pixel(2.0), line.HEADER + (line.layer_slot(layer) + 0.5) * line.row_height - line._scroll_y())
	_mouse(at, true, MOUSE_BUTTON_LEFT)
	_check(line._band_row == 0, "つかむ Layer%d" % layer)
	return at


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
		board.edit_shot({"duration": 8.0, "layer_order": "free", "tracks": [
			{"id": "gate", "kind": "text", "layer": 100, "start": 1.0, "end": 4.0, "properties": {"text": "霧の渡し場"}}]})
		await _settle()
		scroll.scroll_vertical = 99999
		await _settle()
		var start := scroll.scroll_vertical
		var before := board.shot.duplicate(true)
		var history: int = board.get_edit_history().position
		var point := _grab(100)
		var edge := Vector2(point.x, scroll.size.y - 6)
		await _drag(edge)
		_check(line._band_layer == 103, "最下段を指す")
		print("端 ", start, " → ", scroll.scroll_vertical, " 行 ", line.rows.size(), " 上限 ", scroll.get_v_scroll_bar().max_value - scroll.get_v_scroll_bar().page)
		_check(scroll.scroll_vertical == start + 32, "下端で1行送る")
		var held := scroll.scroll_vertical
		await _settle()
		_check(scroll.scroll_vertical == held, "静止中は送らない")
		await _drag(edge + Vector2(1, 0))
		_check(line._band_layer == 104 and line.rows.size() >= 107, "下端で動かし続けると仮行へ")
		_check(board.shot == before and history == board.get_edit_history().position, "仮の移動で作品と履歴を維持")
		var esc := InputEventKey.new()
		esc.keycode = KEY_ESCAPE
		esc.pressed = true
		root.push_input(esc, true)
		_mouse(edge, false, MOUSE_BUTTON_LEFT)
		await _settle()
		_check(line.rows.size() == 103 and board.shot == before, "取消で元の行数")
		for layer in [100, 103]:
			scroll.scroll_vertical = 99999
			await _settle()
			_grab(layer)
			await _drag(edge)
			_check(line._band_layer == layer + 3, "下端のガイド")
			_mouse(edge, false, MOUSE_BUTTON_LEFT)
			await _settle()
			_check(board.shot.tracks[0].layer == layer + 3 and line.rows.size() == layer + 6, "確定先と下の3段")
		_check(board.get_edit_history().position == history + 2, "ドラッグ2回だけ履歴に入る")
		if not path.is_empty():
			root.get_texture().get_image().save_png(path if extent.x == 1920 else path.get_basename() + "-small.png")
		scroll.scroll_vertical = 99999
		await _settle()
		_grab(106)
		var top := Vector2(point.x, line.HEADER + 5)
		var old := scroll.scroll_vertical
		await _drag(top)
		_check(scroll.scroll_vertical == old - 32, "上端で1行戻す")
		var guide: int = line._band_layer
		_mouse(top, false, MOUSE_BUTTON_LEFT)
		await _settle()
		_check(board.shot.tracks[0].layer == guide, "上方向もガイドに確定")
		scroll.scroll_vertical = 99999
		await _settle()
		_grab(guide)
		for n in 5:
			await _drag(edge + Vector2(n % 2, 0))
		var destination: int = line._band_layer
		_check(destination > guide + 3, "一度のドラッグで元の最下段を越える")
		_mouse(edge, false, MOUSE_BUTTON_LEFT)
		await _settle()
		_check(board.shot.tracks[0].layer == destination and line.rows.size() == destination + 3, "仮行への確定と空き3段")
		board.undo_edit()
		await _settle()
		_check(board.shot.tracks[0].layer == guide, "一度で元の段へ戻す")
	board.free()
	print("帯の端スクロール 成功 %d 失敗 %d" % [passed, failed])
	quit(int(failed > 0))
