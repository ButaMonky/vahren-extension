# Ctrl右クリックで開いたメニューをEscで閉じ、次の複製の対象を確認する。
extends "res://tests/editor_issue_1645_band_ctrl.gd"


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
	for index in [0, 2]:
		for keep in [false, true]:
			await _cancel_case(board, index, keep, false)
	await _cancel_case(board, 0, false, true)
	board.free()
	print("帯のEsc取消 成功 ", passed, " 失敗 ", failed)
	quit(int(failed > 0))


func _send_menu_key(code: Key, ctrl := false) -> void:
	for down in [true, false]:
		var key := InputEventKey.new()
		key.keycode = code
		key.ctrl_pressed = ctrl
		key.pressed = down
		root.push_input(key, true)
		await process_frame
	await _settle()


func _cancel_case(board: Board, index: int, keep: bool, nested: bool) -> void:
	await _prepare(board)
	var before := board.shot.duplicate(true)
	var history: int = board.get_edit_history().position
	var context := "帯%d Ctrl保持%s 子%s " % [index, keep, nested]
	var menu := await _right(board, index, true, true)
	if not is_instance_valid(menu):
		_check(false, context + "帯メニューが開かない")
		return
	menu.position = Vector2i(680, 54)
	await _settle()
	if nested:
		var child := _sub(menu, "整列")
		menu.set_focused_item(_index(menu, "整列"))
		await _send_menu_key(KEY_RIGHT)
		await create_timer(0.35).timeout
		_check(child.visible, "整列の子を開く")
		await _send_menu_key(KEY_ESCAPE)
		_check(is_instance_valid(menu) and menu.visible and not child.visible, "最初のEscは子だけ閉じる")
		_check(board._command_band_ids() == {"a":true, "b":true}, "親に戻っても明示選択を維持")
	await _send_menu_key(KEY_ESCAPE, keep)
	var closed := not is_instance_valid(menu) or not menu.visible
	_check(closed, context + "親が閉じる")
	if not closed:
		menu.hide()
		await _settle()
	var expected := {"a":true, "b":true} if keep else {"b":true}
	_check(board._command_band_ids() == expected and board._ctrl_bands == keep, context + "次の編集対象")
	_check(board.selected == 1 and board.time == 2.0 and board.shot == before and board.get_edit_history().position == history, context + "主対象と時刻・作品・履歴を維持")
	board._duplicate_bands()
	await _settle()
	var starts := []
	for track: Dictionary in board.shot.tracks:
		starts.append(track.start)
	starts.sort()
	_check(starts == ([0.0, 0.0, 1.0, 1.0, 6.0] if keep else [0.0, 1.0, 1.0, 6.0]), context + "複製結果 " + str(starts))
	var path := OS.get_environment("BAND_ESC_PNG")
	if nested and not path.is_empty():
		_check(root.get_texture().get_image().save_png(path) == OK, "複製後の画面を記録")
	_check(board.undo_edit() and board.shot == before, context + "複製を一度で戻す")
