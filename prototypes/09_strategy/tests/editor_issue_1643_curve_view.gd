extends "res://tests/editor_issue_1637_detail_panels.gd"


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
	board._panel_layout._set_open("curve", true)
	board.shot.tracks[0].keys = {"x": [[0.0, 420.0, "curve", [0.5, 0.16, 0.08, 0.98]], [1.0, 710.0, "linear"]]}
	board.edit_shot(board.shot.duplicate(true))
	board.select_track(0)
	board.channel = "x"
	board.selected_key = 0
	board._rebuild()
	await _settle()
	var panel := board._curve_panel
	var view: Variant = panel.graph._graph
	for extent in [Vector2i(1920, 1080), Vector2i(1366, 768)]:
		root.size = extent
		await _settle()
		var rect: Rect2 = view._plot_rect()
		var origin: Vector2 = view.global_position
		print(extent, " ", origin, " ", view.size)
		_check(view.is_visible_in_tree(), "時間制御の表示")
		_check(view.plot_position(Vector2(0.5, 0.16)).distance_to(rect.position + rect.size * Vector2(0.16, 0.5)) < 0.01, "横が値、縦が時間")
		var path := OS.get_environment("VAHREN_BAND_CAPTURE")
		if not path.is_empty():
			root.get_texture().get_image().save_png(path if extent.x == 1920 else path.get_basename() + "-small.png")
		var before := board.shot.duplicate(true)
		var history: int = board.get_edit_history().position
		var local := rect.position + rect.size * Vector2(0.4, 0.6)
		var anchor := origin + local
		await _gesture(anchor, anchor, MOUSE_BUTTON_WHEEL_UP, true)
		_check(view.level == 3 and view._plot_rect().size.y == rect.size.y, "Ctrlホイールで横125%")
		_check(view.plot_position(Vector2(0.4, 0.4)).distance_to(local) < 0.01, "カーソル位置を固定")
		var old: Vector2 = view.offset
		await _gesture(anchor, anchor + Vector2(15, 12), MOUSE_BUTTON_RIGHT)
		_check(view.offset.is_equal_approx(old + Vector2(15, 0)), "右ドラッグで横移動")
		_check(not board._panel_layout.get_child(-1) is PopupMenu, "ドラッグでメニューなし")
		await _gesture(anchor, anchor, MOUSE_BUTTON_RIGHT)
		var popup := board._panel_layout.get_child(-1) as PopupMenu
		_check(popup != null and popup.visible, "右クリックでメニュー")
		if not popup:
			quit(1)
			return
		var zoom := popup.get_item_submenu_node(6)
		_check(zoom.item_count == 13 and zoom.is_item_checked(0) and zoom.is_item_checked(4), "横方向と倍率にチェック")
		zoom.id_pressed.emit(0)
		zoom.id_pressed.emit(12)
		popup.hide()
		await _settle()
		_check(view._plot_rect().size.is_equal_approx(rect.size * 8), "両方向800%")
		await _gesture(anchor, anchor + Vector2(15, 12), MOUSE_BUTTON_RIGHT)
		_check(view.offset.y == 12, "縦移動")
		var menu := panel.graph.zoom_menu()
		menu.id_pressed.emit(1)
		_check(view.offset == Vector2.ZERO and view._plot_rect().size == rect.size / 2, "50%中央")
		menu.id_pressed.emit(3)
		menu.id_pressed.emit(0)
		menu.free()
		_check(board.shot == before and board.get_edit_history().position == history, "表示操作は編集しない")
		await _gesture(anchor, anchor, MOUSE_BUTTON_WHEEL_UP, true)
		await _gesture(anchor, anchor + Vector2(15, 12), MOUSE_BUTTON_RIGHT)
		_check(view.level == 3 and view.offset.x != 0, "拡大・移動中に編集")
		await _gesture(origin + view.plot_position(Vector2(0.5, 0.16)), origin + view.plot_position(Vector2(0.6, 0.3)), MOUSE_BUTTON_LEFT)
		var key: Array = board.shot.tracks[0].keys.x[0]
		_check(absf(key[3][0] - 0.6) < 0.02 and absf(key[3][1] - 0.3) < 0.02, "制御点の座標変換")
		_check(board.undo_edit() and board.shot == before, "制御点の移動を戻す")
		await _settle()
		view.zoom(2, view.size / 2, true)
	board.free()
	print("時間制御表示 成功 %d 失敗 %d" % [passed, failed])
	quit(int(failed > 0))


func _gesture(start: Vector2, end: Vector2, button: MouseButton, ctrl := false) -> void:
	for down in [true, false]:
		var point := start if down else end
		var motion := InputEventMouseMotion.new()
		motion.position = point
		motion.global_position = point
		motion.ctrl_pressed = ctrl
		if not down and button in [MOUSE_BUTTON_RIGHT, MOUSE_BUTTON_LEFT]:
			motion.button_mask = MOUSE_BUTTON_MASK_RIGHT if button == MOUSE_BUTTON_RIGHT else MOUSE_BUTTON_MASK_LEFT
			motion.relative = end - start
		root.push_input(motion, true)
		await process_frame
		var click := InputEventMouseButton.new()
		click.position = point
		click.global_position = point
		click.ctrl_pressed = ctrl
		click.pressed = down
		click.button_index = button
		if down and button in [MOUSE_BUTTON_RIGHT, MOUSE_BUTTON_LEFT]:
			click.button_mask = MOUSE_BUTTON_MASK_RIGHT if button == MOUSE_BUTTON_RIGHT else MOUSE_BUTTON_MASK_LEFT
		root.push_input(click, true)
		await process_frame
	await _settle()
