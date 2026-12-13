extends "res://tests/editor_issue_1645_mark_menu.gd"


func _cell(dialog: Window, x: int, text: String) -> void:
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.double_click = true
	click.pressed = true
	click.position = Vector2(x, 36)
	dialog._list.gui_input.emit(click)
	_check(dialog.field.visible and dialog.field.get_selected_text() == dialog.field.text, "セル編集と全選択")
	dialog.field.text = text
	dialog.field.text_submitted.emit(text)


func _command(menu: PopupMenu, label: String) -> void:
	_check(not _disabled(menu,label),label)
	_choose(menu,label)
	menu.hide()
	await _settle()


func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	root.gui_embed_subwindows = true
	var fit := root.get_node("ScreenFit")
	if root.size_changed.is_connected(fit.fit):
		root.size_changed.disconnect(fit.fit)
	var path := OS.get_environment("VAHREN_BAND_CAPTURE")
	for extent in [Vector2i(1920, 1080), Vector2i(1366, 768)]:
		root.size = extent
		root.content_scale_size = extent
		await _settle()
		var board := Board.new()
		root.add_child(board)
		board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		board.edit_shot({"duration": 40.0, "layer_order": "free", "tracks": [
			{"id": "a", "kind": "text", "layer": 1, "start": 1.0, "end": 5.0, "properties": {"text": "霧の渡し場"}},
			{"id": "b", "kind": "text", "layer": 21, "start": 3.0, "end": 8.0, "properties": {"text": "灯り"}}]})
		await _settle()
		var line := board._timeline
		line.set_scale_level(20)
		board.seek(1.0)
		var top := board.find_child("StoryMainMenu", true, false)
		top.actions["グリッド(BPM)の表示"].call()
		var menu := await _ruler(board)
		_check(menu.is_item_checked(_index(menu,"グリッド(BPM)の表示")), "メニュー間で表示を共有")
		var options := _sub(menu,"オプション")
		_choose(options,"グリッド(BPM)の設定")
		menu.hide()
		await _settle()
		var dialog := root.find_child("StoryTempoDialog",true,false) as Window
		_check(dialog.size == Vector2i(324,257) and dialog._list.get_rect() == Rect2(12,12,300,200), "実測窓")
		_check(dialog._cell_text(0,0) == "00:00:00" and dialog._cell_text(0,1) == "120" and dialog._cell_text(0,2) == "4", "初期値")
		_cell(dialog,142,"90")
		_cell(dialog,195,"3")
		_cell(dialog,253,"0.25")
		_cell(dialog,54,"00:02:15")
		await _settle()
		if path:
			root.get_texture().get_image().save_png(path if extent.x == 1920 else path.get_basename() + "-small.png")
		_check(not board.shot.has("tempo_grid"), "確定前は元のまま")
		dialog.ok.pressed.emit()
		await _settle()
		_check(board.shot.tempo_grid[0] == {"start":135.0,"bpm":90.0,"beat":3,"offset":0.25,"locked":false}, "実機の4列と一致")
		line.scroll_to_time(135.0)
		_check(line.pixel(135.0) < line.size.x and line.tempo.hit(line,line.pixel(135.0)) == 0, "場面の先までスクロール")
		line.scroll_to_time(0.0)
		_check(board.undo_edit() and not board.shot.has("tempo_grid"), "取り消し")
		await _settle()
		await _command(await _ruler(board),"グリッド(BPM)区間を追加")
		_check(board.shot.tempo_grid.size() == 2 and board.shot.tempo_grid[1].start == 2.0, "目盛りの右クリック位置に追加")
		await _drag(line,2.0,40)
		var at: float = board.shot.tempo_grid[1].start
		_check(at > 2.0 and board.time == 1.0 and board.shot.tracks[0].start == 1.0, "開始点のみ移動")
		await _command(await _mark_menu(board,at),"グリッド(BPM)区間をロック")
		await _drag(line,at,40)
		_check(board.shot.tempo_grid[1].start == at and board.shot.tempo_grid[1].locked, "移動ロック")
		await _drag(line,at,0,true)
		dialog = root.find_child("StoryTempoDialog",true,false)
		_cell(dialog,142,"99")
		dialog.close_requested.emit()
		await _settle()
		_check(board.shot.tempo_grid[0].bpm == 120.0, "閉じて破棄")
		await _command(await _mark_menu(board,at),"グリッド(BPM)区間をロック")
		await _command(await _mark_menu(board,at),"グリッド(BPM)区間を削除")
		_check(board.shot.tempo_grid.size()==1 and board.redo_edit()==false,"削除")
		line.tempo._add(board,1800.0)
		line.tempo._add(board,1800.0 + 1.0 / line.FPS)
		_check(board.shot.tempo_grid.size() == 3, "30分以降の隣接コマを区別")
		top.actions["グリッド(BPM)の表示"].call()
		_check(not line.show_tempo and line.scroll_length() < 1800.0, "非表示で横スクロールの末尾を戻す")
		board.free()
	print("拍のグリッド 成功 %d 失敗 %d" % [passed,failed])
	quit(int(failed > 0))
