# 本文と手動名の切替を実際のF2入力欄と履歴で検査する。
# 入力欄の位置と帯の画面も記録する。
extends "res://tests/editor_issue_1645_layer_keys.gd"

# 現在の帯の表示を確認する。
func _caption() -> String:
	return board._band_caption(board._current())


# F2のウィンドウを開く。
func _open_name() -> void:
	line.grab_focus()
	_press(KEY_F2)
	await _settle()


# 本文の変更から手動名の消去までを試す。
func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	root.gui_embed_subwindows = true
	root.add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	line = board._timeline
	await _settle()
	board.edit_shot({"duration":8.0, "layer_order":"free", "tracks":[
		{"id":"text1","kind":"text","layer":1,"start":0.0,"end":6.0,"properties":{"text":"霧の渡し場"}},
		{"id":"text2","kind":"text","layer":2,"start":1.0,"end":5.0,"properties":{"text":"出発"}}]})
	board.select_track(1)
	board.seek(1.5)
	await _settle()
	_check(_caption() == "出発", "本文表示")
	var body := board.find_child("TextBody", true, false) as TextEdit
	body.text = "船を出すぞ。\n急げ！"
	body.text_changed.emit()
	await _settle()
	_check(_caption() == "船を出すぞ。", "一行目")
	_check(board.undo_edit() and _caption() == "出発", "本文Undo")
	_check(board.redo_edit() and _caption() == "船を出すぞ。", "本文Redo")
	await _settle()
	await _open_name()
	var field := _field()
	_check(field != null and field.text.is_empty(), "未命名の改名欄は空")
	if field != null:
		print("実寸 ", field.get_window().size, field.get_global_rect())
		_check(field.get_window().size == Vector2i(358,45), "改名窓内寸")
		_check(field.get_global_rect() == Rect2(46,12,300,21), "入力欄")
		var path := OS.get_environment("VAHREN_BAND_CAPTURE")
		if not path.is_empty():
			var im := root.get_texture().get_image()
			im.save_png(path)
			im.get_region(Rect2i(740,460,440,145)).save_png(path.get_basename()+"-dialog.png")
		field.text = "渡し守"
		var enter := InputEventKey.new()
		enter.keycode = KEY_ENTER
		enter.pressed = true
		field.get_window().push_input(enter, true)
		await _settle()
		_check(_caption() == "渡し守", "手動名")
		await _open_name()
		_check(_field() != null and _field().text == "渡し守", "再表示")
		if _field() != null:
			_field().text = "取消"
			var e := InputEventKey.new()
			e.pressed = true
			e.keycode = KEY_ESCAPE
			_field().get_window().push_input(e, true)
			await _settle()
			_check(_field() == null and _caption() == "渡し守", "Escで取消")
		if _field() == null:
			await _open_name()
		await _submit_name("")
		_check(_caption() == "船を出すぞ。", "空欄で復帰")
		_check(board.undo_edit() and _caption() == "渡し守", "改名Undo")
		_check(board.redo_edit() and _caption() == "船を出すぞ。", "改名Redo")
	board.free()
	print("帯名 成功 %d 失敗 %d" % [passed,failed])
	quit(int(failed > 0))
