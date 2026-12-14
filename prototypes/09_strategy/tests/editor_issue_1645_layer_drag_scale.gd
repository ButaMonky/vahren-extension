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
		var name_point := Vector2(40, line.HEADER + 113)
		var original: int = line.scale_level()
		await _ctrl_drag(name_point, Vector2(0, 20))
		_check(line.row_height == 38 and line.scale_level() == original, "段名で高さ大")
		# 末尾の空き段が一部だけ見える場合も、先頭は行境界に置く。
		var visible := ceili((scroll.size.y - 33) / 38.0)
		var travel := (100 - visible) * 38
		_check(line.rows.size() == 100 and line.custom_minimum_size.y == scroll.size.y + travel, "表示領域と全体の高さ")
		scroll.scroll_vertical = 99999
		await _settle()
		_check(scroll.scroll_vertical == travel, "最下部まで整数行で送る")
		var edge := Vector2(130, scroll.scroll_vertical + scroll.size.y - 1)
		_check(line._row_data(edge).get("layer", 0) == 100, "下端の最終段を指せる")
		scroll.scroll_vertical = 0
		await _settle()
		_check(line._row_at(Vector2(40, 33 + 38 * 3)) == 3, "段名の境界")
		_check(line._hover_at(Vector2(line.pixel(1), 33 + 38 * 2 - 4)) == 1, "広げた帯の下端を取得")
		var point := Vector2(line.pixel(2.0), 112)
		var initial_px: float = line.pixel(2.0)
		await _ctrl_drag(point, Vector2(32, 17))
		_check(line.pixel(2.0) > initial_px and line.row_height == 38, "編集面のみ拡大")
		_check(absf(line.pixel(2.0) - initial_px - 32) < 0.1 and line._view_start == 0, "押した時刻がポインターに追従")
		_check(scroll.scroll_vertical == 0 and board.find_child("StoryLayerMenu", true, false) == null, "右メニューを抑制")
		print(extent, scroll.global_position, scroll.size)
		if not path.is_empty():
			root.get_texture().get_image().save_png(path if extent.x == 1920 else path.get_basename() + "-small.png")
		await _ctrl_drag(point + Vector2(32, 0), Vector2(-32, 0))
		_check(line.scale_level() == original, "左ドラッグで縮小")
		await _ctrl_drag(name_point, Vector2(0, -64))
		_check(line.row_height == 24 and line.band_height == 18, "段名で高さ小")
		if not path.is_empty() and extent.x == 1920:
			root.get_texture().get_image().save_png(path.get_basename() + "-compact.png")
		_mouse(name_point, true)
		_move(name_point - Vector2(0, 48))
		await _settle()
		_mouse(name_point - Vector2(0, 48), false)
		_check(scroll.scroll_vertical == 48, "変更後の通常右ドラッグは2段")
		await _ctrl_drag(name_point, Vector2(0, 38))
		_check(line.row_height == 32 and scroll.scroll_vertical == 64, "高さ変更で先頭の段を維持")
		_check(board.shot == before and board.get_edit_history().position == history and board.time == 1.0, "作品・履歴・時刻を維持")
		await _ctrl_drag(name_point, Vector2(0, 20))
		await _ctrl_drag(name_point, Vector2(0, -20))
		_check(line.row_height == 31 and scroll.scroll_vertical == 62, "中間値でも先頭段を維持")
		line._view_drag.step_height(line, 1)
		await _settle()
		_check(line.row_height == 32, "中間値からメニューで標準へ")
	board.edit_shot({"duration": 120.0, "tracks": []})
	line.fit_view()
	await _settle()
	line.set_scale_level(18)
	line.scroll_to_time(300.0 / line.FPS)
	for pair in [[186, 11720], [306, 12946], [486, 13798], [706, 14423], [906, 14932]]:
		await _ctrl_drag(Vector2(line.LABELS + pair[0], 100), Vector2(32, 0))
		_check(roundi(line._fixed_scale() * 10000) == pair[1] and is_equal_approx(line._view_start * line.FPS, 300), "実機の倍率 %d" % pair[1])
	line.set_scale_level(line.scale_level())
	_check(line._drag_scale == 0.0 and line._fixed_scale() == 1.5, "同じ目盛りを選んでも段階値へ")
	await _ctrl_drag(Vector2(line.LABELS + 1, 100), Vector2(32, 0))
	_check(line._fixed_scale() == 20.0, "倍率上限")
	for i in 3:
		await _ctrl_drag(Vector2(line.LABELS + 306, 100), Vector2(-400, 0))
	_check(line._fixed_scale() == 0.002 and line._view_start == 0, "左端を越えて縮小")
	var wheel := InputEventMouseButton.new()
	wheel.ctrl_pressed = true
	wheel.button_index = MOUSE_BUTTON_WHEEL_DOWN
	wheel.position = Vector2(360, 90)
	line._wheel(wheel)
	_check(line._fixed_scale() == 0.002, "下限でさらに縮小しても逆転しない")
	line.set_scale_level(0)
	_check(line._fixed_scale() == 0.003, "左端の目盛りを直接選べる")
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
