extends "res://tests/editor_issue_1645_ruler_menu.gd"



func _button(line: Control, point: Vector2, pressed: bool) -> void:
	var e := InputEventMouseButton.new()
	e.position = line.get_global_transform_with_canvas() * point
	e.global_position = e.position
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = pressed
	e.shift_pressed = true
	root.push_input(e, true)


func _move(line: Control, point: Vector2) -> void:
	var e := InputEventMouseMotion.new()
	e.position = line.get_global_transform_with_canvas() * point
	e.global_position = e.position
	e.button_mask = MOUSE_BUTTON_MASK_LEFT
	e.shift_pressed = true
	root.push_input(e, true)


func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	root.gui_embed_subwindows = true
	var path := OS.get_environment("VAHREN_BAND_CAPTURE")
	for extent in [Vector2i(1920, 1080), Vector2i(1366, 768)]:
		root.size = extent
		await _settle()
		var board := Board.new()
		root.add_child(board)
		board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		board.edit_shot({"duration":12.0,"layer_order":"free","tracks":[
			{"id":"a","kind":"text","layer":1,"start":2.0,"end":8.0,"key_start":1.0,"key_duration":7.0,
			"midpoints":[2.0,4.0,6.0],"properties":{"text":"霧の渡し場"}},
			{"id":"b","kind":"text","layer":1,"start":9.0,"end":11.0,"properties":{"text":"対岸"}}]})
		board._settings_open = true
		board.select_track(0)
		board.seek(3.0)
		await _settle()
		var line := board._timeline
		var before := board.shot.duplicate(true)
		var y: float = line.HEADER + 20
		var left := Vector2(line.pixel(5.0) - 3, y)
		var target := Vector2(line.pixel(6.0) - 3, y)
		_button(line, left, true)
		_move(line, target)
		await _settle()
		var points: RefCounted = line._points
		_check(points.visible_times(board._current()) == [4.0,6.0,7.0] and points.shown(board._current()).start == 3.0, "始点側だけ連動")
		_check(board.shot == before, "予告では変更しない")
		if path:
			root.get_texture().get_image().save_png(path if extent.x == 1920 else path.get_basename()+"-small.png")
		var modifier := InputEventKey.new()
		modifier.keycode = KEY_SHIFT
		modifier.pressed = false
		root.push_input(modifier, true)
		_check(points.visible_times(board._current()) == [3.0,6.0,7.0], "Shiftを離すと単独")
		modifier.pressed = true
		root.push_input(modifier, true)
		_check(points.visible_times(board._current()) == [4.0,6.0,7.0], "再押下で同じ側")
		_button(line, target, false)
		_check(board._current().start == 3 and board._current().key_start == 2 and points.visible_times(board._current()) == [4.0,6.0,7.0], "始点と素材原点を確定")
		await _settle()
		var field := board.find_child("StoryTrackStart", true, false) as SpinBox
		_check(field != null and field.value == 3.0, "設定に新しい開始位置")
		if field:
			field.value = 2.5
			_check(board._current().start == 2.5, "再選択せず開始を変更")
			board.undo_edit()
		_check(board.undo_edit() and board.shot == before, "一括で戻す")
		await _settle()
		var right := Vector2(line.pixel(5.0) + 3, y)
		var far := Vector2(line.pixel(10.0), y)
		_button(line, right, true)
		_move(line, far)
		_button(line, far, false)
		_check(board._current().end == 9.0 and points.visible_times(board._current()) == [3.0,6.0,8.0], "終点側は隣の帯で停止")
		_check(board.undo_edit() and board.shot == before, "終点側の取消")
		await _settle()
		var panel: Control = board._inspector
		var a := Vector2(6 + panel._time_width()/2 + 3, 15)
		var b := a - Vector2(panel._time_width()/6, 0)
		_button(panel.strip, a, true)
		_move(panel.strip, b)
		_check(points.visible_times(board._current()) == [3.0,4.0,6.0], "設定から終点側を短縮")
		var esc := InputEventKey.new()
		esc.pressed = true
		esc.keycode = KEY_ESCAPE
		root.push_input(esc, true)
		_button(panel.strip, b, false)
		_check(board.shot == before and not points.dragging(), "Escで連動を取消")
		_button(line, left, true)
		var remove := InputEventKey.new()
		remove.pressed = true
		remove.keycode = KEY_P
		remove.shift_pressed = true
		root.push_input(remove, true)
		_button(line, left, false)
		_check(points.visible_times(board._current()) == [3.0,7.0] and not points.dragging(), "Shift+Pは再生位置より押下中の点を優先")
		_check(board.undo_edit() and board.shot == before, "中間点の削除を取り消す")
		await _settle()
		_button(line, left, true)
		_move(line, target)
		var split := InputEventKey.new()
		split.pressed = true
		split.keycode = KEY_S
		split.shift_pressed = true
		root.push_input(split, true)
		_button(line, target, false)
		_check(board.shot.tracks.size() == 3 and board.shot.tracks[0].start == 3.0 and board.shot.tracks[0].end == 6.0 and points.visible_times(board.shot.tracks[1]) == [7.0], "予告位置で分割")
		_check(board.undo_edit() and board.shot == before, "分割も一括取消")
		board.free()
	print("中間点連動 成功 %d 失敗 %d" % [passed, failed])
	quit(int(failed > 0))
