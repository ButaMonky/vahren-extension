# 5枚は独自の見出しを使う。四隅・四辺・移動・閉じるを実際の別窓で確認する。
extends "res://tests/editor_issue_1631_panel_windows.gd"


func _exercise(board: Board) -> void:
	var layout := board._panel_layout
	var original := board.shot.duplicate(true)
	for id: String in ["color", "curve", "layer", "text", "scenes", "preview"]:
		layout._set_open(id, true)
		await _settle()
		layout._detach(id)
		await _settle()
		var panel: Control = layout._panels[id]
		var win := _detached(board, id, panel)
		if not win:
			continue
		_check(win.borderless == (id != "preview"), id + " 枠の種類")
		if win.borderless:
			win.size = Vector2i(470, 420)
			win.position = DisplayServer.screen_get_usable_rect(win.current_screen).position + Vector2i(150, 150)
			await _settle()
			var edge := int(panel.get_parent().edge)
			_check(edge > 0 and Vector2i(panel.size) == win.size - Vector2i.ONE * edge * 2, id + " 内寸")
			var at := Vector2(edge + 60, edge + 11)
			var before := win.position
			_drag_frame(win, at, Vector2(41, 26))
			await _settle()
			_check(win.position == before + Vector2i(41, 26), id + " 見出しを移動 " + str(win.position))
			for x: int in [-1, 0, 1]:
				for y: int in [-1, 0, 1]:
					if x == 0 and y == 0:
						continue
					var size := win.size
					var pos := win.position
					var point := Vector2(2 if x < 0 else size.x - 2 if x > 0 else 90,
						2 if y < 0 else size.y - 2 if y > 0 else 90)
					_drag_frame(win, point, Vector2(x * 7, y * 9))
					_check(win.size == size + Vector2i(absi(x) * 7, absi(y) * 9)
						and win.position == pos + Vector2i(mini(x, 0) * 7, mini(y, 0) * 9),
						id + " 辺と角 " + str(x, y, win.size, win.position))
			await _settle()
			_check(_shown(panel), id + " 調整後に収まる")
			if id == "color":
				_check(not panel.targets.get_popup().visible, "見出しのドラッグでは対象を開かない")
				_drag_frame(win, at, Vector2.ZERO)
				await create_timer(0.45).timeout
				_check(panel.targets.get_popup().visible, "見出しのクリックで対象を開く")
				panel.targets.get_popup().hide()
				await _settle()
			await _icon_commands(board, win, id, edge)
			var close := Vector2(win.size.x - edge - 12, edge + 11)
			_drag_frame(win, close, Vector2.ZERO)
			await _settle()
			_check(not win.visible, id + " 閉じるは移動しない")
			layout._set_open(id, true)
			await _settle()
		if win.borderless:
			await _choose_icon(win, int(panel.get_parent().edge), 0)
		else:
			layout._integrate(id)
		await _settle()
		_check(panel.get_window() == root and _shown(panel), id + " 親に戻す")
		layout._set_open(id, false)
		await _settle()
	_check(board.shot == original, "作品は不変")


func _drag_frame(win: Window, point: Vector2, delta: Vector2) -> void:
	var hover := InputEventMouseMotion.new()
	hover.position = point
	hover.global_position = point
	win.push_input(hover, true)
	for pressed: bool in [true, false]:
		var click := InputEventMouseButton.new()
		click.position = point
		click.global_position = point
		click.button_index = MOUSE_BUTTON_LEFT
		click.pressed = pressed
		win.push_input(click, true)
		if pressed and delta != Vector2.ZERO:
			var motion := InputEventMouseMotion.new()
			motion.position = point + delta
			motion.global_position = motion.position
			motion.relative = delta
			motion.button_mask = MOUSE_BUTTON_MASK_LEFT
			win.push_input(motion, true)


func _choose_icon(win: Window, edge: int, command: int) -> void:
	_drag_frame(win, Vector2(edge + 19, edge + 11), Vector2.ZERO)
	await _settle()
	var menu := win.get_node_or_null("StoryWindowIconMenu") as PopupMenu
	if not _check(menu != null and menu.visible, "アイコンから表示 " + str(command)):
		return
	_check(menu.get_item_index(1) == 2 and menu.item_count == 9 and menu.is_item_separator(1) and menu.is_item_separator(7), "配置と区切り")
	_check(menu.is_item_disabled(2) != win.maximized and menu.is_item_disabled(6) == win.maximized, "復元と最大化")
	if command == 2 and root.size.x == 1920 and win.title.contains("テキスト ["):
		var path := OS.get_environment("VAHREN_BAND_CAPTURE")
		if not path.is_empty():
			menu.get_texture().get_image().save_png(path)
	var index := menu.get_item_index(command)
	if _check(index >= 0 and not menu.is_item_disabled(index), "有効な項目 " + str(command)):
		if command in [1, 2, 3]:
			_press(menu, [KEY_NONE, KEY_R, KEY_M, KEY_S][command])
		else:
			menu.set_focused_item(index)
			_press(menu, KEY_ENTER)
	await _settle()


func _press(win: Window, key: Key) -> void:
	var event := InputEventKey.new()
	event.keycode = key
	event.pressed = true
	if win is PopupMenu and key == KEY_ENTER:
		event.window_id = win.get_window_id()
		Input.parse_input_event(event)
		var release := event.duplicate() as InputEventKey
		release.pressed = false
		Input.parse_input_event(release)
	else:
		win.push_input(event, true)


func _icon_commands(board: Board, win: Window, id: String, edge: int) -> void:
	var original := Rect2i(win.position, win.size)
	await _choose_icon(win, edge, 5)
	_check(win.maximized, id + " 最大化")
	await _choose_icon(win, 0, 1)
	_check(not win.maximized and Rect2i(win.position, win.size) == original, id + " 復元")
	if id != "color":
		return
	await _choose_icon(win, edge, 2)
	_press(win, KEY_LEFT)
	_check(win.position.x < original.position.x, "左へ移動")
	_press(win, KEY_ESCAPE)
	_check(win.position == original.position, "移動取消")
	await _choose_icon(win, edge, 3)
	_press(win, KEY_RIGHT)
	_press(win, KEY_ENTER)
	_check(win.size.x > original.size.x, "サイズ変更の確定")
	await _choose_icon(win, edge, 4)
	_check(win.mode == Window.MODE_MINIMIZED, "最小化")
	win.mode = Window.MODE_WINDOWED
	await _settle()
	await _choose_icon(win, edge, 6)
	_check(not win.visible, "メニューから閉じる")
	board._panel_layout._set_open(id, true)
	await _settle()
