extends "res://tests/editor_issue_1645_layer_gesture.gd"


func _press(code: Key, echo := false, shift := false) -> void:
	var e := InputEventKey.new()
	e.keycode = code
	e.pressed = true
	e.echo = echo
	e.shift_pressed = shift
	root.push_input(e, true)
	e.pressed = false
	root.push_input(e, true)


func _field() -> LineEdit:
	return board.find_child("StoryLayerName", true, false) as LineEdit


func _submit_name(title: String) -> void:
	var field := _field()
	if field != null:
		field.text = title
		field.text_submitted.emit(title)
	await _settle()


func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	root.gui_embed_subwindows = true
	var path := OS.get_environment("VAHREN_BAND_CAPTURE")
	root.add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	line = board._timeline
	for extent in [Vector2i(1920, 1080), Vector2i(1366, 768)]:
		root.size = extent
		await _settle()
		board.edit_shot({"duration": 8.0, "layer_order": "free", "tracks": [
			{"id":"a", "name":"朝", "kind":"text", "layer":1, "start":0.0, "end":3.0, "properties":{"text":"霧の渡し場"}},
			{"id":"b", "name":"舟", "kind":"text", "layer":2, "start":3.0, "end":5.0, "properties":{"text":"舟だ"}},
			{"id":"c", "name":"岸", "kind":"text", "layer":2, "start":5.0, "end":8.0, "properties":{"text":"岸だ"}},
			{"id":"d", "kind":"text", "layer":3, "start":6.0, "end":7.0, "properties":{"text":"川"}}]})
		board.select_track(0)
		await _settle()
		_send(2, true)
		_check(line._order_drag and line._order_source == 2, "段名を押した状態")
		_press(KEY_F2)
		await _settle()
		_check(_field() != null and _field().text == "Layer2", "押した段の名前")
		if path:
			root.get_texture().get_image().save_png(path if extent.x == 1920 else path.get_basename() + "-small.png")
		_send(2, false)
		await _submit_name("対岸")
		_check(Board.Layers.title(board.shot, 2) == "対岸" and board.shot.tracks[0].name == "朝", "段名だけ変更")
		_check(board._preview_hidden_ids.is_empty() and not line._order_drag, "解放で隠さない")
		line.grab_focus()
		_press(KEY_F2)
		await _settle()
		_check(_field() != null and _field().text == "朝", "通常は帯名")
		await _submit_name("朝霧")
		_check(board.shot.tracks[0].name == "朝霧", "帯名を反映")
		_send(2, true)
		_press(KEY_DELETE, true)
		_press(KEY_DELETE, false, true)
		_check(line._order_drag and board.shot.tracks.size() == 4, "キー反復・修飾時は削除しない")
		_press(KEY_DELETE)
		_send(2, false)
		_check(board.shot.tracks.size() == 2 and board.shot.tracks[0].id == "a" and board.shot.tracks[1].layer == 2, "押した段を丸ごと削除")
		_check(board.undo_edit() and board.shot.tracks.size() == 4 and Board.Layers.title(board.shot, 2) == "対岸", "1回で復元")
		_send(2, true)
		_move(3)
		_press(KEY_DELETE)
		_press(KEY_F2)
		_check(line._order_drag and board.shot.tracks.size() == 4 and _field() == null, "並べ替え中は無効")
		_press(KEY_ESCAPE)
		_press(KEY_DELETE)
		_check(board.shot.tracks.size() == 4 and board.selected == 0, "Esc後も解放まで別の帯を保護")
		_send(2, false)
		board.select_track(0)
		board._layer_action(1, 3, 2)
		for code in [KEY_DELETE, KEY_F2]:
			_send(2, true)
			_press(code)
			_press(KEY_DELETE)
			_send(2, false)
			_check(board.shot.tracks.size() == 4 and board.selected == 0 and _field() == null and board._preview_hidden_ids.is_empty(), "鍵付き段を保護")
		_send(4, true)
		_press(KEY_F2)
		await _settle()
		_send(4, false)
		await _submit_name("空")
		_check(Board.Layers.title(board.shot, 4) == "空", "空き段を改名")
	board.free()
	print("段名キー 成功 %d 失敗 %d" % [passed, failed])
	quit(int(failed > 0))
