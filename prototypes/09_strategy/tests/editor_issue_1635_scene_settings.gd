extends "res://tests/editor_issue_1635_panel_lists.gd"


# 窓の内部に実際の押下と解放を届ける。
func _press(control: Control) -> void:
	var motion := InputEventMouseMotion.new()
	motion.position = control.get_global_rect().get_center() + Vector2(control.get_window().position)
	motion.global_position = motion.position
	root.push_input(motion,true)
	await _settle()
	for down in [true,false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.position = control.get_global_rect().get_center() + Vector2(control.get_window().position)
		event.global_position = event.position
		event.pressed = down
		event.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
		root.push_input(event,true)
	await _settle()


func _right(panel: Control, point: Vector2, delta := Vector2.ZERO) -> void:
	var start := panel.get_global_transform_with_canvas() * point
	for down in [true, false]:
		var where := start if down else start + delta
		var motion := InputEventMouseMotion.new()
		motion.position = where
		motion.global_position = where
		motion.button_mask = 0 if down else MOUSE_BUTTON_MASK_RIGHT
		root.push_input(motion, true)
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_RIGHT
		event.position = where
		event.global_position = where
		event.pressed = down
		event.button_mask = MOUSE_BUTTON_MASK_RIGHT if down else 0
		root.push_input(event, true)
	await _settle()


func _settings(board: Control, heading: bool, track: Dictionary = {}) -> Window:
	var menu: PopupMenu
	if heading:
		await _right(board._timeline,Vector2(40,board._timeline._scroll_y()+12))
		menu = board.find_child("StorySceneHeadingMenu",true,false)
	elif board._scenes.get_window() == root:
		await _right(board._scenes,Vector2(43,37 if track.is_empty() else 65))
		menu = board.find_child("StoryListMenu",true,false)
	else:
		board._scenes.open_context(Vector2(43,65))
		await _settle()
		menu = board._scenes.get_window().find_child("StoryListMenu",true,false)
	if not menu:
		_check(false,"右クリックにシーンの設定")
		return null
	_check(not menu.is_item_disabled(menu.get_item_index(6)), "シーンの設定を選べる")
	menu.id_pressed.emit(6)
	menu.hide()
	await _settle()
	var host: Window = board._timeline.get_window() if heading else board._scenes.get_window()
	return host.find_child("StorySceneSettings",true,false) as Window


func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	root.gui_embed_subwindows = true
	var fit := root.get_node("ScreenFit")
	if root.size_changed.is_connected(fit.fit):
		root.size_changed.disconnect(fit.fit)
	for extent in [Vector2i(1920,1080),Vector2i(1366,768)]:
		root.size = extent
		root.content_scale_size = extent
		await _settle()
		var board := Board.new()
		root.add_child(board)
		board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		var model := {"duration": 8.0, "layer_order": "free", "tracks": []}
		board.edit_shot(model)
		board.add_short_text()
		board.seek(1.5)
		var before := model.duplicate(true)
		var panel := board._scenes
		board._panel_layout._set_open("scenes",true)
		await _settle()

		var dialog := await _settings(board,false)
		if dialog == null:
			_check(false,"一覧から設定窓")
			board.free()
			continue
		_check(dialog.size == Vector2i(446,367) and dialog.title == "シーンの設定","設定窓の実寸")
		_check(dialog.fields.title.text == "Root" and dialog.fields.title.has_selection(),"Rootを選択")
		_check_dialog_focus_ink(dialog, "Root", true)
		dialog.fields.title.text = "取消"
		dialog.close_requested.emit()
		await _settle()
		_check(model == before,"閉じて変更なし")
		dialog = await _settings(board,true)
		dialog.fields.title.text = "Sample"
		dialog.fields.label.text = "Test"
		dialog.get_node("Choices_height").get_popup().index_pressed.emit(3)
		dialog.fields.rate.text = "30"
		dialog.fields.audio.text = "44100"
		await _press(dialog._ok)
		print(board._status.right)
		_check(model.get("scene_name") == "Sample" and model.get("scene_settings",{}).get("label") == "Test","名前とラベル")
		_check(board._status.right.begins_with("Sample ") and board._status.right.contains("1280×720") and board._status.right.contains("30fps") and board._status.right.ends_with("44.1kHz"),"下端に設定値")
		# フレームレートはタイムラインの目盛りになる（30fps なら 1.5 秒は 46 コマ目、8 秒は 240 コマ）。
		_check(board._status.left.ends_with("46 / 240") and board.time == 1.5 and model.tracks == before.tracks,"時刻と帯")
		dialog = await _settings(board,false)
		_check(dialog.fields.title.text == "Sample" and dialog.fields.label.text == "Test" and dialog.fields.width.text == "1280" and dialog.fields.height.text == "720","再表示")
		_check_dialog_focus_ink(dialog, "再表示", true)
		var capture := OS.get_environment("VAHREN_BAND_CAPTURE")
		if not capture.is_empty():
			dialog.get_texture().get_image().save_png(capture.replace(".png","-%d.png"%extent.y))
		await _press(dialog._ok)
		_check(board.undo_edit() and model == before,"無変更OKの後1回で元に戻る")
		_check(board.redo_edit() and board._status.right.contains("1280×720"),"再適用")
		var child := board._new_track(Board.Cuts.COMPOSITION)
		child.shot = {"duration":8.0,"tracks":[]}
		board._place_new_track(child)
		board._changed("子を追加")
		await _settle()
		dialog = await _settings(board,false,child)
		dialog.fields.title.text = "夜明け"
		dialog.fields.background.text = "#123456"
		await _press(dialog._ok)
		_check(child.shot.get("scene_name") == "夜明け" and board._scene_title()=="Sample","子だけ変更")
		dialog = await _settings(board,false,child)
		_check(dialog.fields.background.text == "#123456","背景色を復元")
		dialog.close_requested.emit()
		await _settle()
		board._navigation.create_scene(board,"朝",{"rate":"23.976","background":"#ffffff"})
		await _settle()
		board._panel_layout._detach("scenes")
		await _settle()
		dialog = await _settings(board,false)
		_check(dialog.get_parent() == panel.get_window() and dialog.fields.rate.text == "23.976","独立窓と小数レート")
		_check_dialog_focus_ink(dialog, "独立窓", true)
		dialog.fields.label.text = "朝方"
		dialog.fields.title.text_submitted.emit("朝")
		await _settle()
		_check(board.shot.scene_settings.label == "朝方" and board._status.right.contains("23.976fps"),"独立シーンの確定")
		board._panel_layout._integrate("scenes")
		await _settle()
		board.free()
	print("シーン設定 成功 %d 失敗 %d" % [passed,failed])
	quit(int(failed > 0))

# 名前枠と文字選択を別に確認し、他欄まで同じ色へ変えていないことも確かめる。
func _check_dialog_focus_ink(dialog: Window, tag: String, editing: bool) -> void:
	var title: LineEdit = dialog.fields.title
	var label: LineEdit = dialog.fields.label
	var title_focus := title.get_theme_stylebox("focus") as StyleBoxFlat
	var label_focus := label.get_theme_stylebox("focus") as StyleBoxFlat
	var title_normal := title.get_theme_stylebox("normal") as StyleBoxFlat
	_check(title.has_focus() and title.has_selection(), tag + " 名前欄に既存の焦点と選択")
	_check(title_focus.border_color == Color("646464" if editing else "1874cb")
		and not title_focus.draw_center and title_focus.get_border_width(SIDE_TOP) == 1,
		tag + " 名前欄のフォーカス枠色")
	_check(title.get_theme_color("selection_color") == Color("0078d7"), tag + " 文字の青い選択色を維持")
	_check(title_normal.border_color == Color("888888") and label_focus.border_color == Color("1874cb"),
		tag + " 非焦点の名前枠とラベルの焦点枠を維持")
