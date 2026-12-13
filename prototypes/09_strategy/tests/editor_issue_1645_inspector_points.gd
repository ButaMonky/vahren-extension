extends "res://tests/editor_issue_1645_ruler_menu.gd"



func _button(line: Control, point: Vector2, pressed: bool) -> void:
	var e := InputEventMouseButton.new()
	e.position = line.get_global_transform_with_canvas() * point
	e.global_position = e.position
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = pressed
	root.push_input(e, true)


func _move(line: Control, point: Vector2) -> void:
	var e := InputEventMouseMotion.new()
	e.position = line.get_global_transform_with_canvas() * point
	e.global_position = e.position
	e.button_mask = MOUSE_BUTTON_MASK_LEFT
	root.push_input(e, true)


func _context(board: Control, at: float) -> PopupMenu:
	var strip: Control = board._inspector.strip
	var point := strip.get_global_transform_with_canvas() * Vector2(6 + at * board._inspector._time_width() / 6.0, 15)
	var motion := InputEventMouseMotion.new()
	motion.position = point
	motion.global_position = point
	root.push_input(motion, true)
	for down in [true, false]:
		var click := InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_RIGHT
		click.position = point
		click.global_position = point
		click.pressed = down
		root.push_input(click, true)
	await _settle()
	return board.find_child("StoryInspectorMenu", true, false) as PopupMenu


func _use(menu: PopupMenu, label: String) -> void:
	_check(not _disabled(menu, label), label)
	_choose(menu, label)
	menu.hide()
	await _settle()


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
		board.edit_shot({"duration":10.0,"layer_order":"free","tracks":[
			{"id":"a","kind":"text","layer":1,"start":2.0,"end":8.0,"key_start":0.0,"key_duration":9.0,
			"midpoints":[1.0,3.0,9.0],"properties":{"text":"霧の渡し場"}}]})
		board.select_track(0)
		board.seek(5.0)
		await _settle()
		var panel: Control = board._inspector
		var strip: Control = panel.strip
		var menu := await _context(board, 0.5)
		if not menu:
			_check(false, "時間バーから右クリック")
			quit(1)
			return
		_check(menu.visible and _disabled(menu, "中間点を削除"), "右クリック位置に印なし")
		await _use(menu, "カーソル位置に中間点を追加")
		_check(board._current().midpoints == [1.0,3.0,5.0,9.0], "再生位置と素材原点")
		menu = await _context(board, 1.0)
		_check(_disabled(menu, "カーソル位置に中間点を追加"), "重複不可")
		await _use(menu, "中間点を均等配置")
		_check(board._current().midpoints == [1.0,4.0,6.0,9.0], "見える2点だけ均等にする")
		_check(board.undo_edit() and board._current().midpoints[1] == 3.0, "均等配置を一括取消")
		_check(board.redo_edit(), "やり直し")
		await _settle()
		board.seek(2.5)
		var origin := Vector2(6 + panel._time_width()/3.0, 15)
		var target := Vector2(6 + panel._time_width()/6.0, 15)
		_button(strip, origin, true)
		_move(strip, target)
		await _settle()
		_check(board._timeline._points.visible_times(board._current()) == [3.0,6.0] and board._current().midpoints[1] == 4.0, "帯と設定の仮移動")
		var blocked := await _context(board, 1.0)
		_check(blocked == null, "左ドラッグ中の右メニューを抑止")
		_button(strip, target, false)
		await _settle()
		_check(board.time == 2.5 and board._current().midpoints[1] == 3.0, "再生位置を維持して確定")
		menu = await _context(board, 4.0)
		_check(menu.position.y >= floori(strip.get_global_rect().end.y), "時間バーを隠さない")
		menu.set_focused_item(_index(menu, "中間点を均等配置"))
		await _settle()
		if path:
			root.get_texture().get_image().save_png(path if extent.x == 1920 else path.get_basename()+"-small.png")
		await _use(menu, "中間点を削除")
		_check(board._current().midpoints == [1.0,3.0,9.0], "指した印を消す")
		board.free()
	print("設定時間バー 成功 %d 失敗 %d" % [passed, failed])
	quit(int(failed > 0))
