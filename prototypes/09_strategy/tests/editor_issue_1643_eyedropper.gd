# 色欄と見出しから採色し、画素と履歴を検査する。
extends "res://tests/editor_issue_1642_inspector_time.gd"


func _run() -> void:
	root.gui_embed_subwindows = true
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(1920, 1080)
	await _settle()
	var board := Board.new()
	root.add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	board.edit_shot({"duration": 8.0, "layer_order": "free", "tracks": []})
	board.add_short_text()
	board.seek(0.4)
	await _settle()
	var split := board.find_child("StoryColumnSplit", true, false) as SplitContainer
	split.split_offset += int(board._inspector.size.x) - 316
	await _settle()
	await _click(board._property_rows.color.input.get_global_rect().get_center())
	var panel := board._color_panel
	panel.picker.color_changed.emit(Color("efef0080"))
	await _settle()
	var before := board.shot.duplicate(true)
	for extent in [Vector2i(1920, 1080), Vector2i(1366, 768)]:
		root.size = extent
		await _settle()
		var row: Button = board._property_rows.color.input
		await _click(row.dropper.get_global_rect().get_center())
		_check(panel.captures.size() == 1, "色行からスポイト")
		var point := board._canvas.get_global_rect().get_center()
		var image := root.get_texture().get_image()
		var scale := Vector2(image.get_size()) / root.get_visible_rect().size
		var expected := Color(image.get_pixelv(Vector2i(point * scale)), 128.0 / 255)
		_check(expected.to_html() != "efef0080", "プレビューの別の色")
		await _click(point)
		_check(panel.captures.is_empty() and board._current().properties.color == "#" + expected.to_html(), "プレビューから採色")
		_check(board.undo_edit() and board.shot == before, "一度で戻る")
		await _settle()
		await _click(board._property_rows.color.input.get_global_rect().get_center())
		await _click(panel.dropper.get_global_rect().get_center())
		_check(panel.captures.size() == 1, "見出しからスポイト")
		var palette := panel.picker.palette
		var target := panel.picker.global_position + palette.position + palette.size * Vector2(0.5, 4.5) / 8
		await _click(target)
		_check(board._current().properties.color == "#00ffff80" and panel.picker.color.to_html() == "00ffff80", "パレットの水色と元の透明度")
		var path := OS.get_environment("VAHREN_BAND_CAPTURE")
		if not path.is_empty():
			root.get_texture().get_image().save_png(path if extent.x == 1920 else path.get_basename() + "-small.png")
		_check(board.undo_edit() and board.shot == before, "見出しの採色を戻す")
		await _settle()
		await _click(board._property_rows.outline_color.input.dropper.get_global_rect().get_center())
		var escape := InputEventKey.new()
		escape.pressed = true
		escape.keycode = KEY_ESCAPE
		root.push_input(escape, true)
		await _settle()
		_check(panel.captures.is_empty() and board.shot == before, "Escで中止")
		await _click(panel.dropper.get_global_rect().get_center())
		var right := InputEventMouseButton.new()
		right.pressed = true
		right.position = point
		right.global_position = point
		right.button_index = MOUSE_BUTTON_RIGHT
		root.push_input(right, true)
		await _settle()
		_check(panel.captures.is_empty() and board.shot == before, "右クリックで中止")
	await _click(panel.dropper.get_global_rect().get_center())
	board.select_track(-1)
	await _settle()
	_check(panel.captures.is_empty() and panel.dropper.disabled, "選択解除時は終了")
	var shot := before.duplicate(true)
	shot.tracks[0].keys = {"color": [[0.0, "#ff0000ff"], [1.0, "#ffffffff"]]}
	board.edit_shot(shot)
	board.select_track(0)
	board.seek(0.0)
	await _settle()
	await _click(board._property_rows.color.input.get_global_rect().get_center())
	board.seek(1.0)
	await _settle()
	await _click(panel.dropper.get_global_rect().get_center())
	await _click(board._canvas.get_global_rect().get_center())
	var keys: Array = board._current().keys.color
	_check(keys[0][1] == "#ff0000ff" and keys[1][1] == "#000000ff", "移動先のキーだけ採色")
	await _click(panel.dropper.get_global_rect().get_center())
	var snapshot := board.shot.duplicate(true)
	board.seek(0.0)
	await _click(panel.picker.global_position + panel.picker.palette.position + panel.picker.palette.size * Vector2(0.5, 3.5) / 8)
	_check(board.shot == snapshot and panel.captures.is_empty(), "採色中の時刻変更で書き込まない")
	board.seek(0.5)
	await _settle()
	await _click(panel.dropper.get_global_rect().get_center())
	_check(panel.captures.is_empty() and panel.source == null, "キー間で開始しない")
	board.seek(1.0)
	await _click(board._property_rows.color.input.get_global_rect().get_center())
	board._panel_layout._detach("color")
	await _settle()
	var window := panel.get_window()
	await _click(board._property_rows.color.input.dropper.get_global_rect().get_center())
	_check(panel.captures.size() == 2 and window != root, "別窓にも採色を設定")
	var at := panel.picker.global_position + panel.picker.palette.position + panel.picker.palette.size * Vector2(0.5, 3.5) / 8
	for down in [true, false]:
		var click := InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_LEFT
		click.pressed = down
		click.position = at
		click.global_position = at
		window.push_input(click, true)
	await _settle()
	_check(panel.captures.is_empty() and board._current().keys.color[1][1] == "#00ff00ff", "別窓の緑を採色")
	board._panel_layout._integrate("color")
	await _settle()
	board.free()
	print("スポイト 成功 %d 失敗 %d" % [passed, failed])
	quit(int(failed > 0))
