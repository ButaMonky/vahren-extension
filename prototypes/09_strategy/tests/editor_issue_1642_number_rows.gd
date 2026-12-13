# 数値行の実寸と、項目内に収めた時計の入力を確認する。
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
	var panel := board._inspector
	await _settle()
	var split := board.find_child("StoryColumnSplit", true, false) as SplitContainer
	split.split_offset += int(panel.size.x) - 316
	await _settle()
	var path := OS.get_environment("VAHREN_BAND_CAPTURE")
	for extent: Vector2i in [Vector2i(1920, 1080), Vector2i(1366, 768)]:
		root.size = extent
		await _settle()
		var entry: Dictionary = board._property_rows.x
		var slider: SpinBox = entry.input
		var bar: Control = entry.input.bar
		var offset := panel.global_position
		print(extent, " ", entry.caption.global_position - offset, " ", entry.caption.size, " ", bar.global_position - offset, " ", bar.size, " ", entry.key.get_global_rect())
		_check(entry.caption.global_position - offset == Vector2(6, 98) and entry.caption.size == Vector2(96, 22), "項目名の実寸")
		_check(bar.global_position - offset == Vector2(119, 98) and bar.size == Vector2(160, 22), "固定値の実寸")
		_check(board._property_rows.y.input.global_position.y - slider.global_position.y == 24, "行ピッチ")
		if extent.x == 1920 and not path.is_empty():
			root.get_texture().get_image().save_png(path)
		_check(not board._property_rows.reveal_speed.key.visible, "固定項目は時計なし")
		board._show_aux_bars(true)
		await _settle()
		var long_name: Button = board._property_rows.outline_size.caption
		for over in [true, false]:
			var motion := InputEventMouseMotion.new()
			motion.position = long_name.get_global_rect().get_center() if over else offset + Vector2(120, 110)
			motion.global_position = motion.position
			root.push_input(motion, true)
			await _settle()
			var edge := long_name.get_theme_stylebox("normal").content_margin_right
			_check(edge == (22 if over else 1), "長い項目名と時計の余白 " + str(over))
		board._show_aux_bars(false)
		await _settle()
		var old := slider.value
		await _click(offset + Vector2(284, 109))
		# #1563 から増減ボタンは AviUtl2 と同じく最小単位（X は 0.01）ずつ動く。
		_check(is_equal_approx(board._property_rows.x.input.value, old + board._property_rows.x.input.step), "右の増加")
		await _click(offset + Vector2(113, 109))
		_check(is_equal_approx(board._property_rows.x.input.value, old), "左の減少")
		await _click(offset + Vector2(91, 109))
		await _settle()
		_check(board._property_rows.x.caption.animated, "時計からキーを作る")
		_check(board._property_rows.x.input.bar.global_position - offset == Vector2(119, 98), "時計表示で数値がずれない")
		if extent.x == 1920 and not path.is_empty():
			root.get_texture().get_image().save_png(path.get_basename() + "-key.png")
		board.edit_shot({"duration": 8.0, "layer_order": "free", "tracks": []})
		board.add_short_text()
		await _settle()
	board.free()
	print("数値寸法 成功 %d 失敗 %d" % [passed, failed])
	quit(int(failed > 0))
