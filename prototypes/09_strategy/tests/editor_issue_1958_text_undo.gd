extends "res://tests/editor_issue_1637_detail_panels.gd"


func _key(box: TextEdit, code: Key, ctrl := true, shift := false) -> void:
	box.grab_focus()
	for down in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.ctrl_pressed = ctrl
		event.shift_pressed = shift
		event.pressed = down
		box.get_window().push_input(event, true)
	await _settle()


func _note(id: String, layer: int, body: String) -> Dictionary:
	return {"kind":"text", "id":id, "layer":layer, "start":0.0, "end":6.0,
		"properties":{"text":body}}


func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(1920,1080)
	var board := Board.new()
	root.add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	board.edit_shot({"duration":8.0,"layer_order":"free","tracks":[]})
	board._panel_layout._set_open("text",true)
	var panel := board._text_panel
	var box := panel.text_box
	for same in ["", "x"]:
		var child := board._new_track(Board.Cuts.COMPOSITION)
		child.merge({"layer":3,"start":0.0,"end":6.0,"shot":{"duration":8.0,
			"layer_order":"free","tracks":[_note("note",1,same)]}},true)
		board.edit_shot({"duration":8.0,"layer_order":"free",
			"tracks":[_note("note",1,"A-original"),_note("other",2,same),child]})
		board.select_track(0)
		await _settle()
		_check(box.text=="A-original" and box.is_visible_in_tree(),"本文の初期値")
		await _key(box,KEY_A)
		if same.is_empty():
			await _key(box,KEY_BACKSPACE,false)
		else:
			box.insert_text_at_caret(same)
			await _settle()
		_check(board.shot.tracks[0].properties.text==same and box.has_undo(),"本文から設定へ")
		board.select_track(0)
		await _settle()
		board._panel_layout._detach("text")
		await _settle()
		_check(box.get_window()!=root and box.has_undo(),"分離後の履歴")
		await _key(box,KEY_Z)
		_check(box.text=="A-original" and panel.source.text==box.text,"別窓で取り消し")
		await _key(box,KEY_Z,true,true)
		_check(box.text==same and board.shot.tracks[0].properties.text==same,"別窓でやり直し")
		board._panel_layout._integrate("text")
		await _settle()
		await _key(box,KEY_Z)
		_check(box.text=="A-original" and panel.source.text==box.text and box.has_redo(),"再選択後も取り消し")
		await _key(box,KEY_Z,true,true)
		_check(box.text==same and board.shot.tracks[0].properties.text==same,"同じ帯でやり直し")
		board.select_track(1)
		await _settle()
		await _isolated(board,same,"別の帯")
		board.select_track(0)
		await _settle()
		box.insert_text_at_caret("追加")
		await _settle()
		await _key(box,KEY_Z)
		_check(box.has_redo() and box.text==same,"やり直しを用意")
		board.select_track(1)
		await _settle()
		await _isolated(board,same,"やり直しを引き継がない")
		board.select_track(0)
		await _settle()
		box.insert_text_at_caret("親")
		await _settle()
		await _key(box,KEY_A)
		await _key(box,KEY_BACKSPACE,false)
		_check(box.has_undo() and box.text.is_empty(),"親の取り消しを用意")
		board._navigation.enter(board,board.shot.tracks[2])
		board.select_track(0)
		await _settle()
		await _isolated(board,same,"同じIDの子")
		board._navigation.back_to(board,0)
		_check(board.undo_edit() and board.shot.tracks[0].properties.text.contains("親"),"作品の取り消し")
		_check(board.redo_edit() and board.shot.tracks[0].properties.text=="","作品のやり直し")
	board.free()
	print("本文の取り消し 成功 ",passed," 失敗 ",failed)
	quit(int(failed>0))


func _isolated(board: Board, expected: String, label: String) -> void:
	var panel := board._text_panel
	var box := panel.text_box
	var before := board.shot.duplicate(true)
	var history := board.get_edit_history()
	_check(not box.has_undo() and not box.has_redo(),label+" 履歴なし")
	await _key(box,KEY_Z)
	_check(box.text==expected and panel.source.text==expected and board.shot==before,label+" 取り消し直後")
	await _key(box,KEY_Z,true,true)
	_check(box.text==expected and panel.source.text==expected,label+" 両欄を維持")
	_check(board.shot==before and board.get_edit_history()==history,label+" 作品と履歴を維持")
