extends "res://tests/editor_issue_1645_band_points.gd"


func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	root.gui_embed_subwindows = true
	var fit := root.get_node("ScreenFit")
	if root.size_changed.is_connected(fit.fit):
		root.size_changed.disconnect(fit.fit)
	var board := Board.new()
	root.add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var path := OS.get_environment("VAHREN_BAND_CAPTURE")
	var line := board._timeline
	for extent in [Vector2i(1920, 1080), Vector2i(1366, 768)]:
		root.size = extent
		root.content_scale_size = extent
		await _settle()
		for playhead in [false, true]:
			board.edit_shot({"duration":10.0,"layer_order":"free","tracks":[
				{"id":"a","kind":"text","layer":1,"start":0.0,"end":4.0,"properties":{"text":"渡し場"}},
				{"id":"b","kind":"text","layer":2,"start":1.0,"end":8.0,"properties":{"text":"船頭"}},
				{"id":"c","kind":"text","layer":3,"start":1.0,"end":8.0,"properties":{"text":"岸辺"}}]})
			board.seek(6.0)
			board._select_preview_objects(PackedStringArray(["a", "b"]), "b")
			line.point_at_playhead = playhead
			await _settle()
			line.fit_view()
			await _settle()
			var before := board.shot.duplicate(true)
			var history: int = board.get_edit_history().position
			var menu := await _band(board, 2.0)
			_check(menu != null and board.selected == 1 and board.shot == before, "開いただけでは焦点を変えない")
			await _press_point(menu, "分割")
			var pieces: Array = board.shot.tracks
			var at := 6.0 if playhead else 2.0
			_check(pieces.size() == (4 if playhead else 5), "指定位置をまたぐ帯の本数")
			_check(board._current().get("split_group") == "b" and is_equal_approx(board._current().start, at), "焦点は元の右片")
			_check(pieces.back() == before.tracks.back() and board.time == 6.0, "未選択と再生位置の保持")
			_check(pieces[0].end == (4.0 if playhead else 2.0), "右クリックした帯の境界")
			_check(board.get_edit_history().position == history + 1, "一括履歴")
			if path and not playhead:
				root.get_texture().get_image().save_png(path if extent.x == 1920 else path.get_basename() + "-small.png")
			_check(board.undo_edit() and board.shot == before and board.selected == 1 and board._band_selection.size() == 2, "取消で選択を戻す")
		board.seek(8.0)
		board._select_preview_objects(PackedStringArray(["a", "b"]), "")
		var edge := await _band(board, 2.0)
		_check(_disabled(edge, "分割"), "全ての帯の終了以降では無効")
		edge.hide()
		await _settle()
		board.seek(2.0)
		board._select_preview_objects(PackedStringArray(["a", "b"]), "")
		await _right(line, Vector2(line.pixel(2.0), line.HEADER + line.row_height * 2.5))
		var outside := board.find_child("StoryBandMenu", true, false) as PopupMenu
		await _press_point(outside, "分割")
		_check(board.shot.tracks.size() == 4 and board._current().get("split_group") == "c", "選択外への右クリックで既存選択を巻き込まない")
		_check(board.undo_edit() and not board._ctrl_bands and board._command_band_ids() == {"c":true}, "分割の取消で直前の対象cだけに戻る")
		await _settle()
		board._select_preview_objects(PackedStringArray(["a", "b"]), "")
		for down in [true, false]:
			var event := InputEventMouseButton.new()
			event.position = Vector2(line.pixel(2.0), line.HEADER + 15)
			event.button_index = MOUSE_BUTTON_RIGHT
			event.ctrl_pressed = true
			event.pressed = down
			line._gui_input(event)
		await _settle()
		await _press_point(board.find_child("StoryBandMenu", true, false) as PopupMenu, "分割")
		_check(board.selected == -1 and board.shot.tracks.size() == 5, "Ctrl選択だけなら焦点を作らない")
		for locked in [false, true]:
			board.edit_shot({"duration": 8.0, "layer_order": "free", "tracks": [
				{"id":"front","kind":"text","layer":1,"start":0.0,"end":4.0,"band_group":"g","properties":{"text":"灯"}},
				{"id":"back","kind":"text","layer":2,"start":0.0,"end":4.0,"band_group":"g","locked":locked,"properties":{"text":"川"}}]})
			board._select_band(0, false)
			board.seek(2.0)
			await _settle()
			var group_menu := await _band(board, 2.0)
			_check(_disabled(group_menu, "分割") == locked, "組の施錠に追従")
			if locked:
				group_menu.hide()
				await _settle()
				continue
			await _press_point(group_menu, "分割")
			var parts: Array = board.shot.tracks
			_check(parts.size() == 4 and parts[0].band_group == parts[2].band_group and parts[1].band_group == parts[3].band_group
				and parts[0].band_group != parts[1].band_group, "右クリックから左右を別の組に分割")
	board.free()
	print("右クリック複数分割 成功 %d 失敗 %d" % [passed, failed])
	quit(int(failed > 0))
