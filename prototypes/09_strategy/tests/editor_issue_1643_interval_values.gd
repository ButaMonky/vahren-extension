# 区間の左右を実画面から別々に編集する。
extends "res://tests/editor_issue_1642_inspector_time.gd"


func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(1920, 1080)
	await _settle()
	var board := Board.new()
	root.add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	board.edit_shot({"duration": 8.0, "layer_order": "free", "tracks": []})
	board.add_short_text()
	board._current().keys = {"x": [[0.0, 257.87, "linear"], [1.0, 400.18, "out"], [2.0, 550.0, "linear"]]}
	board.edit_shot(board.shot.duplicate(true))
	board.select_track(0)
	board.seek(0.4)
	var panel := board._inspector
	await _settle()
	var split := board.find_child("StoryColumnSplit", true, false) as SplitContainer
	split.split_offset += int(panel.size.x) - 316
	await _settle()
	var path := OS.get_environment("VAHREN_BAND_CAPTURE")
	for extent: Vector2i in [Vector2i(1920, 1080), Vector2i(1366, 768)]:
		root.size = extent
		await _settle()
		board.seek(0.4)
		await _settle()
		var offset := panel.global_position
		var slider: SpinBox = board._property_rows.x.input
		var left: SpinBox = slider.pair.get_child(0)
		var right: SpinBox = slider.pair.get_child(1)
		print(extent, " ", left.bar.global_position - offset, " ", right.bar.global_position - offset, " ", left.bar.size, " ", right.bar.size)
		_check(left.bar.global_position - offset == Vector2(108, 98) and left.bar.size == Vector2(90, 22), "左欄の寸法")
		_check(right.bar.global_position - offset == Vector2(200, 98) and right.bar.size == Vector2(90, 22), "右欄の寸法")
		_check(not slider.strip.visible and board._property_rows.y.input.strip.visible, "固定値と区間の切替")
		_check(is_equal_approx(left.value, 257.87) and is_equal_approx(right.value, 400.18), "最初の区間")
		if extent.x == 1920:
			var frame := root.get_texture().get_image()
			var colors := PackedInt32Array()
			for x in [108, 109, 110, 111, 197, 198, 199, 200, 286, 287, 288, 289]:
				colors.append(frame.get_pixel(int(offset.x) + x, int(offset.y) + 100).r8)
			_check(colors == PackedInt32Array([144, 144, 96, 144, 96, 56, 56, 96, 144, 96, 144, 144]), "実機の左右の線と中央の隙間")
			if not path.is_empty():
				frame.save_png(path)
		board.seek(1.0)
		_check(is_equal_approx(left.value, 400.18) and right.value == 550, "中間点から次の区間")
		board.seek(2.0)
		_check(is_equal_approx(left.value, 400.18) and right.value == 550, "最後の区間")
		board.seek(2.1)
		_check(not left.editable and not right.editable, "帯の外では編集不可")
		board.seek(0.4)
		for side in 2:
			await _settle()
			var point := panel.global_position + Vector2(153 + 92 * side, 109)
			var before := board.shot.duplicate(true)
			var expected := before.duplicate(true)
			expected.tracks[0].keys.x[side][1] += 120.0
			await _drag_end(point, 12.0)
			if extent.x == 1920 and not path.is_empty():
				root.get_texture().get_image().save_png(path.get_basename() + "-%d.png" % side)
			print("キー ", board._current().keys.x)
			var actual: float = board._current().keys.x[side][1]
			_check(absf(actual - expected.tracks[0].keys.x[side][1]) < 0.000001, "ドラッグ量")
			expected.tracks[0].keys.x[side][1] = actual
			_check(board.shot == expected and is_equal_approx(board.time, 0.4), "片端だけを変更 " + str(side))
			_check(board.undo_edit() and board.shot == before, "ドラッグを一度で戻す")
			await _settle()
		await _drag_end(panel.global_position + Vector2(153, 109), 12.0, true)
		_check(is_equal_approx(board._current().keys.x[0][1], 269.87), "Shiftで微調整")
		_check(board.undo_edit(), "微調整を取り消す")
		await _settle()
		var prior := board.shot.duplicate(true)
		await _click(panel.global_position + Vector2(245, 109))
		var end: SpinBox = board._property_rows.x.input.pair.get_child(1)
		_check(end.get_line_edit().has_focus(), "右欄の直接入力")
		end.get_line_edit().text = "377.25"
		_send_key(KEY_ENTER)
		await _settle()
		var edited := prior.duplicate(true)
		edited.tracks[0].keys.x[1][1] = 377.25
		_check(board.shot == edited, "右端だけ入力")
		_check(board.undo_edit() and board.shot == prior, "直接入力を戻す")
		await _settle()
		await _click(panel.global_position + Vector2(153, 109))
		board.seek(1.2)
		_send_key(KEY_ESCAPE)
		await _settle()
		var start: SpinBox = board._property_rows.x.input.pair.get_child(0)
		_check(start.key_time == 1.0 and is_equal_approx(start.value, 400.18) and board.shot == prior, "取消後に区間を再同期")
	board.free()
	print("区間の値 成功 %d 失敗 %d" % [passed, failed])
	quit(int(failed > 0))


func _drag_end(point: Vector2, distance: float, fine := false) -> void:
	for down in [true, false]:
		var click := InputEventMouseButton.new()
		click.position = point if down else point + Vector2(distance, 0)
		click.global_position = click.position
		click.button_index = MOUSE_BUTTON_LEFT
		click.shift_pressed = fine
		click.pressed = down
		root.push_input(click, true)
		if down:
			for part in [0.5, 1.0]:
				var motion := InputEventMouseMotion.new()
				motion.position = point + Vector2(distance * part, 0)
				motion.global_position = motion.position
				motion.shift_pressed = fine
				motion.relative = Vector2(distance * 0.5, 0)
				motion.button_mask = MOUSE_BUTTON_MASK_LEFT
				root.push_input(motion, true)
		await process_frame
	await _settle()


func _send_key(code: Key) -> void:
	for down in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.pressed = down
		root.push_input(event, true)
