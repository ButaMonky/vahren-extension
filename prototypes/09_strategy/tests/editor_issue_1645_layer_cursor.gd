extends "res://tests/editor_issue_1645_layer_view_menu.gd"


func _click_row(line: Control, layer: int, at: float) -> void:
	var point := line.get_global_transform_with_canvas() * Vector2(line.pixel(at), line.HEADER + (layer - 0.5) * line.row_height)
	for down in [true, false]:
		var mouse := InputEventMouseButton.new()
		mouse.button_index = MOUSE_BUTTON_LEFT
		mouse.position = point
		mouse.global_position = point
		mouse.pressed = down
		root.push_input(mouse, true)
	await _settle()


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
		board.edit_shot({"duration":8.0,"layer_order":"free","tracks":[
			{"id":"a","kind":"text","layer":1,"start":0.0,"end":3.0,"midpoints":[2.0],"keys":{"x":[[1.0,300.0]]},"properties":{"text":"霧の渡し場"}},
			{"id":"b","kind":"text","layer":3,"start":3.0,"end":6.0,"properties":{"text":"船頭"}},
			{"id":"c","kind":"text","layer":5,"start":6.0,"end":8.0,"properties":{"text":"舟を出そう"}}]})
		board.select_track(0)
		await _settle()
		var line: Control = board._timeline
		var bar := board.find_child("StoryMainMenu", true, false)
		var edit := (bar.get_child(1) as MenuButton).get_popup()
		var layers := _sub(edit, "レイヤー操作")
		var duplicate := "現在のレイヤーを複製"
		var before := board.shot.duplicate(true)
		await _click_row(line, 2, 1.0)
		var at := board.time
		_check(board._layer_cursor == 2 and board.selected == 0 and at > 0.0 and not board.can_undo_edit(), "空き段と選択を分離")
		_check(not _disabled(layers, duplicate) and not _disabled(layers, "現在のレイヤーをロック"), "空き段の複製と鍵が有効")
		_choose(layers, duplicate)
		await _settle()
		_check(board.Layers.layers_in_track_order(board.shot) == [1,4,6], "空の2段目を複製")
		_check(board.time == at and board.selected == 0 and board._layer_cursor == 2, "選択と時刻を維持")
		if path:
			root.get_texture().get_image().save_png(path if extent.x == 1920 else path.get_basename()+"-small.png")
		_check(board.undo_edit() and board.shot == before and board._layer_cursor == 2, "空き段の複製を取り消す")
		_check(board.redo_edit() and board._layer_cursor == 2, "やり直し")
		_choose(layers, "現在のレイヤーを削除")
		_check(board.shot == before and board.selected == 0, "空き段を詰めて元の帯を残す")
		await _settle()
		await _click_row(line, 3, 1.0)
		_choose(layers, duplicate)
		_check(board.Layers.layers_in_track_order(board.shot) == [1,3,4,6] and board.shot.tracks[2].start == 3.0, "別段の帯の前を押して段全体を複製")
		board.undo_edit()
		await _settle()
		await _click_row(line, 1, 1.0)
		_check(board.selected == 0 and board._layer_cursor == -1, "同じ帯を押し直して対象を戻す")
		await _click_row(line, 2, 1.0)
		await _click_row(line, 1, 2.0)
		_check(board._layer_cursor == -1 and bar._current_layer() == 1, "同じ帯の中間点を押し直す")
		await _click_row(line, 2, 1.0)
		board._select_display(1)
		await _settle()
		var key_row: int = board._current_channels().find("x") + 1
		if key_row > 0:
			await _click_row(line, key_row, 1.0)
		_check(key_row > 0 and board.selected_key == 0 and board._layer_cursor == -1 and bar._current_layer() == 1, "項目表示でキーを押して対象を戻す")
		board._select_display(0)
		await _settle()
		_check(line.layer_slot(2) == 1 and line.rows.at(1).members.is_empty(), "帯表示に戻っても空き段がずれない")
		board.select_track(-1)
		await _settle()
		await _click_row(line, 2, 1.0)
		_choose(layers, duplicate)
		_check(board.selected == -1 and board.Layers.layers_in_track_order(board.shot) == [1,4,6], "帯の選択なしで空き段を複製")
		board.edit_shot(before)
		_check(board._layer_cursor == -1, "場面切替で解除")
		board.free()
	print("段カーソル 成功 %d 失敗 %d" % [passed, failed])
	quit(int(failed > 0))
