# 時間制御プリセットの登録、再読込、選択と取り消し。
extends "res://tests/editor_issue_1642_inspector_time.gd"

const PRESET_TIP := "制御点のプリセットを読込"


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
	var button := panel.curve_presets
	var menu := button.get_popup()
	button.use_folder("user://test_time_%d" % Time.get_ticks_usec())
	board.select_track(0)
	board.channel = "y"
	board.selected_key = 1
	board._rebuild()
	await _settle()
	var before := board.shot.duplicate(true)
	await _click(button.get_global_rect().get_center())
	_check(menu.visible and menu.item_count == 6, "リストを開く")
	for i in 4:
		_check(menu.get_item_text(i) == ["等速移動", "加速移動", "減速移動", "加減速移動"][i], "既定の順序")
	await _pick_preset(menu, 5)
	_check(button.dialog.visible, "作成画面")
	button.field.text = "加速移動"
	button.dialog.confirmed.emit()
	_check(button.dialog.visible and not button.warning.text.is_empty(), "既定名を保護")
	button.field.text = "波止場"
	await _click(Vector2(button.dialog.position) + button.dialog.get_ok_button().get_global_rect().get_center())
	_check(not button.dialog.visible and board.shot == before, "作成で作品を変更しない")
	button.custom.clear()
	for extent in [Vector2i(1920, 1080), Vector2i(1366, 768)]:
		root.size = extent
		await _settle()
		var history: int = board.get_edit_history().position
		_check(button.tooltip_text == PRESET_TIP and button.get_tooltip(button.size * 0.5) == PRESET_TIP,
			"時間制御の一覧ボタンが制御点の読込を案内 " + str(extent))
		_check(not button.disabled and not menu.visible and button.accessibility_name == "時間制御のプリセット",
			"案内の取得後も読み上げ名と操作可能な状態を維持 " + str(extent))
		await _click(button.get_global_rect().get_center())
		_check(menu.item_count == 8 and menu.get_item_text(5) == "波止場", "登録した曲線を再読込")
		print(extent, panel.global_position, panel.size, menu.position, menu.size)
		var path := OS.get_environment("VAHREN_BAND_CAPTURE")
		if not path.is_empty():
			root.get_texture().get_image().save_png(path if extent.x == 1920 else path.get_basename() + "-small.png")
		await _pick_preset(menu, 3)
		var keys: Dictionary = board.shot.tracks[0].keys
		_check(keys.y[1][3] == [0.5, 0.0, 0.5, 1.0] and panel.graph._handles == keys.y[1][3], "加減速を表示と作品に反映")
		_check(keys.y[0] == before.tracks[0].keys.y[0] and keys.x == before.tracks[0].keys.x, "隣の区間と別項目を維持")
		_check(board.get_edit_history().position == history + 1, "履歴1件")
		await _click(button.get_global_rect().get_center())
		await _pick_preset(menu, 5)
		_check(board.shot == before, "登録曲線を再適用")
		_check(board.undo_edit() and board.shot.tracks[0].keys.y[1][3] == [0.5, 0.0, 0.5, 1.0], "適用を取り消す")
		_check(board.undo_edit() and board.shot == before, "元の編集に戻す")
		await _settle()
	var expected := [[0.0, 0.0, 1.0, 1.0], [0.5, 0.0, 1.0, 1.0], [0.0, 0.0, 0.5, 1.0]]
	for i in 3:
		await _click(button.get_global_rect().get_center())
		await _pick_preset(menu, i)
		_check(board.shot.tracks[0].keys.y[1][3] == expected[i], "既定の曲線 " + str(i))
		_check(board.undo_edit() and board.shot == before, "既定の曲線を取り消す")
		await _settle()
	await _click(button.get_global_rect().get_center())
	board.select_track(1)
	await _settle()
	_check(button.disabled and not menu.visible, "対象解除で閉じる")
	_check(button.accessibility_name == "時間制御のプリセット", "対象解除後も読み上げ名は変えない")
	menu.index_pressed.emit(1)
	_check(board.shot == before, "古い選択を適用しない")
	for entry in DirAccess.get_files_at(ProjectSettings.globalize_path(button.folder)):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(button.folder.path_join(entry)))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(button.folder))
	board.free()
	print("時間制御プリセット 成功 %d 失敗 %d" % [passed, failed])
	quit(int(failed > 0))


func _pick_preset(menu: PopupMenu, index: int) -> void:
	await create_timer(0.22).timeout
	# 実画面での項目中央。区切り線は色の一覧と異なり行高に含めない。
	var y := menu.size.y - 17 if index == menu.item_count - 1 else (17 + index * 27 if index < 4 else 129)
	var point := Vector2(menu.position) + Vector2(72, y)
	var motion := InputEventMouseMotion.new()
	motion.position = point
	motion.global_position = point
	motion.relative = Vector2(2, 5)
	root.push_input(motion, true)
	await process_frame
	for down in [true, false]:
		var click := InputEventMouseButton.new()
		click.position = point
		click.global_position = point
		click.button_index = MOUSE_BUTTON_LEFT
		click.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
		click.pressed = down
		root.push_input(click, true)
		await process_frame
	await _settle()
	_check(not menu.visible, "候補をクリックすると閉じる")
