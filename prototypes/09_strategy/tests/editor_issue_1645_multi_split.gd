extends "res://tests/editor_issue_1645_layer_view_menu.gd"


func _scene(grouped: bool) -> Dictionary:
	var tracks := []
	for spec in [["a", 1, 0, 29], ["split_1", 1, 35, 49], ["b", 2, 10, 69], ["c", 4, 20, 34]]:
		var item := {"id": spec[0], "layer": spec[1], "kind": "text",
			"start": spec[2] / 60.0, "end": (spec[3] + 1) / 60.0, "properties": {"text": "霧の渡し場"}}
		if grouped:
			item.band_group = "group_1"
		tracks.append(item)
	return {"duration": 3.0, "layer_order": "free", "tracks": tracks}


func _frames(board: Control) -> Array:
	var frames := []
	for t: Dictionary in board.shot.tracks:
		frames.append([t.layer, roundi(t.start * 60), roundi(t.end * 60) - 1])
	return frames


func _ctrl_click(line: Control, layer: int, frame: int) -> void:
	var point := Vector2(line.pixel(frame / 60.0), line.HEADER + (layer - 0.5) * line.row_height)
	for down in [true, false]:
		var mouse := InputEventMouseButton.new()
		mouse.button_index = MOUSE_BUTTON_LEFT
		mouse.ctrl_pressed = true
		mouse.pressed = down
		mouse.position = line.get_global_transform_with_canvas() * point
		mouse.global_position = mouse.position
		root.push_input(mouse, true)


func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	root.gui_embed_subwindows = true
	root.size = Vector2i(1920, 1080)
	await _settle()
	var board := Board.new()
	root.add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	await _settle()
	var bar := board.find_child("StoryMainMenu", true, false)
	var edit := (bar.get_child(1) as MenuButton).get_popup()
	var all := _sub(edit, "オブジェクト複数選択")
	var path := OS.get_environment("VAHREN_BAND_CAPTURE")
	for focus: int in [0, 1, -1, 2]:
		board.edit_shot(_scene(focus == 2))
		board.seek(22.0 / 60.0)
		board.select_track(focus)
		if focus == -1:
			await _settle()
			_check(_disabled(edit, "オブジェクトを分割"), "焦点なし")
			_ctrl_click(board._timeline, 1, 12)
			_check(not _disabled(edit, "オブジェクトを分割"), "Ctrl選択だけで有効")
			_ctrl_click(board._timeline, 1, 12)
			_check(_disabled(edit, "オブジェクトを分割"), "選択解除に追従")
			_ctrl_click(board._timeline, 1, 12)
			_ctrl_click(board._timeline, 2, 15)
			_ctrl_click(board._timeline, 4, 27)
		else:
			_choose(all, "全てのオブジェクトを選択")
		await _settle()
		var before := board.shot.duplicate(true)
		var history: int = board.get_edit_history().position
		_check(not _disabled(edit, "オブジェクトを分割"), "複数選択時の分割")
		if focus == 1:
			board._timeline.grab_focus()
			var key := InputEventKey.new()
			key.keycode = KEY_S
			key.pressed = true
			root.push_input(key, true)
			key = key.duplicate()
			key.pressed = false
			root.push_input(key, true)
		else:
			_choose(edit, "オブジェクトを分割")
		await _settle()
		var t: Array = board.shot.tracks
		print("焦点 ", focus, " → ", board.selected, " ", _frames(board))
		_check(_frames(board) == [[1,0,21],[1,22,29],[1,35,49],[2,10,21],[2,22,69],[4,20,21],[4,22,34]], "実機と同じ区間")
		_check(board.selected == {0:1, 1:2, -1:-1, 2:4}[focus], "焦点を引き継ぐ")
		_check(board._band_selection.size() <= 1 and not board._ctrl_bands, "複数選択を解除")
		_check(board.get_edit_history().position == history + 1, "履歴は1回")
		if t.size() != 7:
			continue
		_check(t[2] == before.tracks[1] and t[1].id != t[2].id, "対象外の保持とID衝突回避")
		if focus == 2:
			_check(t[0].band_group == t[3].band_group and t[0].band_group == t[5].band_group, "左側の組")
			_check(t[1].band_group == t[4].band_group and t[1].band_group == t[6].band_group, "右側の組")
			_check(t[0].band_group != t[1].band_group and t[2].band_group not in [t[0].band_group, t[1].band_group], "未分割と左右は別の組")
		if path and focus == 0:
			root.get_texture().get_image().save_png(path)
		var after := board.shot.duplicate(true)
		if focus != -1:
			var removed: String = board._current().id
			board._remove_bands(false)
			_check(board.shot.tracks.size() == 6 and not board.shot.tracks.any(func(item): return item.id == removed), "直後の削除は焦点の1本だけ")
			_check(board.undo_edit() and board.shot == after, "削除のみ取消")
		_check(board.undo_edit() and board.shot == before, "一括取消")
		_check(board.redo_edit() and board.shot == after, "一括やり直し")
	board.edit_shot(_scene(false))
	board.select_track(1)
	board.seek(20.0 / 60)
	await _settle()
	_ctrl_click(board._timeline, 1, 12)
	_ctrl_click(board._timeline, 4, 27)
	_choose(edit, "オブジェクトを分割")
	await _settle()
	_check(_frames(board) == [[1,0,19],[1,20,29],[1,35,49],[2,10,69],[4,20,34]], "未選択の帯と開始位置の帯を維持")
	_check(_disabled(edit, "オブジェクトを分割"), "分割位置で再度分割しない")
	board.free()
	print("複数分割 成功 %d 失敗 %d" % [passed, failed])
	quit(int(failed > 0))
