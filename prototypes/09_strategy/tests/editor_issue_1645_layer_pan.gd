extends "res://tests/editor_issue_1645_layer_scroll.gd"


func _pan(at: Vector2, delta: Vector2) -> void:
	_mouse(at, true)
	_move(at + delta * 0.5)
	_move(at + delta)
	_mouse(at + delta, false)
	await _settle()


func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(1920, 1080)
	await _settle()
	root.add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	board.edit_shot({"duration": 120.0, "layer_order": "free", "tracks": [
		{"id": "gate", "kind": "text", "layer": 13, "start": 6.0, "end": 10.0, "properties": {"text": "霧の渡し場"}},
		{"id": "end", "kind": "text", "layer": 100, "start": 118.0, "end": 120.0, "properties": {"text": "終"}}]})
	line = board._timeline
	var scroll := board._timeline_scroll
	var path := OS.get_environment("VAHREN_BAND_CAPTURE")
	var shot := board.shot.duplicate(true)
	var history: int = board.get_edit_history().position
	var point := Vector2(410, 115)
	for extent in [Vector2i(1920, 1080), Vector2i(1366, 768)]:
		root.size = extent
		line.fit_view()
		await _settle()
		await _pan(point, Vector2(-96, 0))
		_check(line._view_start == 0, "全体表示のときは送らない")
		scroll.scroll_vertical = 320
		for sample in [[16, -41, 82], [18, -43, 43], [19, -40, 26], [19, 41, -27], [20, -65, 32]]:
			line.set_scale_level(sample[0])
			line.scroll_to_time(300.0 / line.FPS)
			await _pan(point, Vector2(sample[1], 0))
			_check(is_equal_approx(line._view_start * line.FPS, 300.0 + sample[2]), "倍率別の移動量 %s" % [sample])
		line.scroll_to_time(300.0 / line.FPS)
		await _pan(point, Vector2(-96, -64))
		print("横 ", line._view_start * line.FPS, " 縦 ", scroll.scroll_vertical)
		_check(is_equal_approx(line._view_start * line.FPS, 348) and scroll.scroll_vertical == 384, "左上へ同時送り")
		if not path.is_empty():
			root.get_texture().get_image().save_png(path if extent.x == 1920 else path.get_basename() + "-small.png")
		await _pan(Vector2(40, 80), Vector2(96, 64))
		_check(is_equal_approx(line._view_start * line.FPS, 300) and scroll.scroll_vertical == 320, "段名から右下へ戻す")
		_mouse(point, true)
		_move(point + Vector2(-120, 0))
		_move(point)
		_mouse(point, false)
		_check(is_equal_approx(line._view_start * line.FPS, 300), "折り返し")
		board._playing = true
		board.follow_suspended = false
		_mouse(point, true)
		line._view_start += 1.0
		var followed: float = line._view_start
		_move(point + Vector2(0, -32))
		_mouse(point + Vector2(0, -32), false)
		_check(not board.follow_suspended and line._view_start == followed, "縦送りで再生追従を外さない")
		board._playing = false
		line.scroll_to_time(0.1)
		await _pan(point, Vector2(96, 0))
		_check(line._view_start == 0, "先頭で止まる")
		line.scroll_to_time(120)
		var last: float = line._view_start
		await _pan(point, Vector2(-96, 0))
		_check(line._view_start == last, "末尾で止まる")
		_check(board.time == 0 and board.shot == shot and board.get_edit_history().position == history, "再生位置・作品・履歴を維持")
	board.free()
	print("時間方向の右ドラッグ 成功 %d 失敗 %d" % [passed, failed])
	quit(int(failed > 0))
