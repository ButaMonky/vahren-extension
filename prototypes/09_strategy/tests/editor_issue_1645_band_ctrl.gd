# 実機の重なった別段の図形2本と、時間の離れた選択外の図形。
extends "res://tests/editor_issue_1645_band_menu.gd"


func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	root.gui_embed_subwindows = true
	var fit := root.get_node("ScreenFit")
	if root.size_changed.is_connected(fit.fit):
		root.size_changed.disconnect(fit.fit)
	root.size = Vector2i(1920, 1080)
	root.content_scale_size = root.size
	var board := Board.new()
	root.add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for ctrl in [false, true]:
		await _exercise(board, 0, ctrl, ctrl, ctrl, "複製")
		await _exercise(board, 0, ctrl, ctrl, ctrl, "削除")
		await _exercise(board, 2, ctrl, ctrl, ctrl, "複製")
		await _exercise(board, 0, ctrl, ctrl, ctrl, "")
		await _exercise(board, 2, ctrl, ctrl, ctrl, "")
	await _exercise(board, 0, true, false, false, "複製")
	await _prepare(board)
	var band := await _right(board, 0, false, true)
	var add := board.find_child("StoryAddObjectMenu", true, false) as PopupMenu
	_check(band == null and add != null and not board._ctrl_bands, "右ボタンを押してからCtrlを加えると追加メニュー")
	if add != null:
		add.hide()
	await _settle()
	await _prepare(board)
	var blank := await _right(board, 3, true, true)
	_check(blank != null and blank.size.y == 772 and not _disabled(blank, "整列"), "余白も明示選択のメニュー")
	var names := []
	for i in blank.item_count:
		names.append(blank.get_item_text(i))
	_check(not names.has("カメラ制御の対象") and not names.has("上のオブジェクトでクリッピング") and not names.has("クリッピングオブジェクト"), "余白では帯固有のチェックなし")
	blank.hide()
	await _settle()
	await _press(await _right(board, 0, true, true), "コピー")
	_check(board._band_clipboard.size() == 2 and board._ctrl_bands and board.selected == 1, "Ctrlコピーは明示選択と主対象を維持")
	var next := await _right(board, 0, false, false)
	_check(_disabled(next, "整列") and not board._ctrl_bands, "コピー後の通常右クリックでは選択解除")
	next.hide()
	await _settle()
	for index in [0, 2]:
		for label in ["カメラ制御の対象", "上のオブジェクトでクリッピング", "クリッピングオブジェクト"]:
			await _prepare(board)
			var before := board.shot.duplicate(true)
			var menu := await _right(board, index, true, true)
			var key := String(preload("res://scripts/strategy/cutscene_band_menu.gd").SWITCHES[label])
			var checked: bool = board._inspector.heading_active(key, board.shot.tracks[index])
			_check(menu.is_item_checked(_index(menu, label)) == checked, "押した帯のチェックを表示 " + label)
			await _press(menu, label)
			for j in 3:
				if j == index:
					_check(board._inspector.heading_active(key, board.shot.tracks[j]) != checked, "押した帯だけ変更 " + label)
				else:
					_check(board.shot.tracks[j] == before.tracks[j], "他の帯を保護 " + label)
			_check(board.undo_edit() and board.shot == before, "切替の取消 " + label)
	board.free()
	print("帯のCtrl右クリック 成功 ", passed, " 失敗 ", failed)
	quit(int(failed > 0))


func _prepare(board: Board) -> void:
	var tracks := []
	for i in 3:
		tracks.append({"id":["a","b","c"][i], "kind":Board.Cuts.FRAME_CLIP, "layer":i + 1,
			"start":[0.0,1.0,6.0][i], "end":[4.0,5.0,9.0][i], "figure":{"type":"円","rounded":false},
			"properties":{"x":720.0 + 240.0*i,"y":540.0,"scale":1.0,"figure_size":150.0}})
	board.edit_shot({"duration":10.0, "layer_order":"free", "tracks":tracks})
	board.select_track(1)
	board.seek(2.0)
	await _settle()
	board._timeline.fit_view()
	board._timeline.point_at_playhead = false
	board._timeline._set_box_selection({"a":true, "b":true})
	await _settle()
	_check(board.selected == 1 and board._ctrl_bands and board._command_band_ids() == {"a":true,"b":true}, "主選択bと明示選択a,b")


func _right(board: Board, index: int, down_ctrl: bool, up_ctrl: bool) -> PopupMenu:
	var line := board._timeline
	var point := Vector2(line.pixel(7.0 if index == 2 else 2.0), line.HEADER + (line.layer_slot(index + 1) + 0.5) * line.row_height)
	for down in [true, false]:
		var event := InputEventMouseButton.new()
		event.position = point
		event.button_index = MOUSE_BUTTON_RIGHT
		event.pressed = down
		event.ctrl_pressed = down_ctrl if down else up_ctrl
		line._gui_input(event)
	await _settle()
	return board.find_child("StoryBandMenu", true, false) as PopupMenu


func _exercise(board: Board, index: int, down_ctrl: bool, up_ctrl: bool, multi: bool, action: String) -> void:
	await _prepare(board)
	var before := board.shot.duplicate(true)
	var history: int = board.get_edit_history().position
	var context := "%s 押下Ctrl=%s 解放Ctrl=%s %s" % [before.tracks[index].id, down_ctrl, up_ctrl, action]
	var menu := await _right(board, index, down_ctrl, up_ctrl)
	_check(menu != null and menu.visible, context + " 帯のメニューを開く")
	if menu == null:
		return
	_check(_disabled(menu, "整列") == (not multi), context + " 整列")
	_check(_disabled(menu, "オブジェクト名を変更") == multi, context + " 名前")
	if multi:
		_check(_disabled(menu, "中間点を追加") and _disabled(menu, "中間点を削除"), context + " 中間点")
	var path := OS.get_environment("BAND_CTRL_PNG")
	if down_ctrl and up_ctrl and index == 0 and action == "複製" and not path.is_empty():
		menu.position = Vector2i(680, 54)
		menu.set_focused_item(_index(menu, "複製"))
		await _settle()
		_check(root.get_texture().get_image().save_png(path) == OK, "Ctrl選択内の右クリックを記録")
	if action.is_empty():
		menu.hide()
		await _settle()
		var ids := {"a":true,"b":true} if multi else {"b":true}
		_check(board.selected == 1 and board._ctrl_bands == multi and board._command_band_ids() == ids, context + " 閉じた後の主選択とコマンド対象")
		_check(board.shot == before and board.get_edit_history().position == history, context + " 閉じても作品と履歴は不変")
		return
	await _press(menu, action)
	# 複製で段とIDが変わっても、元の開始時刻ごとに本数を区別できる。
	var starts := []
	for track: Dictionary in board.shot.tracks:
		starts.append(track.start)
	starts.sort()
	var expected := [0.0, 1.0, 6.0]
	for at in ([0.0, 1.0] if multi else [before.tracks[index].start]):
		if action == "削除":
			expected.erase(at)
		else:
			expected.append(at)
	expected.sort()
	_check(starts == expected, context + " 開始時刻 " + str(starts))
	_check(board.get_edit_history().position == history + 1, context + " 履歴1回")
	_check(board.undo_edit() and board.shot == before, context + " 取消で全帯を復元")
	await _settle()
