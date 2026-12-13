# 通常の位置・寸法と最大化を別々に保つ。
extends "res://tests/editor_issue_1631_panel_windows.gd"


func _exercise(board: Board) -> void:
	var layout := board._panel_layout
	var original := board.shot.duplicate(true)
	for id: String in ["color", "preview"]:
		layout._set_open(id, true)
		await _settle()
		var panel: Control = layout._panels[id]
		await _action(board, id, DETACH)
		var win := _detached(board, id, panel)
		if not win:
			continue
		var size := Vector2i(296, 533) if id == "color" else Vector2i(750, 430)
		var inside := size
		if id == "color":
			size += Vector2i.ONE * 2 * int(panel.get_parent().edge)
		win.size = size
		await _settle()
		var pos := DisplayServer.screen_get_usable_rect(win.current_screen).position + Vector2i(160, 141)
		win.position = pos
		await _settle()
		_check(win.position == pos and win.size == size, id + " 通常位置")
		_toggle(win, true)
		await _settle()
		_check(_maximized(win) and win.size.x > size.x and _shown(panel), id + " 最大化")
		layout._set_open(id, false)
		await _settle()
		layout._set_open(id, true)
		await _settle()
		_check(_maximized(win) and _shown(panel), id + " 閉じて再表示")
		_toggle(win, false)
		await _settle()
		print(id, " 再表示 ", win.position, win.size)
		_check(win.position == pos and win.size == size, id + " 再表示後に通常位置へ復元")
		_toggle(win, true)
		await _settle()
		await _action(board, id, INTEGRATE)
		await _action(board, id, DETACH)
		win = _detached(board, id, panel)
		if not win:
			continue
		_check(_maximized(win) and win.size.x > size.x, id + " 再分離後も最大化")
		_toggle(win, false)
		await _settle()
		_check(Vector2i(panel.size) == inside, id + " 復元した内寸 " + str(panel.size))
		print(id, " 再分離 ", win.position, win.size)
		_check(win.position == pos and win.size == size and _shown(panel), id + " 再分離後に通常位置へ復元")
		var path := OS.get_environment("VAHREN_BAND_CAPTURE")
		if id == "color" and root.size.x == 1920 and not path.is_empty():
			win.get_texture().get_image().save_png(path)
		await _action(board, id, INTEGRATE)
		layout._set_open(id, false)
		await _settle()
	_check(board.shot == original, "台本を維持")


# 枠なしは見出しから操作し、状態フラグだけでなく作業領域との一致を調べる。
func _maximized(win: Window) -> bool:
	if not win.borderless:
		return win.mode == Window.MODE_MAXIMIZED
	return Rect2i(win.position, win.size) == DisplayServer.screen_get_usable_rect(win.current_screen)


func _toggle(win: Window, expand: bool) -> void:
	if not win.borderless:
		win.mode = Window.MODE_MAXIMIZED if expand else Window.MODE_WINDOWED
		return
	for pressed: bool in [true, false]:
		var click := InputEventMouseButton.new()
		click.position = Vector2(16, 16)
		click.global_position = click.position
		click.button_index = MOUSE_BUTTON_LEFT
		click.pressed = pressed
		click.double_click = pressed
		win.push_input(click, true)
