extends "res://tests/editor_issue_1645_layer_scroll.gd"


func _turn(x: float, button: MouseButton, key := KEY_NONE, y := 85.0, factor := 1.0) -> void:
	var event := InputEventMouseButton.new()
	event.position = board._timeline_scroll.get_global_transform_with_canvas() * Vector2(x, y)
	event.global_position = event.position
	event.button_index = button
	event.factor = factor
	event.ctrl_pressed = key == KEY_CTRL
	event.shift_pressed = key == KEY_SHIFT
	event.alt_pressed = key == KEY_ALT
	for down in [true, false]:
		event.pressed = down
		root.push_input(event.duplicate(), true)
	await _settle()


func _first() -> int:
	return roundi(line._view_start * line.FPS)


func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(1920, 1080)
	await _settle()
	root.add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	board.edit_shot({"duration": 120.0, "layer_order": "free", "tracks": [
		{"id": "gate", "kind": "text", "layer": 10, "start": 7.0, "end": 12.0, "properties": {"text": "霧の渡し場"}},
		{"id": "end", "kind": "text", "layer": 100, "start": 118.0, "end": 120.0, "properties": {"text": "終"}}]})
	line = board._timeline
	var scroll := board._timeline_scroll
	var path := OS.get_environment("VAHREN_BAND_CAPTURE")
	var shot := board.shot.duplicate(true)
	var history: int = board.get_edit_history().position
	for extent in [Vector2i(1920, 1080), Vector2i(1366, 768)]:
		root.size = extent
		await _settle()
		board.seek(620.0 / line.FPS)
		line.set_scale_level(20)
		line.scroll_to_time(300.0 / line.FPS)
		scroll.scroll_vertical = 320
		await _settle()
		await _turn(402, MOUSE_BUTTON_WHEEL_UP)
		_check(_first() == 250, "2pxで50コマ")
		await _turn(402, MOUSE_BUTTON_WHEEL_DOWN, KEY_NONE, 85, 2.0)
		_check(_first() == 300, "240の入力も1回")
		await _turn(402, MOUSE_BUTTON_WHEEL_UP, KEY_NONE, 85, 0.5)
		_check(_first() == 250, "60の入力も1回")
		await _turn(402, MOUSE_BUTTON_WHEEL_UP, KEY_SHIFT)
		_check(_first() == 200, "Shiftでも横送り")
		for key in [KEY_NONE, KEY_CTRL, KEY_ALT]:
			var top := scroll.scroll_vertical
			await _turn(46, MOUSE_BUTTON_WHEEL_UP, key)
			_check(scroll.scroll_vertical == top - 32 and _first() == 200 and line.scale_level() == 20, "段名は縦送り")
		await _turn(402, MOUSE_BUTTON_WHEEL_UP, KEY_NONE, 17)
		_check(_first() == 150, "目盛りで横送り")
		await _turn(402, MOUSE_BUTTON_WHEEL_UP, KEY_CTRL)
		_check(_first() == 307 and line.scale_level() == 21, "3pxで再生線を維持")
		await _turn(642, MOUSE_BUTTON_WHEEL_UP, KEY_CTRL)
		_check(_first() == 386 and line.scale_level() == 22, "ポインターが動いても再生線を維持")
		await _turn(402, MOUSE_BUTTON_WHEEL_DOWN, KEY_ALT)
		_check(scroll.scroll_vertical == 256 and _first() == 386, "編集面でAltは縦送り")
		if not path.is_empty():
			root.get_texture().get_image().save_png(path if extent.x == 1920 else path.get_basename() + "-small.png")
		line.set_scale_level(19)
		line.scroll_to_time(300.0 / line.FPS)
		await _turn(500, MOUSE_BUTTON_WHEEL_UP)
		_check(_first() == 234, "1.5pxで66コマ")
		line.set_scale_level(18)
		line.scroll_to_time(300.0 / line.FPS)
		await _turn(500, MOUSE_BUTTON_WHEEL_DOWN)
		_check(_first() == 400, "1pxで100コマ")
		_check(board.shot == shot and history == board.get_edit_history().position and is_equal_approx(board.time * line.FPS, 620), "作品・履歴・再生位置を維持")
	board.seek(35.0 / line.FPS)
	line.set_scale_level(18)
	line.scroll_to_time(300.0 / line.FPS)
	for expected in [211, 298, 209, 295, 207, 292, 205, 289]:
		await _turn(402, MOUSE_BUTTON_WHEEL_UP if line.scale_level() == 18 else MOUSE_BUTTON_WHEEL_DOWN, KEY_CTRL)
		_check(_first() == expected, "再生線が左外の往復 %d" % expected)
	board.seek(601.0 / line.FPS)
	line.set_scale_level(19)
	line.scroll_to_time(300.0 / line.FPS)
	await _turn(402, MOUSE_BUTTON_WHEEL_DOWN, KEY_CTRL)
	_check(_first() == 149, "再生線まで451.5pxを452pxに丸める")
	await _turn(402, MOUSE_BUTTON_WHEEL_UP, KEY_CTRL)
	_check(_first() == 300, "再生線が画面内の往復")
	board.free()
	print("レイヤーのホイール 成功 %d 失敗 %d" % [passed, failed])
	quit(int(failed > 0))
