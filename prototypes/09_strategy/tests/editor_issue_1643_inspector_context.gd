# 設定欄のリストと数値の右クリックを画面上から確認する。
extends "res://tests/editor_issue_1643_movement_menu.gd"


func _run() -> void:
	root.gui_embed_subwindows = true
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(1920, 1080)
	await _settle()
	var board := Board.new()
	root.add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	board.edit_shot({"duration": 8.0, "layer_order": "free", "tracks": []})
	board.add_short_text()
	board.seek(0.4)
	await _settle()
	var split := board.find_child("StoryColumnSplit", true, false) as SplitContainer
	split.split_offset += int(board._inspector.size.x) - 316
	await _settle()
	var before := board.shot.duplicate(true)
	for extent in [Vector2i(1920, 1080), Vector2i(1366, 768)]:
		root.size = extent
		await _settle()
		var icon := board._inspector.title.get_node("StoryHeadingList") as Button
		var motion := InputEventMouseMotion.new()
		motion.position = icon.get_global_rect().get_center()
		motion.global_position = motion.position
		root.push_input(motion, true)
		await _click(motion.position)
		await _verify_menu(board, "現在の設定でプリセットを作成")
		_check(not icon.button_pressed, "リストは押下状態を保持しない")
		var slider: Control = board._property_rows.x.input
		await _right(slider.bar)
		await _verify_menu(board, "フィルタ効果を追加", extent.x == 1920)
		slider._edit()
		await _settle()
		await _right(slider.get_line_edit())
		var edit_menu: PopupMenu = slider.get_line_edit().get_menu()
		_check(edit_menu.visible and edit_menu.get_item_index(1625) >= 0, "直接入力のメニュー")
		edit_menu.hide()
		slider.get_line_edit().release_focus()
		await _settle()
		_check(board.shot == before, "開閉で値を変えない")
		await _click_linear(await _open(board))
		slider = board._property_rows.x.input
		for field in slider.pair.get_children():
			await _right(field.bar)
			await _verify_menu(board, "フィルタ効果を追加")
		board.undo_edit()
		await _settle()
	board.free()
	print("設定メニュー 成功 %d 失敗 %d" % [passed, failed])
	quit(int(failed > 0))


func _right(target: Control) -> void:
	var motion := InputEventMouseMotion.new()
	motion.position = target.get_global_rect().get_center()
	motion.global_position = motion.position
	root.push_input(motion, true)
	for down in [true, false]:
		var event := InputEventMouseButton.new()
		event.position = motion.position
		event.global_position = motion.position
		event.button_index = MOUSE_BUTTON_RIGHT
		event.pressed = down
		root.push_input(event, true)
	await _settle()


func _verify_menu(board: Board, first: String, capture := false) -> void:
	var menu := board._panel_layout.get_node_or_null("StoryInspectorMenu") as PopupMenu
	_check(menu != null and menu.visible and menu.get_item_text(0) == first, first)
	if menu:
		_check(menu.position.x > 1300, "操作した欄の近くに開く")
		var path := OS.get_environment("VAHREN_BAND_CAPTURE")
		if capture and not path.is_empty():
			root.get_texture().get_image().save_png(path)
		menu.hide()
		await _settle()
