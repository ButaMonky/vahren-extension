extends "res://tests/editor_issue_1645_layer_view_menu.gd"

const SELECT := "オブジェクト選択"


func _right(board: Control, down_ctrl: bool, up_ctrl: bool) -> PopupMenu:
	var line: Control = board._timeline
	for down in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_RIGHT
		event.pressed = down
		event.ctrl_pressed = down_ctrl if down else up_ctrl
		event.position = Vector2(line.LABELS + 40, line.HEADER + 12)
		line._gui_input(event)
	await _settle()
	return board.find_child("StoryAddObjectMenu", true, false) as PopupMenu


func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	root.gui_embed_subwindows = true
	var fit := root.get_node("ScreenFit")
	if root.size_changed.is_connected(fit.fit):
		root.size_changed.disconnect(fit.fit)
	var path := OS.get_environment("VAHREN_BAND_CAPTURE")
	var board := Board.new()
	root.add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for extent in [Vector2i(1920, 1080), Vector2i(1366, 768)]:
		root.size = extent
		root.content_scale_size = extent
		board.edit_shot({"duration": 10.0, "layer_order": "free", "tracks": [
			{"id": "a", "kind": "text", "layer": 2, "start": 1.0, "end": 3.0},
			{"id": "b", "kind": "text", "layer": 3, "start": 4.0, "end": 6.0}]})
		await _settle()
		board.seek(0.0)
		var history: int = board.get_edit_history().position
		for pair in [[false, false], [true, false], [false, true], [true, true]]:
			var menu := await _right(board, pair[0], pair[1])
			if not is_instance_valid(menu):
				_check(false, "空白メニューを開く")
				break
			var index := _index(menu, SELECT)
			_check(menu.is_item_disabled(index) == (not pair[1]), "開いた時点のCtrl "+str(pair))
			menu.position = Vector2i(100, 100)
			await _settle()
			var child := _sub(menu, SELECT)
			if pair[1] and not menu.is_item_disabled(index):
				menu.set_focused_item(index)
				var key := InputEventKey.new()
				key.keycode = KEY_RIGHT
				key.pressed = true
				root.push_input(key, true)
				await create_timer(0.35).timeout
				await _settle()
				_check(child.visible and child.item_count == 4, "Ctrlを離しても右キーで4項目を開く")
				for i in child.item_count:
					_check(not child.is_item_disabled(i), "選択項目 "+child.get_item_text(i))
			if pair[0] == pair[1] and not path.is_empty():
				var mode := "ctrl" if pair[1] else "normal"
				root.get_texture().get_image().get_region(Rect2i(90, 370, 920, 220)).save_png(path.replace(".png", "-%s-%d.png" % [mode, extent.y]))
			if pair[0] and pair[1] and child.visible:
				_choose(child, "全てのオブジェクトを選択")
				_check(board._band_selection.size() == 2, "全選択")
			menu.hide()
			await _settle()
		_check(board.get_edit_history().position == history, "メニュー操作は履歴外")
	board.free()
	print("Ctrl空白選択 成功 %d 失敗 %d" % [passed, failed])
	quit(int(failed > 0))
