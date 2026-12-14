extends "res://tests/editor_issue_1645_layer_view_menu.gd"


func _submit(board: Control, text: String) -> void:
	var field := board.find_child("StoryLayerName", true, false) as LineEdit
	field.text = text
	field.text_submitted.emit(text)
	await _settle()


func _rename_empty(board: Control, layer: int, text: String) -> void:
	board._open_layer_menu(-1, layer)
	await _settle()
	var menu := board.find_child("StoryLayerMenu", true, false) as PopupMenu
	var i := _index(menu, "レイヤー名を変更")
	_check(i >= 0 and not menu.is_item_disabled(i), "空き段の名前変更")
	menu.id_pressed.emit(menu.get_item_id(i))
	menu.hide()
	await _submit(board, text)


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
		board.edit_shot({"duration": 10.0, "layer_order": "free", "tracks": [
			{"id": "a", "kind": "text", "name": "朝", "layer": 1, "start": 0.0, "end": 3.0, "properties": {"text": "霧の渡し場"}},
			{"id": "b", "kind": "text", "name": "夕", "layer": 1, "start": 4.0, "end": 7.0, "properties": {"text": "どこへ行く？"}}]})
		board.select_track(0)
		board._panel_layout._set_open("layer", true)
		await _settle()
		var bar := board.find_child("StoryMainMenu", true, false)
		var edit := (bar.get_child(1) as MenuButton).get_popup()
		var layers := _sub(edit, "レイヤー操作")
		_choose(layers, "現在のレイヤー名を変更")
		await _submit(board, "台詞")
		_check(board.shot.tracks[0].name == "朝" and board.shot.tracks[1].name == "夕", "複数の帯は名を保持")
		_check(board._layer_panel._title.text.ends_with("台詞"), "レイヤー設定の見出し")
		await _rename_empty(board, 3, "立ち絵")
		_check(Board.Layers.title(board.shot, 3) == "立ち絵", "空段に名前")
		if path:
			root.get_texture().get_image().save_png(path if extent.x == 1920 else path.get_basename() + "-small.png")
		var line := board._timeline
		var down := InputEventMouseButton.new()
		down.button_index = MOUSE_BUTTON_LEFT
		down.pressed = true
		down.position = Vector2(35, line.HEADER + line.row_height * 2.5)
		line._gui_input(down)
		var motion := InputEventMouseMotion.new()
		motion.button_mask = MOUSE_BUTTON_MASK_LEFT
		motion.position = Vector2(35, line.HEADER + line.row_height * 1.5)
		line._gui_input(motion)
		_check(line._layer_label(2) == "立ち絵" and line._layer_label(3) == "Layer3", "ドラッグ中の名前と番号")
		down.position = motion.position
		down.pressed = false
		line._gui_input(down)
		_check(line._get_tooltip(motion.position).contains("立ち絵"), "空き段のツールチップ")
		_check(Board.Layers.title(board.shot, 2) == "立ち絵" and Board.Layers.title(board.shot, 3) == "Layer3", "空段同士の移動")
		board._move_layer(1, 3)
		_check(board.shot.tracks[1].layer == 3 and board.shot.layer_names == {"1":"立ち絵", "3":"台詞"}, "並べ替えで名前が追従")
		board._layer_menu_action(4, 1)
		_check(board.shot.layer_names == {"2":"立ち絵", "4":"台詞"}, "挿入")
		board._layer_menu_action(5, 2)
		_check(board.shot.layer_names == {"3":"台詞"}, "削除")
		_check(board.undo_edit() and board.shot.layer_names == {"2":"立ち絵", "4":"台詞"}, "取り消し")
		_check(board.redo_edit() and board.shot.layer_names == {"3":"台詞"}, "やり直し")
		board.select_track(0)
		board._move_selected_track(1)
		_check(board.shot.tracks[1].layer == 4 and Board.Layers.title(board.shot, 3) == "台詞" and Board.Layers.title(board.shot, 4) == "Layer4", "帯だけの移動")
		await _rename_empty(board, 57, "遠景")
		_check(board._timeline.rows.size() >= 60, "離れた空き段を維持")
		await _rename_empty(board, 57, "")
		_check(board._timeline.rows.size() < 60 and Board.Layers.title(board.shot, 57) == "Layer57", "段名を消すと通常の表示範囲")
		_check(not Board.Layers.problem({"tracks": [], "layer_names": {"1": 42}}).is_empty(), "段名の型を確認")
		_check(not Board.Layers.problem({"tracks": [], "layer_names": {str(Board.Layers.LAYER_HARD_MAX + 1): "上限外"}}).is_empty(), "段番号の範囲を確認")
		board.free()
	print("段名 成功 %d 失敗 %d" % [passed, failed])
	quit(int(failed > 0))
