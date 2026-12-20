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
	await _modified_mnemonics(board)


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


# ショートカットの修飾キーを別窓メニューのアクセスキーとして受け取らない。
func _modified_mnemonics(board: Board) -> void:
	var layout := board._panel_layout
	for id: String in ["text", "preview"]:
		layout._set_open(id, true)
		await _settle()
		layout._detach(id)
		await _settle()
	var panel: Control = layout._panels["text"]
	var win := _detached(board, "text", panel)
	var other := _detached(board, "preview", layout._panels["preview"])
	if not win or not other:
		return
	win.size = Vector2i(470, 420)
	win.position = DisplayServer.screen_get_usable_rect(win.current_screen).position + Vector2i(150, 150)
	other.size = Vector2i(500, 420)
	other.position = DisplayServer.screen_get_usable_rect(other.current_screen).position + Vector2i(650, 150)
	await _settle()
	var host := panel.get_parent()
	var edge := int(host.edge)
	var original := Rect2i(win.position, win.size)
	var other_rect := Rect2i(other.position, other.size)
	var other_mode := other.mode
	var shot := board.shot.duplicate(true)
	var history := board.get_edit_history()
	var selected := board.selected
	var time := board.time
	var dirty := board.is_edit_dirty()
	var closes: Array[int] = []
	win.close_requested.connect(func(): closes.append(1))
	var cases: Array = [
		["通常窓のR", KEY_R, 0, 0],
		["Ctrl+C", KEY_C, KEY_MASK_CTRL, 0],
		["Meta+C", KEY_C, KEY_MASK_META, 0],
		["Ctrl+Shift+C", KEY_C, KEY_MASK_CTRL | KEY_MASK_SHIFT, 0],
		["Ctrl+M", KEY_M, KEY_MASK_CTRL, 0],
		["Meta+S", KEY_S, KEY_MASK_META, 0],
		["修飾なしM", KEY_M, 0, 1],
		["修飾なしC", KEY_C, 0, 2],
	]
	for c: Array in cases:
		var title: String = c[0]
		var expected: int = c[3]
		_drag_frame(win, Vector2(edge + 19, edge + 11), Vector2.ZERO)
		await _settle()
		var menu := win.get_node_or_null("StoryWindowIconMenu") as PopupMenu
		if not _check(menu != null and menu.visible, title + "：実メニュー"):
			return
		var close_index := menu.get_item_index(6)
		var restore_index := menu.get_item_index(1)
		if not _check(close_index >= 0 and restore_index >= 0 and menu.is_item_disabled(restore_index)
				and not menu.is_item_disabled(close_index), title + "：項目の可否"):
			return
		_check(menu.get_item_accelerator(close_index) == (KEY_MASK_ALT | KEY_F4), title + "：Alt+F4の登録")
		var fired: Array[int] = []
		menu.id_pressed.connect(func(id: int): fired.append(id))
		var event := InputEventKey.new()
		event.keycode = c[1]
		event.ctrl_pressed = bool(c[2] & KEY_MASK_CTRL)
		event.meta_pressed = bool(c[2] & KEY_MASK_META)
		event.shift_pressed = bool(c[2] & KEY_MASK_SHIFT)
		event.pressed = true
		menu.push_input(event, true)
		await _settle()
		var kept := is_instance_valid(menu) and menu.visible
		if expected == 0:
			_check(fired.is_empty() and kept and win.visible and host._operation < 0 and closes.is_empty(),
				title + "：別窓コマンドを実行しない")
		elif expected == 1:
			_check(fired == [2] and not kept and win.visible and host._operation == 2 and closes.is_empty(),
				title + "：移動だけを開始")
		else:
			_check(fired == [6] and not kept and not win.visible and closes.size() == 1,
				title + "：その別窓だけを閉じる")
		_check(Rect2i(win.position, win.size) == original and other.visible and other.mode == other_mode
			and Rect2i(other.position, other.size) == other_rect, title + "：窓の配置不変")
		_check(board.shot == shot and board.get_edit_history() == history and board.selected == selected
			and board.time == time and board.is_edit_dirty() == dirty, title + "：作品・選択・時刻・履歴不変")
		if kept:
			menu.hide()
			await _settle()
		if host._operation >= 0:
			_press(win, KEY_ESCAPE)
			await _settle()
		if not win.visible and expected != 2:
			return
