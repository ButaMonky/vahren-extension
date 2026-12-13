# 時間制御メニューの並び替え、階層設定と表示を確認。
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
	button.file = "user://test_time_%d.cfg" % Time.get_ticks_usec()
	board.select_track(0)
	board.channel = "y"
	board.selected_key = 1
	board._rebuild()
	await _settle()
	var before := board.shot.duplicate(true)
	var bar := board.find_child("StoryMainMenu", true, false)
	var settings: PopupMenu = bar.get_child(3).get_popup()
	var index := settings.get_item_index(41433)
	_check(index >= 0 and not settings.is_item_disabled(index), "設定メニューを有効化")
	for extent in [Vector2i(1920, 1080), Vector2i(1366, 768)]:
		root.size = extent
		await _settle()
		settings.index_pressed.emit(index)
		await _settle()
		var dialog := button.settings
		var rows := dialog.rows
		_check(dialog.visible and rows.get_child_count() == 4, "既定4件")
		var first := rows.get_child(0)
		var last := rows.get_child(3)
		var origin := Vector2(dialog.position)
		await _gesture(origin + first.get_child(1).get_global_rect().get_center(), origin + last.get_child(1).get_global_rect().get_center(), MOUSE_BUTTON_LEFT)
		_check(first.get_index() == 3, "ドラッグで末尾へ")
		var box: CheckBox = rows.get_child(0).get_child(0)
		var point := origin + box.get_global_rect().get_center()
		await _gesture(point, point, MOUSE_BUTTON_LEFT)
		_check(not box.button_pressed, "非表示")
		var label: LineEdit = last.get_child(2)
		label.text = "移動\\緩急"
		var select: MenuButton = first.get_child(3)
		select.about_to_popup.emit()
		select.get_popup().index_pressed.emit(1)
		_check(first.get_child(2).text == label.text, "ラベルを再利用")
		await _settle()
		var path := OS.get_environment("VAHREN_BAND_CAPTURE")
		if not path.is_empty():
			root.get_texture().get_image().save_png(path if extent.x == 1920 else path.get_basename() + "-small.png")
		point = origin + dialog.get_ok_button().get_global_rect().get_center()
		await _gesture(point, point, MOUSE_BUTTON_LEFT)
		await _settle()
		_check(not dialog.visible and board.shot == before, "作品を変更せず設定だけ保存")
		button.about_to_popup.emit()
		_check(menu.get_item_text(0) == "減速移動" and menu.get_item_text(1) == "移動", "非表示と順序を反映")
		var group := menu.get_item_submenu_node(1)
		if not group:
			quit(1)
			return
		var nested := group.get_item_submenu_node(0)
		_check(group.get_item_text(0) == "緩急" and nested.get_item_text(0) == "加減速移動" and nested.get_item_text(1) == "等速移動", "階層と順序を再現")
		nested.index_pressed.emit(1)
		_check(panel.graph._handles == [0.0, 0.0, 1.0, 1.0], "階層内の最後の曲線を適用")
		_check(board.undo_edit() and board.shot == before, "曲線を取り消す")
		await _settle()
		button.open_settings()
		await _settle()
		_check(rows.get_child(3).get_child(2).text == "移動\\緩急" and not rows.get_child(0).get_child(0).button_pressed, "再読込")
		rows.get_child(3).get_child(2).clear()
		dialog.hide()
		button.open_settings()
		_check(rows.get_child(3).get_child(2).text == "移動\\緩急", "未確定の変更を破棄")
		var item := rows.get_child(1).get_child(1) as Button
		point = Vector2(dialog.position) + item.get_global_rect().get_center()
		await _gesture(point, point, MOUSE_BUTTON_RIGHT)
		var popup := dialog.get_child(-1) as PopupMenu
		_check(popup != null and popup.visible, "項目の右クリック")
		if popup:
			popup.index_pressed.emit(0)
			popup.hide()
			_check(rows.get_child(0).get_child(1) == item, "上へ移動")
		dialog.hide()
		DirAccess.remove_absolute(ProjectSettings.globalize_path(button.file + ".menu"))
	board.free()
	print("時間制御メニュー 成功 %d 失敗 %d" % [passed, failed])
	quit(int(failed > 0))
