extends "res://tests/editor_issue_1645_layer_scroll.gd"


func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(1920, 1080)
	await _settle()
	root.add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	board.edit_shot({"duration": 8.0, "layer_order": "free", "tracks": [
		{"id": "first", "kind": "text", "layer": 1, "start": 4.0, "end": 6.0, "properties": {"text": "一"}},
		{"id": "a", "kind": "text", "layer": 2, "start": 0.0, "end": 2.0, "properties": {"text": "二"}},
		{"id": "b", "kind": "text", "layer": 2, "start": 3.0, "end": 5.0, "properties": {"text": "後半"}},
		{"id": "third", "kind": "text", "layer": 3, "start": 2.0, "end": 3.0, "properties": {"text": "三"}},
		{"id": "fourth", "kind": "text", "layer": 4, "start": 5.0, "end": 7.0, "properties": {"text": "四"}},
		{"id": "lower", "kind": "text", "layer": 97, "start": 7.0, "end": 8.0, "properties": {"text": "下段"}}]})
	line = board._timeline
	board.select_track(1)
	board.seek(1.0)
	await _settle()
	var before := board.shot.duplicate(true)
	var history: int = board.get_edit_history().position
	var scroll := board._timeline_scroll
	for extent in [Vector2i(1920, 1080), Vector2i(1366, 768)]:
		root.size = extent
		line.fit_view()
		scroll.scroll_vertical = 0
		await _settle()
		var path := OS.get_environment("VAHREN_BAND_CAPTURE")
		if not path.is_empty() and extent.x == 1920:
			root.get_texture().get_image().save_png(path.get_basename() + "-normal.png")
		var name_point := Vector2(40, 120)
		var original: int = line.scale_level()
		await _ctrl_drag(name_point, Vector2(0, 20))
		_check(line.row_height == 48 and line.scale_level() == original, "段名で高さ大")
		_check(line.custom_minimum_size.y == line.HEADER + 48 * line.rows.size(), "全体の高さ")
		_check(line._row_at(Vector2(40, 33 + 48 * 3)) == 3, "段名の境界")
		_check(line._hover_at(Vector2(line.pixel(1), 33 + 48 * 2 - 4)) == 1, "広げた帯の下端を取得")
		var point := Vector2(line.pixel(2.0), 112)
		var anchor: float = line.time_at(point.x)
		await _ctrl_drag(point, Vector2(32, 17))
		_check(line.scale_level() == original + 2 and line.row_height == 48, "編集面で2段階拡大")
		_check(absf(line.time_at(point.x) - anchor) < 0.001, "押下時刻を維持")
		_check(scroll.scroll_vertical == 0 and board.find_child("StoryLayerMenu", true, false) == null, "右メニューを抑制")
		print(extent, scroll.global_position, scroll.size)
		if not path.is_empty():
			root.get_texture().get_image().save_png(path if extent.x == 1920 else path.get_basename() + "-small.png")
		await _ctrl_drag(point, Vector2(-32, 0))
		_check(line.scale_level() == original, "左ドラッグで縮小")
		await _ctrl_drag(name_point, Vector2(0, -36))
		_check(line.row_height == 24 and line.band_height == 18, "段名で高さ小")
		if not path.is_empty() and extent.x == 1920:
			root.get_texture().get_image().save_png(path.get_basename() + "-compact.png")
		_mouse(name_point, true)
		_move(name_point - Vector2(0, 48))
		await _settle()
		_mouse(name_point - Vector2(0, 48), false)
		_check(scroll.scroll_vertical == 48, "変更後の通常右ドラッグは2段")
		await _ctrl_drag(name_point, Vector2(0, 20))
		_check(line.row_height == 32 and scroll.scroll_vertical == 64, "高さ変更で先頭の段を維持")
		_check(board.shot == before and board.get_edit_history().position == history and board.time == 1.0, "作品・履歴・時刻を維持")
	board.edit_shot({"duration": 0.5, "tracks": []})
	line.fit_view()
	await _settle()
	await _ctrl_drag(Vector2(260, 90), Vector2(16, 0))
	_check(line._scale_level == -1 and line._visible_duration() == 0.5, "短い場面の全体表示を逆に縮小しない")
	await _ctrl_drag(Vector2(260, 90), Vector2(-16, 0))
	_check(line._scale_level >= 0 and line._visible_duration() > 0.5, "短い場面を左に縮小")
	board.free()
	print("レイヤー拡縮 成功 %d 失敗 %d" % [passed, failed])
	quit(int(failed > 0))


func _ctrl_drag(start: Vector2, delta: Vector2) -> void:
	var transform := board._timeline_scroll.get_global_transform_with_canvas()
	for down in [true, false]:
		var point := transform * (start if down else start + delta)
		var motion := InputEventMouseMotion.new()
		motion.position = point
		motion.global_position = point
		motion.ctrl_pressed = true
		if not down:
			motion.button_mask = MOUSE_BUTTON_MASK_RIGHT
			motion.relative = delta
		root.push_input(motion, true)
		await _settle()
		var click := InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_RIGHT
		click.position = point
		click.global_position = point
		click.ctrl_pressed = true
		click.pressed = down
		click.button_mask = MOUSE_BUTTON_MASK_RIGHT if down else 0
		root.push_input(click, true)
		await _settle()
