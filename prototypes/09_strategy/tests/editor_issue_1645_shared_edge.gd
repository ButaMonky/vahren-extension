extends "res://tests/editor_issue_1645_ruler_menu.gd"

const OPTION := "開始終了点移動時に隣接オブジェクトを移動"


func _button(line: Control, point: Vector2, pressed: bool) -> void:
	var e := InputEventMouseButton.new()
	e.position = line.get_global_transform_with_canvas() * point
	e.global_position = e.position
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = pressed
	root.push_input(e, true)


func _move(line: Control, point: Vector2) -> void:
	var e := InputEventMouseMotion.new()
	e.position = line.get_global_transform_with_canvas() * point
	e.global_position = e.position
	e.button_mask = MOUSE_BUTTON_MASK_LEFT
	root.push_input(e, true)


func _toggle(board: Control, enabled: bool) -> void:
	var menu := await _ruler(board)
	var options := _sub(menu, "オプション")
	_check(options.is_item_checked(_index(options, OPTION)) == enabled, "連動のチェック")
	var time_label := "オブジェクトの区間変更時に時間を表示"
	_check(options.is_item_checked(_index(options, time_label)) == enabled, "時刻のチェック")
	_choose(options, time_label)
	_check(board._timeline.show_edge_time != enabled and board._timeline.move_adjacent == enabled, "時間表示は連動と独立")
	_choose(options, OPTION)
	menu.hide()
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
		board.edit_shot({"duration":10.0,"layer_order":"free","tracks":[
			{"id":"a","kind":"text","name":"到着","layer":1,"start":0.0,"end":4.0,"properties":{"text":"霧の渡し場"}},
			{"id":"b","kind":"text","name":"出発","layer":1,"start":4.0,"end":8.0,"properties":{"text":"舟を出そう"}},
			{"id":"c","kind":"text","name":"対岸","layer":2,"start":4.0,"end":9.0,"properties":{"text":"対岸"}}]})
		board.select_track(0)
		board.seek(1.0)
		await _settle()
		var line := board._timeline
		var original := board.shot.duplicate(true)
		var seam := Vector2(line.pixel(4.0), line.HEADER + line.row_height * 0.5)
		var start := seam - Vector2(2, 0)
		var to := Vector2(line.pixel(2.5) - 2, seam.y)
		_button(line, start, true)
		_move(line, to)
		await _settle()
		_check(line._band_id == "a" and line._edge_guides.size() == 2, "左の帯から両側を予告")
		_check(board.shot == original and not board.can_undo_edit(), "ドラッグ中は作品を維持")
		if path:
			root.get_texture().get_image().save_png(path if extent.x == 1920 else path.get_basename() + "-small.png")
		_button(line, to, false)
		var tracks: Array = board.shot.tracks
		_check(is_equal_approx(tracks[0].end, 2.5) and tracks[0].end == tracks[1].start, "隣の開始も移動")
		_check(tracks[0].start == 0.0 and tracks[1].end == 8.0 and tracks[2].start == 4.0, "外側と他段は固定")
		_check(board.undo_edit() and board.shot == original, "一度で復元")
		await _toggle(board, true)
		_button(line, start, true)
		_move(line, to)
		await _settle()
		_check(line._edge_preview.size() == 1 and is_equal_approx(line._edge_preview[0].end, 2.5), "オフ時も左側の予告を描く")
		_button(line, to, false)
		await _settle()
		_check(is_equal_approx(board.shot.tracks[0].end, 2.5) and board.shot.tracks[1].start == 4.0, "オフは左だけ短縮")
		if path and extent.x == 1920:
			root.get_texture().get_image().save_png(path.get_basename() + "-off.png")
		_check(board.undo_edit(), "短縮を復元")
		await _toggle(board, false)
		start = seam + Vector2(2, 0)
		to = Vector2(line.pixel(5.5) + 2, seam.y)
		_button(line, start, true)
		_move(line, to)
		_check(line._band_id == "b", "右側をつかむ")
		_button(line, to, false)
		_check(is_equal_approx(board.shot.tracks[1].start, 5.5) and board.shot.tracks[0].end == board.shot.tracks[1].start, "右側から境界変更")
		_check(board.undo_edit(), "右側の操作を復元")
		var keyed := original.duplicate(true)
		keyed.tracks[1].key_start = 3.0
		keyed.tracks[1].key_duration = 5.0
		keyed.tracks[1].keys = {"x":[[1.5, 20.0]]}
		keyed.tracks[2].start = 5.0
		board.edit_shot(keyed)
		await _settle()
		_button(line, start, true)
		_move(line, start + Vector2(4, 0))
		_check(line._band_snap.is_empty(), "共有境界は元の位置に吸着しない")
		var near := Vector2(line.pixel(5.0) + 5, seam.y)
		_move(line, near)
		_check(line._band_snap.get("time") == 5.0 and line._edge_preview.get(1, {}).get("key_start") == 4.0, "他段への吸着とキーの予告")
		_button(line, near, false)
		_check(board.shot.tracks[0].end == 5.0 and board.shot.tracks[1].key_start == 4.0, "予告と確定が一致")
		var grouped := original.duplicate(true)
		grouped.tracks[1].band_group = "g"
		grouped.tracks[2].band_group = "g"
		grouped.tracks[2].keys = {"x":[[3.0, 80.0]]}
		board.edit_shot(grouped)
		await _settle()
		var left := seam - Vector2(2, 0)
		var far := Vector2(line.pixel(7.0), seam.y)
		_button(line, left, true)
		_move(line, far)
		_button(line, far, false)
		tracks = board.shot.tracks
		_check(tracks[0].end == 6.0 and tracks[1].start == 6.0 and tracks[2].start == 6.0, "隣の組のキーで止める")
		_check(board.undo_edit(), "連動を復元")
		board._layer_action(2, 3, 2)
		var locked := board.shot.duplicate(true)
		_button(line, left, true)
		_move(line, far)
		_button(line, far, false)
		_check(board.shot == locked, "隣の組の鍵を尊重")
		board.free()
	print("共有境界 成功 %d 失敗 %d" % [passed, failed])
	quit(int(failed > 0))
