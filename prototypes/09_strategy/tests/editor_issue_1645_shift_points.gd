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
		await _clip_extension(board, false)
		await _clip_extension(board, true)
		board.free()
	print("中間点連動 成功 %d 失敗 %d" % [passed, failed])
	quit(int(failed > 0))


# 土台と子の間にある字幕に接するまでは延ばせる。重なるときは直前のやり直しを残す。
func _clip_extension(board: Control, left_side: bool) -> void:
	var base := {"id":"base","kind":"portrait","source":"res://library/共通/motions/temae_yarare_sample/face_ouch.png",
		"layer":1,"start":0.0,"end":4.0,"properties":{"x":960.0,"y":860.0,"scale":0.9}}
	var child := base.duplicate(true)
	child.merge({"id":"child","clip_base":"base","layer":3,"start":1.0,"end":3.0,
		"midpoints":[1.0],"keys":{"x":[[0.0,960.0,"step"],[0.5,800.0,"step"]]}}, true)
	var middle := {"kind":"text","id":"mid","layer":2,"start":0.0 if left_side else 3.25,
		"end":0.75 if left_side else 4.0,"properties":{"text":"間"}}
	board.edit_shot({"duration":4.0,"layer_order":"free","tracks":[base,middle,child]})
	board.select_track(2)
	board.seek(1.25)
	board.mark_edit_saved()
	var line: Control = board._timeline
	line.fit_view()
	await _settle()
	var before: Dictionary = board.shot.duplicate(true)
	var direction := -1.0 if left_side else 1.0
	var edge := "start" if left_side else "end"
	var press := Vector2(line.pixel(2.0) + direction * 3, line.HEADER + 2.5 * line.row_height)
	var contact := Vector2(line.pixel(2.0 + direction * 0.25) + direction * 3, press.y)
	_button(line, press, true)
	_move(line, contact)
	_button(line, contact, false)
	var after: Dictionary = board.shot.duplicate(true)
	_check(after.tracks[2][edge] == before.tracks[2][edge] + direction * 0.25 and after.tracks[2].keys == before.tracks[2].keys
		and Board.Cuts.validate(after).is_empty() and board.is_edit_dirty(), "接するまで連動 " + edge)
	_check(board.undo_edit() and board.shot == before and not board.is_edit_dirty(), "接する連動の取消 " + edge)
	await _settle()
	var history: Dictionary = board.get_edit_history()
	var overlap := Vector2(line.pixel(2.0 + direction * 0.5) + direction * 3, press.y)
	_button(line, press, true)
	_move(line, overlap)
	_check(line._points.dragging() and line._points.shown(board._current())[edge] == before.tracks[2][edge] + direction * 0.5
		and board.shot == before, "重なる予告では未変更 " + edge)
	_button(line, overlap, false)
	_check(not line._points.dragging() and board.shot == before and board.selected == 2 and not board.is_edit_dirty(),
		"土台と子の間に字幕が重なる連動は無効 " + edge)
	_check(board.get_edit_history() == history and board.redo_edit() and board.shot == after, "やり直しを維持 " + edge)
	await _settle()
