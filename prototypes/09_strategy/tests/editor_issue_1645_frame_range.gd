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
		var r = line.frame_range
		board.seek(1.0)
		_press(3.001, true, true)
		_check(r.anchor == 60 and r.current == 180, "Shiftで現在位置から選択")
		var motion := InputEventMouseMotion.new()
		motion.position = _point(5.001)
		motion.global_position = motion.position
		motion.button_mask = MOUSE_BUTTON_MASK_LEFT
		motion.shift_pressed = true
		root.push_input(motion, true)
		_check(r.current == 300 and board.time == 5.0, "ドラッグ中も表示フレームを更新")
		_press(5.001, false)
		await _settle()
		_check(not line.dragging and not r.extending, "Shiftを先に離しても確定")
		var path := OS.get_environment("VAHREN_BAND_CAPTURE")
		var image := root.get_texture().get_image()
		if not path.is_empty():
			image.save_png(path if extent.x == 1920 else path.get_basename() + "-small.png")
		if extent.x == 1920:
			_check(image.get_pixelv(Vector2i(_point(2.5, 1))) == r.SELECTED, "選択範囲の実描画")
			_check(image.get_pixelv(Vector2i(_point(6.5, 1))) == r.OUTSIDE, "範囲外の実描画")
		scroll.scroll_vertical = 96
		await _settle()
		_press(2.001, true, false, true)
		_press(2.001, false)
		_check(r.anchor == -1 and not line.dragging, "縦スクロール後にダブルクリック解除")
		board.seek(4.0)
		_press(2.001, true, true)
		_press(2.001, false)
		_check(r.anchor == 240 and r.current == 120, "逆向きの範囲")
		_key(KEY_LEFT)
		_check(r.anchor == 240 and r.current == 119, "左へ1コマ")
		_key(KEY_RIGHT)
		_check(r.current == 120, "右へ1コマ")
		_key(KEY_END)
		_check(r.current == 479, "末尾は最後の実フレーム")
		_key(KEY_HOME)
		_check(r.current == 0 and r.anchor == 240, "先頭でも起点を保持")
		_check(board.shot == before and board.get_edit_history().position == history, "作品と履歴を維持")
		_press(2.001, true, false, true)
		_press(2.001, false)
	_key(KEY_RIGHT)
	board.edit_shot({"duration": 4.15, "tracks": []})
	_check(line.frame_range.anchor == -1, "別の場面には引き継がない")
	await _settle()
	line.grab_focus()
	_key(KEY_END)
	_check(line.frame_range.current == 248, "4.15秒は249コマ")
	_press(0.501, true, true)
	board.edit_shot(board.shot)
	_check(not line.frame_range.extending and not line.dragging, "再表示後にドラッグを残さない")
	_press(0.501, false)
	await _check_end_steps()
	board.free()
	print("フレーム範囲 成功 %d 失敗 %d" % [passed, failed])
	quit(int(failed > 0))


# Endは尺の時刻、範囲終了は最終コマの開始時刻。どちらからも最初の1回で1コマ戻す。
func _check_end_steps() -> void:
	for extent in [Vector2i(1920, 1080), Vector2i(1366, 768)]:
		root.size = extent
		for sample in [[8.0, 479], [4.15, 248], [4.155, 249], [1.0 / 60.0, 0]]:
			var duration: float = sample[0]
			var last: int = sample[1]
			var prior := maxi(0, last - 1)
			board.edit_shot({"duration": duration, "tracks": []})
			await _settle()
			line.grab_focus()
			var before := board.shot.duplicate(true)
			var history: int = board.get_edit_history().position
			var r = line.frame_range
			var end_key := InputEventKey.new()
			end_key.keycode = KEY_END
			end_key.pressed = true
			root.push_input(end_key, true)
			_check(board.time == duration and r.anchor < 0, "通常Endで手動尺、選択なし")
			_key(KEY_LEFT)
			_check(r.anchor == last and r.current == prior and is_equal_approx(board.time, prior / 60.0),
				"End直後のShift＋左で1コマ戻る %s秒" % duration)
			_key(KEY_RIGHT)
			_check(r.anchor == last and r.current == last, "Shift＋右で最終コマに戻る")
			r.clear()
			board.seek(0.0)
			r.jump(line, false)
			_key(KEY_LEFT)
			_check(r.anchor == last and r.current == prior, "範囲終了からも同じ1コマ")
			_check(board.shot == before and board.get_edit_history().position == history, "作品と履歴を維持")


func _point(at: float, y := 8) -> Vector2:
	return board._timeline_scroll.get_global_transform_with_canvas() * Vector2(line.pixel(at), y)


func _press(at: float, down: bool, shift := false, twice := false) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.position = _point(at)
	e.global_position = e.position
	e.shift_pressed = shift
	e.double_click = twice
	e.pressed = down
	e.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
	root.push_input(e, true)


func _key(code: Key) -> void:
	var e := InputEventKey.new()
	e.keycode = code
	e.shift_pressed = true
	e.pressed = true
	root.push_input(e, true)
