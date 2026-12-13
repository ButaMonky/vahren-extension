# 時間制御の見出しをクリックし、表示した候補を座標で選ぶ。
extends "res://tests/editor_issue_1643_color_target.gd"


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
	board.shot.tracks[0].keys = {
		"x": [[0.0, 420.0, "curve", [0.5, 0.16, 0.08, 0.98]], [1.0, 710.0, "linear"]],
		"y": [[0.0, 320.0, "curve", [0.1, 0.2, 0.8, 0.8]], [0.8, 510.0, "curve", [0.3, 0.4, 0.9, 0.8]], [1.6, 200.0, "linear"]],
		"opacity": [[0.0, 1.0, "linear"], [1.0, 0.6, "linear"]]
	}
	board.edit_shot(board.shot.duplicate(true))
	var panel := board._curve_panel
	board._panel_layout._set_open("curve", true)
	var selector := panel.targets
	var menu := selector.get_popup()
	for extent in [Vector2i(1920, 1080), Vector2i(1366, 768)]:
		root.size = extent
		board.select_track(0)
		board.seek(0.4)
		await _settle()
		var before := board.shot.duplicate(true)
		var position: int = board.get_edit_history().position
		_check(not selector.disabled and not panel.graph.visible, "未選択から見出しで選べる")
		await _click(selector.get_global_rect().get_center())
		_check(menu.visible and menu.item_count == 3, "時間制御だけを列挙")
		if not menu.visible or menu.item_count != 3:
			quit(1)
			return
		_check(menu.get_item_text(0).begins_with("[X]") and menu.get_item_text(2).contains("0.800秒"), "複数区間を区別")
		await _pick_color(menu, 0)
		# "curve" はベジェ移動（区間ごとの曲線）。直線移動(時間制御) は物全体の曲線（#1563 T1）になった。
		_check(panel.graph.visible and panel.title.text.contains("テキスト [X] " + board.Terms.text("motion.curve")), "対象名と移動方法")
		await _click(selector.get_global_rect().get_center())
		_check(menu.is_item_checked(0) and not menu.is_item_checked(2), "編集中の区間にチェック")
		var path := OS.get_environment("VAHREN_BAND_CAPTURE")
		print(extent, panel.global_position, panel.size, menu.position, menu.size)
		if not path.is_empty():
			root.get_texture().get_image().save_png(path if extent.x == 1920 else path.get_basename() + "-small.png")
		await _pick_color(menu, 2)
		_check(board.channel == "y" and board.selected_key == 1 and panel.graph.handle_at(0).is_equal_approx(Vector2(0.3, 0.4)), "Yの後半へ切替")
		_check(is_equal_approx(board.time, 0.4) and board.shot == before and board.get_edit_history().position == position, "再生位置と作品を維持")
		panel.graph.drag_to(0, Vector2(0.15, 0.6))
		panel.graph.finish_drag()
		var keys: Dictionary = board.shot.tracks[0].keys
		_check(is_equal_approx(keys.y[1][3][1], 0.6), "選んだ区間を編集")
		_check(keys.y[0] == before.tracks[0].keys.y[0] and keys.x == before.tracks[0].keys.x, "他の区間を維持")
		_check(board.undo_edit() and board.shot == before, "取り消し")
		await _settle()
		await _click(selector.get_global_rect().get_center())
		board.select_track(1)
		await _settle()
		_check(not menu.visible and selector.disabled and not panel.graph.visible, "帯の変更で候補を解除")
		menu.index_pressed.emit(0)
		_check(board.selected == 1 and board.shot == before, "古いメニューから変更しない")
	panel.auto_open = false
	board._panel_layout._set_open("curve", false)
	var movement := board.MovementMenu.new()
	board.add_child(movement)
	movement.setup(board, "x")
	movement.id_pressed.emit(2)
	await _settle()
	_check(not panel.is_visible_in_tree() and panel.curve_channel == "x", "自動表示オフを尊重")
	panel.auto_open = true
	board._rebuild()
	await _settle()
	_check(panel.is_visible_in_tree(), "自動表示オン")
	_check(panel.title.text.contains("[X] 直線移動(時間制御)"), "物全体の時間制御を見出しに表示")
	movement = board.MovementMenu.new()
	board.add_child(movement)
	movement.setup(board, "x")
	movement.id_pressed.emit(5)
	await _settle()
	_check(panel.title.text.contains("[X] 補間移動(時間制御)") and panel.curve_channel == "x", "移動方法の変更を見出しに反映")
	board.free()
	print("時間制御対象 成功 %d 失敗 %d" % [passed, failed])
	quit(int(failed > 0))
