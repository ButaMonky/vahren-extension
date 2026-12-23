extends "res://tests/editor_issue_1635_object_frame.gd"


# 右保持中のホイールは右押下を取り消す（中央・上端・下端、ドラッグ後）。
func _run() -> void:
	root.gui_embed_subwindows = true
	root.size = Vector2i(1920, 1080)
	var board := Board.new()
	root.add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var tracks := []
	for i in 80:
		tracks.append(_item(i, 0, 4))
	board.edit_shot({"duration": 4.0, "layer_order": "free", "tracks": tracks})
	board._panel_layout._set_open("objects", true)
	await _settle()
	var panel: Control = board._objects
	var bar: VScrollBar = panel._scroll
	var bottom := bar.max_value - bar.page
	_check(bottom > 20, "一覧を送れる")
	board._select_band(1, false)
	await _settle()
	var saved: Dictionary = board.shot.duplicate(true)
	var history: Dictionary = board.get_edit_history().duplicate(true)
	for item: Array in [[10.0, MOUSE_BUTTON_WHEEL_DOWN, 13.0, "中央"],
			[0.0, MOUSE_BUTTON_WHEEL_UP, 0.0, "上端"], [bottom, MOUSE_BUTTON_WHEEL_DOWN, bottom, "下端"]]:
		bar.value = item[0]
		await _settle()
		_send(panel, 64, 0)
		_send(panel, 64, MOUSE_BUTTON_RIGHT, true)
		_send(panel, 64, item[1], true)
		_send(panel, 65, 0, true)
		await _settle()
		_check(is_equal_approx(bar.value, item[2]), "%s 送りが戻らない %s" % [item[3], bar.value])
		_send(panel, 65, MOUSE_BUTTON_RIGHT)
		await _settle()
		_check(root.find_child("StoryListMenu", true, false) == null and board.selected == 1,
			"%s 解放でメニューも選択変更もなし" % item[3])
		var stale := root.find_child("StoryListMenu", true, false) as PopupMenu
		if stale:
			stale.free()
		board._select_band(1, false)
		await _settle()
	# 右ドラッグの後にホイール。
	bar.value = 10
	await _settle()
	_send(panel, 93, 0)
	_send(panel, 93, MOUSE_BUTTON_RIGHT, true)
	_send(panel, 37, 0, true)
	_check(is_equal_approx(bar.value, 12.0), "右ドラッグ2行")
	_send(panel, 37, MOUSE_BUTTON_WHEEL_DOWN, true)
	_send(panel, 36, 0, true)
	_check(is_equal_approx(bar.value, 15.0), "ドラッグ後の送りが戻らない %s" % bar.value)
	_send(panel, 36, MOUSE_BUTTON_RIGHT)
	await _settle()
	_check(board.shot == saved and board.get_edit_history() == history, "作品と履歴は不変")
	# 押し直せば通常どおり。
	_send(panel, 64, 0)
	_send(panel, 64, MOUSE_BUTTON_RIGHT, true)
	_send(panel, 64, MOUSE_BUTTON_RIGHT)
	await _settle()
	var popup := root.find_child("StoryListMenu", true, false) as PopupMenu
	_check(popup != null and popup.visible and board.selected != 1, "押し直した右クリックは有効")
	print("オブジェクト右ホイール 成功 %d 件、失敗 %d 件" % [passed, failed])
	quit(int(failed > 0))
