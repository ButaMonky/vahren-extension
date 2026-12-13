# 上端を固定したまま見出しと本文を一緒にスクロールする。
extends "res://tests/editor_issue_1640_object_inspector.gd"


# 画面を経由して矢印・ホイール・つまみを操作する。
func _input_at(point: Vector2, key: MouseButton, delta := Vector2.ZERO) -> void:
	for down in [true, false]:
		var click := InputEventMouseButton.new()
		click.position = point if down else point + delta
		click.global_position = click.position
		click.button_index = key
		click.pressed = down
		root.push_input(click, true)
		if down and delta != Vector2.ZERO:
			var move := InputEventMouseMotion.new()
			move.button_mask = MOUSE_BUTTON_MASK_LEFT
			move.relative = delta
			move.position = point + delta
			move.global_position = move.position
			root.push_input(move, true)
		await process_frame
	await _settle()


func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(1920, 1080)
	await _settle()
	var board := Board.new()
	root.add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	board.edit_shot({"duration": 8.0, "layer_order": "free", "tracks": []})
	board.add_short_text()
	board._panel_layout._set_open("objects", true)
	await _settle()
	var panel := board._inspector
	var split := board.find_child("StoryColumnSplit", true, false) as SplitContainer
	var rows := board.find_child("StoryArea1", true, false) as SplitContainer
	split.split_offset += int(panel.size.x) - 316
	rows.split_offset += int(panel.size.y) - 552
	await _settle()
	var path := OS.get_environment("VAHREN_BAND_CAPTURE")
	for extent: Vector2i in [Vector2i(1920, 1080), Vector2i(1366, 768)]:
		root.size = extent
		await _settle()
		await _settle()
		var rail := panel.rail.get_global_rect()
		var origin := panel.global_position
		var top := panel.strip.global_position
		var heading := panel.title.global_position
		var scroll := panel.contents
		print(extent, " ", panel.get_global_rect(), " ", rail, " ", panel.rail.max_value, " ", panel.rail.page)
		_check(panel.size == Vector2(316, 552), "実機と同じ寸法")
		_check(rail.position == origin + Vector2(296, 0) and rail.size == Vector2(20, 552), "右端の全高を使う")
		_check(heading.y == origin.y + 50, "時間の下に見出し")
		var image := root.get_texture().get_image()
		if extent.x == 1920:
			var p := Vector2i(rail.position)
			for x in 20:
				var color := Color("606060") if x >= 4 and x < 16 else Color("202020")
				_check(image.get_pixelv(p + Vector2i(x, 28)) == color, "つまみの色 " + str(x))
		if not path.is_empty():
			image.save_png(path if extent.x == 1920 else path.get_basename() + "-small.png")
		var foot := rail.end - Vector2(10, 10)
		var head := rail.position + Vector2(10, 10)
		await _input_at(foot, MOUSE_BUTTON_LEFT)
		print("下矢印 ", scroll.scroll_vertical, " ", panel.title.global_position)
		_check(scroll.scroll_vertical == 48 and panel.title.global_position.y == heading.y - 48, "下矢印で48px移動")
		_check(panel.strip.global_position == top, "時間は固定")
		if not path.is_empty() and extent.x == 1920:
			root.get_texture().get_image().save_png(path.get_basename() + "-step.png")
		await _input_at(head, MOUSE_BUTTON_LEFT)
		_check(scroll.scroll_vertical == 0, "上矢印で元の位置")
		await _input_at(origin + Vector2(20, 102), MOUSE_BUTTON_WHEEL_DOWN)
		print("ホイール ", scroll.scroll_vertical)
		_check(scroll.scroll_vertical == 48, "ホイールで48px移動")
		await _input_at(foot, MOUSE_BUTTON_WHEEL_DOWN)
		_check(scroll.scroll_vertical == 96, "右端ホイールも1回だけ48px進む")
		await _input_at(foot, MOUSE_BUTTON_WHEEL_UP)
		_check(scroll.scroll_vertical == 48, "右端の逆回転でも48px戻る")
		await _input_at(foot, MOUSE_BUTTON_WHEEL_UP)
		_check(scroll.scroll_vertical == 0, "右端でホイールを逆回転")
		scroll.scroll_vertical = 0
		await _settle()
		await _input_at(foot - Vector2(0, 36), MOUSE_BUTTON_LEFT)
		_check(scroll.scroll_vertical == int(panel.rail.page), "つまみの下で1ページ進む")
		scroll.scroll_vertical = 0
		await _settle()
		await _input_at(head + Vector2(0, 30), MOUSE_BUTTON_LEFT, Vector2(0, 450))
		_check(scroll.scroll_vertical > 48 and panel.rail.value == scroll.scroll_vertical, "つまみで移動")
		scroll.scroll_vertical = 0
		await _settle()
		panel.master.pressed.emit()
		await _settle()
		_check(panel.master.is_visible_in_tree() and panel.rail.max_value <= panel.rail.page, "全体を閉じても見出しは残る")
		panel.master.pressed.emit()
		await _settle()
		_check(panel.rail.max_value > panel.rail.page, "展開で移動範囲が戻る")
	board.free()
	print("設定スクロール 成功 %d 失敗 %d" % [passed, failed])
	quit(int(failed > 0))
