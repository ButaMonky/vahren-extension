extends "res://tests/editor_issue_1645_scene_heading.gd"


func _row(line: Control, layer: int, at: float) -> Vector2:
	return Vector2(line.pixel(at) if at >= 0.0 else 24.0, line.HEADER + (layer - 0.5) * line.row_height)


func _close_popup(board: Control, popup_name: String) -> void:
	var popup := board.find_child(popup_name, true, false) as PopupMenu
	_check(popup != null and popup.visible, popup_name)
	if popup:
		popup.hide()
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
			{"id":"a","kind":"text","layer":1,"start":0.0,"end":3.0,"properties":{"text":"霧の渡し場"}},
			{"id":"b","kind":"text","layer":3,"start":3.0,"end":6.0,"properties":{"text":"夜明け"}},
			{"id":"c","kind":"text","layer":4,"start":4.0,"end":7.0,"locked":true,"midpoints":[1.0],"properties":{"text":"出発"}}]})
		board._select_band(0, false)
		board.seek(1.0)
		board._panel_layout._set_open("layer", true)
		await _settle()
		var line: Control = board._timeline
		var bar := board.find_child("StoryMainMenu", true, false)
		var edit := (bar.get_child(1) as MenuButton).get_popup()
		var layers := _sub(edit, "レイヤー操作")
		var before := board.shot.duplicate(true)
		await _right(line, _row(line, 2, 4.0), Vector2(14, 0))
		_check(bar._current_layer() == 1 and board.find_child("StoryAddObjectMenu", true, false) == null, "右ドラッグで段を変えない")
		await _right(line, _row(line, 2, 4.0))
		_check(bar._current_layer() == 2 and board._layer_panel.target == 1, "空き段・パネル固定")
		await _close_popup(board, "StoryAddObjectMenu")
		board._layer_panel._toggle_follow(0)
		await _right(line, _row(line, 3, 4.0))
		_check(bar._current_layer() == 2, "帯の上は対象を維持")
		await _close_popup(board, "StoryBandMenu")
		await _right(line, _row(line, 1, -1.0))
		_check(bar._current_layer() == 2, "段名で移さない")
		await _close_popup(board, "StoryLayerMenu")
		await _right(line, _row(line, 4, 5.0))
		_check(bar._current_layer() == 2, "鍵付きの帯の上")
		var locked := board.find_child("StoryBandMenu", true, false) as PopupMenu
		for label in ["長さを変更", "オブジェクト名を変更", "削除", "分割"]:
			_check(_disabled(locked, label), "ロックを維持 "+label)
		await _close_popup(board, "StoryBandMenu")
		await _right(line, Vector2(line.pixel(5.0), line.HEADER + 3 * line.row_height + 2))
		_check(bar._current_layer() == 2, "鍵付きの中間点でも段を変えない")
		await _close_popup(board, "StoryBandMenu")
		await _right(line, _row(line, 4, 2.0))
		_check(bar._current_layer() == 4 and board._layer_panel.target == 4, "鍵付きの帯の前は追従")
		await _close_popup(board, "StoryAddObjectMenu")
		await _right(line, _row(line, 3, 7.0))
		_check(bar._current_layer() == 3 and board._layer_panel.target == 3, "帯の後ろは追従")
		await _close_popup(board, "StoryAddObjectMenu")
		_check(board.time == 1.0 and board.selected == 0 and board._band_selection == {"a":true}, "時刻と選択を維持")
		_check(board.shot == before and not board.can_undo_edit(), "メニューを閉じても履歴を増やさない")
		if path:
			root.get_texture().get_image().save_png(path if extent.x == 1920 else path.get_basename()+"-small.png")
		_choose(layers, "現在のレイヤーを複製")
		_check(board.shot.tracks.size() == 4 and board.shot.tracks[2].properties.text == "夜明け" and board.selected == 0, "編集メニューは右クリックした段を複製")
		board.free()
	print("右段カーソル 成功 %d 失敗 %d" % [passed, failed])
	quit(int(failed > 0))
