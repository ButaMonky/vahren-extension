# 右クリックで時間制御の全区間をコピーする。
extends "res://tests/editor_issue_1643_curve_view.gd"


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
	board.add_short_text()
	board.add_short_text()
	board.shot.tracks[0].keys = {
		"x": [[0.0, 420.0, "curve", [0.5, 0.16, 0.08, 0.98]], [1.0, 710.0, "linear"]],
		"y": [[0.0, 320.0, "curve", [0.1, 0.2, 0.8, 0.8]], [0.8, 510.0, "curve", [0.3, 0.4, 0.9, 0.8]], [1.6, 200.0, "linear"]],
		"opacity": [[0.0, 1.0, "linear"], [1.0, 0.6, "linear"]]
	}
	board.shot.tracks[1].keys = {
		"x": [[0.0, 30.0, "in"], [0.4, 55.0, "linear"], [0.6, 70.0, "curve", [0.5, 0.3, 0.8, 0.9]], [1.5, 120.0, "linear"]]
	}
	board.shot.tracks[2].keys = board.shot.tracks[1].keys.duplicate(true)
	board.edit_shot(board.shot.duplicate(true))
	board._panel_layout._set_open("curve", true)
	var panel := board._curve_panel
	var before := board.shot.duplicate(true)
	for extent in [Vector2i(1920, 1080), Vector2i(1366, 768)]:
		root.size = extent
		await _target(board, 0, "y", 1)
		var menu := await _menu(board)
		if not menu:
			quit(1)
			return
		_check(not menu.is_item_disabled(2) and menu.get_item_text(2) == "コピー", "コピー可能")
		if extent.x == 1920:
			_check(menu.is_item_disabled(3), "未コピー")
		await _pick(menu, 2)
		_check(board.shot == before, "コピーで作品を変更しない")
		await _target(board, 0, "x", 0)
		menu = await _menu(board)
		_check(menu.is_item_disabled(3) and menu.get_item_tooltip(3).contains("区間数"), "異なる区間数は変更しない")
		menu.hide()
		await _target(board, 1, "x", 2)
		var history: int = board.get_edit_history().position
		menu = await _menu(board)
		_check(not menu.is_item_disabled(3) and menu.get_item_text(3) == "貼り付け", "貼り付け可能")
		_check(Rect2(menu.position, menu.size).grow(2).has_point(panel.graph._graph.get_global_rect().get_center()), "右クリック位置からメニューを開く")
		print(extent, panel.global_position, panel.size, menu.position, menu.size)
		var path := OS.get_environment("VAHREN_BAND_CAPTURE")
		if not path.is_empty():
			root.get_texture().get_image().save_png(path if extent.x == 1920 else path.get_basename() + "-small.png")
		await _pick(menu, 3)
		var keys: Array = board.shot.tracks[1].keys.x
		_check(keys[0].slice(2) == before.tracks[0].keys.y[0].slice(2) and keys[2].slice(2) == before.tracks[0].keys.y[1].slice(2), "時間制御全体を反映")
		_check(keys[1] == before.tracks[1].keys.x[1] and keys[3] == before.tracks[1].keys.x[3], "通常移動と終点を保持")
		_check(keys[0].slice(0, 2) == [0.0, 30.0] and keys[2].slice(0, 2) == [0.6, 70.0], "時刻と座標を保持")
		_check(board.shot.tracks[0] == before.tracks[0] and panel.graph._handles == before.tracks[0].keys.y[1][3], "コピー元と対象グラフ")
		_check(board.get_edit_history().position == history + 1 and is_equal_approx(board.time, 0.7), "履歴1件と再生位置")
		_check(board.undo_edit() and board.shot == before, "貼り付けを一括で戻す")
		await _settle()
		menu = await _menu(board)
		_check(not menu.is_item_disabled(3), "対象を変える前は貼り付け可能")
		await _target(board, 2, "x", 2)
		_check(panel._curve_target().indices.size() == 2, "切り替え先も2区間")
		menu.index_pressed.emit(3)
		menu.hide()
		_check(board.shot == before, "別の帯へ誤適用しない")
	board.free()
	print("時間制御コピー 成功 %d 失敗 %d" % [passed, failed])
	quit(int(failed > 0))


func _target(board: Board, track: int, prop: String, index: int) -> void:
	board.select_track(track)
	board.seek(0.7)
	board.channel = prop
	board.selected_key = index
	board._rebuild()
	await _settle()


func _menu(board: Board) -> PopupMenu:
	var point := board._curve_panel.graph._graph.get_global_rect().get_center()
	await _gesture(point, point, MOUSE_BUTTON_RIGHT)
	var menu := board._panel_layout.get_child(-1) as PopupMenu
	_check(menu != null and menu.visible, "グラフを右クリック")
	return menu


func _pick(menu: PopupMenu, index: int) -> void:
	await create_timer(0.22).timeout
	var point := Vector2(menu.position) + Vector2(70, (index + 0.5) * menu.size.y / 9)
	await _gesture(point, point, MOUSE_BUTTON_LEFT)
	_check(not menu.visible if is_instance_valid(menu) else true, "クリックで閉じる")
