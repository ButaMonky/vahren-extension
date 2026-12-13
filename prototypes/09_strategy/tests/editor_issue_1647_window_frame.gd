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
			var at := Vector2.ONE * (edge + 11)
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
			var capture := OS.get_environment("VAHREN_BAND_CAPTURE")
			if id == "color" and root.size.x == 1920 and not capture.is_empty():
				win.get_texture().get_image().save_png(capture)
			if id == "color":
				_check(not panel.targets.get_popup().visible, "見出しのドラッグでは対象を開かない")
				_drag_frame(win, at, Vector2.ZERO)
				await create_timer(0.45).timeout
				_check(panel.targets.get_popup().visible, "アイコンのクリックで対象を開く")
				panel.targets.get_popup().hide()
				await _settle()
				_drag_frame(win, at, Vector2.ZERO)
				var frame := panel.get_parent()
				_check(not frame._pending.is_stopped(), "単クリックの判定待ち")
				_right_click(win, panel.title)
				_check(frame._pending.is_stopped(), "右メニューを開いたら待ちを解除")
				for popup in win.find_children("*", "PopupMenu", true, false):
					if popup.visible:
						popup.hide()
				await _settle()
			var close := Vector2(win.size.x - edge - 12, edge + 11)
			_drag_frame(win, close, Vector2.ZERO)
			await _settle()
			_check(not win.visible, id + " 閉じるは移動しない")
			layout._set_open(id, true)
			await _settle()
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
