extends "res://tests/editor_issue_1635_panel_lists.gd"


func _send(panel: Control, y: int, button: int, down := false) -> void:
	var point := panel.get_global_transform_with_canvas() * Vector2(52, y)
	var event: InputEventMouse
	if button:
		var click := InputEventMouseButton.new()
		click.button_index = button
		click.pressed = down
		event = click
	else:
		event = InputEventMouseMotion.new()
		event.button_mask = MOUSE_BUTTON_MASK_RIGHT if down else 0
	event.global_position = point
	event.position = point
	panel.get_window().push_input(event, true)


func _right(panel: Control, shift: int) -> void:
	_send(panel,93,0)
	_send(panel,93,MOUSE_BUTTON_RIGHT,true)
	await _settle()
	_check(panel.get_window().find_child("StoryListMenu",true,false) == null,"押した時点ではメニューなし")
	_send(panel,93 + shift,0,true)
	_send(panel,93 + shift,MOUSE_BUTTON_RIGHT)
	await _settle()


func _item(index: int, start: float, end: float) -> Dictionary:
	return {"kind":"text","id":"t%d" % index,"layer":index+1,"name":"円","properties":{"text":"円"},"start":start,"end":end}


func _run() -> void:
	root.gui_embed_subwindows = true
	root.mode = Window.MODE_WINDOWED
	var fit := root.get_node("ScreenFit")
	if root.size_changed.is_connected(fit.fit):
		root.size_changed.disconnect(fit.fit)
	for extent in [Vector2i(1920,1080),Vector2i(1366,768)]:
		root.size = extent
		root.content_scale_size = extent
		await _settle()
		var board := Board.new()
		root.add_child(board)
		board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		var tracks := [_item(0,40.0/30,4),_item(1,0,22.0/30),_item(2,0,4),_item(3,0,4)]
		for i in range(4,56):
			tracks.append(_item(i,2,3))
		board.edit_shot({"duration":4.0,"layer_order":"free","tracks":tracks})
		board._panel_layout._set_open("objects",true)
		var panel := board._objects
		await _settle()
		if extent.x == 1920:
			var split := board.find_child("StoryColumnSplit",true,false) as SplitContainer
			split.split_offset += int(panel.size.x) - 360
			await _settle()
		var original := board.shot.duplicate(true)
		board.seek(21.0/30)
		_check(panel.rows == [1,2,3],"21コマ目")
		_send(panel,36,0)
		_send(panel,36,MOUSE_BUTTON_RIGHT,true)
		var old_selection := board.selected
		board._set_playing(true)
		board._process(1.0/30)
		board._set_playing(false)
		_send(panel,36,MOUSE_BUTTON_RIGHT)
		await _settle()
		_check(root.find_child("StoryListMenu",true,false) == null and board.selected == old_selection,"右押下中に行が変わったら中止")
		_check(panel.rows == [2,3],"再生で22コマへ %s" % str(panel.rows))
		_check(panel._row_at(Vector2(52,50)) == 0 and panel._row_at(Vector2(52,51)) == 1,"28px間隔")
		await _click(panel,52,1)
		_check(board.selected == 3,"現在の2行目")
		_send(panel,36,0)
		await _settle()
		var capture := OS.get_environment("VAHREN_BAND_CAPTURE")
		if not capture.is_empty():
			root.get_texture().get_image().get_region(Rect2i(panel.get_global_rect())).save_png(capture.replace(".png","-%d.png" % extent.y))
		board._remove_bands(false)
		_check(panel.rows == [2], "同じ時刻でも削除で更新")
		_check(board.undo_edit() and panel.rows == [2,3], "取り消しで復帰")
		board.seek(40.0/30)
		_check(panel.rows == [0,2,3],"開始コマで出現")
		board.seek(4.0)
		_check(panel.rows == [0,2,3],"最終表示コマ")
		board.seek(0.0)
		_check(panel.rows == [1,2,3],"逆向きに移動")
		board.seek(2.0)
		_check(panel.rows.size() == 55,"多数の帯")
		await _right(panel,-14)
		_check(panel._scroll.value == 0.5 and panel._row_at(Vector2(52,37)) == 1,"半行送り")
		await _right(panel,-42)
		board.seek(2.5)
		_check(panel._scroll.value == 2 and board.selected == 3,"再生位置だけの変更で右送り維持")
		_check(board.find_child("StoryListMenu",true,false) == null and board.shot == original,"ドラッグで選択や作品を変えない")
		await _right(panel,0)
		var popup := root.find_child("StoryListMenu",true,false) as PopupMenu
		_check(popup != null and popup.visible and popup.get_item_text(0) == "切り取り" and board.selected == 5,"右クリックの対象")
		if popup:
			popup.hide()
			await _settle()
		board._panel_layout._detach("objects")
		await _settle()
		panel._scroll.value = 0
		await _settle()
		await _right(panel,-56)
		_check(panel.get_window() != root and panel._scroll.value == 2,"別窓2行送り")
		await _click(panel,50,0)
		_check(board.selected == 3,"別窓で送り後の選択")
		board.seek(22.0/30)
		_check(panel.rows == [2,3] and panel._scroll.value == 0,"別窓でも時刻追従")
		await _click(panel,panel.size.x - 36,0)
		_check(board.shot.tracks[2].get("locked",false) and panel.rows == [2,3],"対象がずれず施錠")
		await _click(panel,panel.size.x - 14,1)
		_check(board._preview_state(board.shot.tracks[3]) == "非表示" and panel.rows == [2,3],"非表示も残る")
		board._panel_layout._integrate("objects")
		await _settle()
		board.free()
	print("コマの一覧 成功 %d 失敗 %d" % [passed,failed])
	quit(int(failed > 0))
