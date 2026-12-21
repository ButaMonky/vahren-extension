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
		_check(view.plot_position(Vector2(0.5, 0.16)).distance_to(rect.position + rect.size * Vector2(0.5, 0.84)) < 0.01, "横が時間、縦が値（AviUtl2 の時間制御編集）")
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
		var zoom_index := -1
		for i in popup.item_count:
			if popup.get_item_text(i) == "拡大表示":
				zoom_index = i
		var zoom := popup.get_item_submenu_node(zoom_index)
		_check(zoom.item_count == 14 and zoom.is_item_separator(1) and zoom.is_item_checked(0) and zoom.is_item_checked(5), "横方向と倍率にチェック")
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
	await _check_empty_release(board)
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


# 同じ帯の時間制御を、見出しの設定対象メニューから選ぶ。
func _choose_axis(panel: Variant, prop: String) -> void:
	panel.targets.about_to_popup.emit()
	var menu: PopupMenu = panel.targets.get_popup()
	for i in menu.item_count:
		var item: Dictionary = menu.get_item_metadata(i)
		if item.prop == prop:
			menu.index_pressed.emit(i)
			break
	await _settle()
	_check(panel.curve_channel == prop and panel.title.text.contains("[" + prop.to_upper() + "]"), "設定対象を切り替える：" + prop)


# Xの空所を押して離した後、Yの見出しだけでなく曲線と当たり判定も切り替わること。
func _check_empty_release(board: Board) -> void:
	var track: Dictionary = board.shot.tracks[0]
	var length := float(track.end) - float(track.start)
	track.keys = {}
	track.time_curves = {}
	for prop: String in ["x", "y"]:
		track.keys[prop] = [[0.0, 200.0, "linear_curve"], [length, 400.0, "linear"]]
		var value := 0.2 if prop == "x" else 0.8
		track.time_curves[prop] = {"link": false, "points": [
			[0.0, 0.0, 0.1, 0.1], [0.5, value, 0.1, 0.06], [1.0, 1.0, 0.1, 0.1]]}
	board.edit_shot(board.shot.duplicate(true))
	board.select_track(0)
	board.seek(0.4)
	var panel := board._curve_panel
	var view: Variant = panel.graph._graph
	var before := board.shot.duplicate(true)
	var history := board.get_edit_history().duplicate(true)
	for extent in [Vector2i(1920, 1080), Vector2i(1366, 768)]:
		root.size = extent
		await _settle()
		await _choose_axis(panel, "x")
		var blank: Vector2 = view.plot_position(Vector2(0.7, 0.5))
		var point: Vector2 = view.global_position + blank
		_check(view.is_visible_in_tree() and view.point_at(blank, view.data().points) < 0 and view.hit(blank, view.data().points)[1] < 0, "点と取っ手のない空所")
		board.seek(0.4)
		await _gesture(point, point, MOUSE_BUTTON_LEFT)
		_check(view._grab.is_empty() and view._work.is_empty() and view._base.is_empty(), "空所で離したら作業用の点を残さない")
		var track_now: Dictionary = board._current()
		var clicked: float = board.Cuts.key_origin(track_now) + 0.7 * (float(track_now.end) - float(track_now.start))
		_check(absf(board.time - clicked) <= 1.0 / 60.0 + 0.0001, "空所を押すと再生位置がそこへ動く（AviUtl2）")
		board.seek(0.4)
		await _choose_axis(panel, "y")
		var points: Array = view.data().points
		var drawn: Array = points if view._work.is_empty() else view._work
		var y: Vector2 = view.plot_position(Vector2(0.5, 0.8))
		_check(drawn == points and view.point_at(y, drawn) == 1 and view.point_at(y, points) == 1, "Yの描画対象と当たり判定が一致")
		_check(board.shot == before and board.get_edit_history() == history and is_equal_approx(board.time, 0.4), "空所と切替で作品・履歴を変えない")
		var path := OS.get_environment("VAHREN_BAND_CAPTURE")
		if not path.is_empty():
			root.get_texture().get_image().save_png(path.get_basename() + "-Y-%d.png" % extent.x)
