extends "res://tests/editor_issue_1645_ruler_menu.gd"


func _mark_menu(board: Control, at: float) -> PopupMenu:
	var line: Control = board._timeline
	await _right(line, Vector2(line.pixel(at), line._scroll_y() + 22))
	return board.find_child("StoryRulerMenu", true, false)


func _drag(line: Control, at: float, distance: float, twice := false) -> void:
	var start := Vector2(line.pixel(at), line._scroll_y() + 22)
	var end := start + Vector2(distance, 0)
	for pressed in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = pressed
		event.double_click = twice and pressed
		event.position = start if pressed else end
		line._gui_input(event)
		if pressed and not twice:
			var motion := InputEventMouseMotion.new()
			motion.position = end
			motion.button_mask = MOUSE_BUTTON_MASK_LEFT
			line._gui_input(motion)
	await _settle()


func _run() -> void:
	root.gui_embed_subwindows = true
	root.mode = Window.MODE_WINDOWED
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
		board.edit_shot({"duration": 20.0, "layer_order": "free", "tracks": [
			{"id": "a", "kind": "text", "layer": 2, "start": 0.0, "end": 5.0, "properties": {"text": "霧の渡し場"}}]})
		await _settle()
		var line := board._timeline
		line.set_scale_level(20, 0.0)
		board.seek(0.5)
		var menu := await _mark_menu(board, 2.0)
		_choose(menu, "フレームをマーク")
		menu.hide()
		await _settle()
		var dialog := root.find_child("StoryMarkDialog", true, false) as Window
		_check(dialog.visible and dialog.memo.has_focus() and board._markers().is_empty(), "確定前は追加しない")
		_check(dialog.size == Vector2i(351, 45) and dialog.memo.get_rect() == Rect2(39, 12, 300, 21), "実機と同じメモ窓と入力領域")
		dialog.memo.text = "船着場"
		for down in [true, false]:
			var enter := InputEventKey.new()
			enter.keycode = KEY_ENTER
			enter.pressed = down
			dialog.push_input(enter, true)
		await _settle()
		_check(board.time == 0.5 and board._markers()[0].name == "船着場" and board._markers()[0].time == 2.0, "位置とメモ")
		menu = await _mark_menu(board, 2.0)
		_check(menu.get_item_text(0) == "マークのメモを変更" and menu.get_item_text(1) == "マークを削除" and not menu.is_item_checked(2), "専用メニュー")
		_choose(menu, "マークをロック")
		menu.hide()
		await _settle()
		var history: int = board.get_edit_history().position
		await _drag(line, 2.0, 40)
		_check(board.time == 0.5 and board._markers()[0].time == 2.0 and board.get_edit_history().position == history and not board._marker_seconds.editable, "ロック中は動かない")
		menu = await _mark_menu(board, 2.0)
		_check(menu.is_item_checked(2), "ロック状態を表示")
		_choose(menu, "マークをロック")
		menu.hide()
		await _settle()
		await _drag(line, 2.0, 40)
		var at: float = board._markers()[0].time
		_check(is_equal_approx(line.pixel(at) - line.pixel(2.0), 40.0) and board.time == 0.5, "解除後は再生位置を維持して移動")
		await _drag(line, at, 0, true)
		dialog = root.find_child("StoryMarkDialog", true, false)
		_check(dialog.memo.get_selected_text() == "船着場", "ダブルクリックで既存メモ全選択")
		if path:
			root.get_texture().get_image().save_png(path if extent.x == 1920 else path.get_basename() + "-small.png")
		dialog.memo.text = "渡し舟"
		dialog.memo.text_submitted.emit(dialog.memo.text)
		await _settle()
		_check(board._markers()[0].name == "渡し舟" and board.time == 0.5, "変更を反映")
		menu = await _mark_menu(board, at)
		_choose(menu, "マークのメモを変更")
		menu.hide()
		await _settle()
		dialog = root.find_child("StoryMarkDialog", true, false)
		dialog.memo.text = "取消"
		dialog.close_requested.emit()
		await _settle()
		_check(board._markers()[0].name == "渡し舟", "閉じると変更なし")
		menu = await _mark_menu(board, at)
		_choose(menu, "マークを削除")
		menu.hide()
		await _settle()
		_check(board._markers().is_empty() and board.undo_edit() and board._markers()[0].name == "渡し舟", "削除と取り消し")
		var bar := board.find_child("StoryTimelineScale", true, false) as Control
		_check(bar.size.y == 20 and bar._thumb().position.y == 4, "倍率列とつまみの上下余白")
		board.free()
	print("マークの操作 成功 %d 失敗 %d" % [passed, failed])
	quit(int(failed > 0))
