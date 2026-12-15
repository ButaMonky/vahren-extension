extends "res://tests/editor_issue_1645_ruler_menu.gd"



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


# OK 直属の標準吹き出しを取得文字列とは別に識別する。
func _interval_popup(button: Button, warning: String) -> int:
	for panel in button.get_children(true):
		if panel is PopupPanel and panel.visible and panel.theme_type_variation == &"TooltipPanel":
			for label in panel.get_children(true):
				if label is Label and label.visible and label.text == warning:
					return panel.get_instance_id()
	return 0


# 入力先はそのままにして、マウスを動かさず選択した数値を置き換える。
func _type_interval(dialog: Window, value: String) -> void:
	dialog.frames.select_all()
	for c in value:
		for down in [true, false]:
			var event := InputEventKey.new()
			event.keycode = c.unicode_at(0)
			event.unicode = event.keycode
			event.pressed = down
			dialog.push_input(event, true)
	await _settle()
	await _settle()


# 確定前に0コマの案内を出し、無効のままの場合と180コマに直す場合を分けて確認する。
func _interval_warning(board: Control, before: Dictionary, path: String) -> void:
	board.edit_shot(before.duplicate(true))
	board.select_track(0)
	board.seek(5.0)
	await _settle()
	await _use(await _context(board, 1.0), "選択区間の長さを変更")
	var dialog := root.find_child("StoryLengthDialog", true, false) as Window
	_check(dialog != null and dialog.visible and dialog.interval and dialog.frames.text == "300", "選択区間で開始")
	if not dialog:
		return
	dialog.frames.grab_focus()
	dialog.frames.edit()
	await _type_interval(dialog, "0")
	var warning: String = dialog.ok.get_tooltip()
	_check(dialog.ok.disabled and warning == "指定した長さでは範囲に収まりません。", "0コマは無効")
	var motion := InputEventMouseMotion.new()
	motion.position = Vector2(dialog.position) + dialog.ok.get_global_rect().get_center()
	motion.global_position = motion.position
	motion.relative = Vector2.RIGHT
	root.push_input(motion, true)
	await create_timer(1.05).timeout
	await _settle()
	var popup := _interval_popup(dialog.ok, warning)
	_check(popup != 0, "無効なOKに警告を実表示")
	if path:
		root.get_texture().get_image().save_png(path.get_basename() + "-warning-%d.png" % root.size.y)
	await _type_interval(dialog, "00")
	_check(dialog.frames.text == "00" and dialog.ok.disabled and dialog.ok.get_tooltip() == warning
		and _interval_popup(dialog.ok, warning) == popup, "無効のままなら同じ警告を残す")
	await _type_interval(dialog, "180")
	_check(dialog.frames.has_focus() and dialog.gui_get_hovered_control() == dialog.ok, "入力先とOK上のマウスを保持")
	_check(dialog.seconds.text == "3" and not dialog.ok.disabled and dialog.ok.get_tooltip().is_empty(), "訂正後のOKは有効で案内なし")
	_check(_interval_popup(dialog.ok, warning) == 0, "訂正後はマウスを動かさなくても表示中の警告が消える")
	if path:
		root.get_texture().get_image().save_png(path.get_basename() + "-valid-%d.png" % root.size.y)
	_check(board.shot == before and board.time == 5.0 and board._history.is_empty(), "入力では作品と履歴を変更しない")
	dialog.ok.pressed.emit()
	await _settle()
	var after: Dictionary = board.shot.duplicate(true)
	_check(after.tracks[0].end == 6.0 and after.tracks[0].midpoints == [1.0,3.0,7.0], "訂正後に終点と後続点を移動")
	_check(board.undo_edit() and board.shot == before and not board.undo_edit()
		and board.redo_edit() and board.shot == after, "区間の訂正後も一括で取消・再実行")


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
		var before := board.shot.duplicate(true)
		var menu := await _context(board, 1.0)
		await _use(menu, "選択区間の長さを変更")
		var dialog := root.find_child("StoryLengthDialog", true, false) as Window
		if not dialog:
			_check(false, "長さの入力画面")
			quit(1)
			return
		_check(dialog.visible and dialog.seconds.text == "5" and dialog.frames.text == "300", "再生位置を含む区間")
		_check(dialog.seconds.has_focus() and dialog.seconds.has_selection(), "秒を選択")
		print("秒欄 ", dialog.seconds.get_rect(), " 最小 ", dialog.seconds.get_minimum_size(), " コマ欄 ", dialog.frames.get_rect())
		_check(dialog.seconds.get_rect().end.y < dialog.frames.position.y and dialog.frames.get_rect().end.y < dialog.ok.position.y, "入力欄の間隔")
		if path:
			root.get_texture().get_image().save_png(path if extent.x == 1920 else path.get_basename()+"-small.png")
		dialog.frames.text = "180"
		dialog.frames.text_changed.emit("180")
		_check(dialog.seconds.text == "3" and not dialog.ok.disabled, "フレームから秒")
		dialog.ok.pressed.emit()
		await _settle()
		_check(board._current().end == 6.0 and board._current().midpoints == [1.0,3.0,7.0], "最終区間の短縮")
		_check(board.undo_edit() and board.shot == before, "一括取消")
		await _settle()
		board.seek(2.5)
		await _use(await _context(board, 2.0), "選択区間の長さを変更")
		dialog = root.find_child("StoryLengthDialog", true, false)
		_check(dialog.frames.text == "60", "先頭の区間")
		dialog.seconds.text = "1.5"
		dialog.seconds.text_changed.emit("1.5")
		_check(dialog.frames.text == "90", "秒からフレーム")
		dialog.seconds.text_submitted.emit("1.5")
		await _settle()
		_check(board._current().end == 8.5 and board._current().midpoints == [1.0,3.5,9.5], "以降の点と終点を移動")
		_check(board.undo_edit() and board.redo_edit() and board._current().end == 8.5, "やり直し")
		board.undo_edit()
		await _settle()
		board._open_band_menu(0)
		await _settle()
		await _use(board.find_child("StoryBandMenu", true, false), "長さを変更")
		dialog = root.find_child("StoryLengthDialog", true, false)
		_check(dialog.frames.text == "360", "帯全体")
		dialog.frames.text = "1"
		dialog.frames.text_changed.emit("1")
		dialog.ok.pressed.emit()
		await _settle()
		_check(is_equal_approx(board._current().end, 2.0 + 3.0/60) and board._current().midpoints == [1.0,2.0 + 1.0/60,9.0], "1コマ指定でも始点・中間点・終点の3コマを確保")
		board.undo_edit()
		await _settle()
		var bar := board.find_child("StoryMainMenu", true, false)
		var edit := (bar.get_child(1) as MenuButton).get_popup()
		_choose(edit, "オブジェクトの長さを変更")
		await _settle()
		dialog = root.find_child("StoryLengthDialog", true, false)
		_check(dialog != null and dialog.visible and dialog.frames.text == "360", "編集から帯全体")
		dialog.seconds.text = "9"
		dialog.seconds.text_changed.emit("9")
		_check(not dialog.ok.disabled and dialog.frames.text == "540", "場面の終端を越える入力も可能")
		var escape := InputEventKey.new()
		escape.keycode = KEY_ESCAPE
		escape.pressed = true
		dialog.push_input(escape, true)
		await _settle()
		_check(not is_instance_valid(dialog) and board.shot == before, "Escで変更しない")
		board.edit_shot({"duration":0.3, "layer_order":"free","tracks":[
			{"id":"end","kind":"text","layer":1,"start":0.05,"end":0.1,"properties":{"text":"終端"}}]})
		board.select_track(0)
		await _settle()
		_choose(edit, "オブジェクトの長さを変更")
		await _settle()
		dialog = root.find_child("StoryLengthDialog", true, false)
		dialog.frames.text = "15"
		dialog.frames.text_changed.emit("15")
		dialog.ok.pressed.emit()
		await _settle()
		_check(board._current().end == board.shot.duration and board.Cuts.validate(board.shot).is_empty(), "端数があっても尺ぴったり")
		await _interval_warning(board, before, path)
		board.free()
	print("区間長 成功 %d 失敗 %d" % [passed, failed])
	quit(int(failed > 0))
