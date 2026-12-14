extends "res://tests/editor_issue_1635_panel_lists.gd"


# 窓の内部に実際の押下と解放を届ける。
func _right(panel: Control, point: Vector2, delta := Vector2.ZERO) -> void:
	var start := panel.get_global_transform_with_canvas() * point
	for down in [true, false]:
		var where := start if down else start + delta
		var motion := InputEventMouseMotion.new()
		motion.position = where
		motion.global_position = where
		motion.button_mask = 0 if down else MOUSE_BUTTON_MASK_RIGHT
		panel.get_window().push_input(motion, true)
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_RIGHT
		event.position = where
		event.global_position = where
		event.pressed = down
		event.button_mask = MOUSE_BUTTON_MASK_RIGHT if down else 0
		panel.get_window().push_input(event, true)
	await _settle()


func _open_name(board: Control, heading: bool, track: Dictionary = {}) -> Window:
	var menu: PopupMenu
	if heading:
		await _right(board._timeline,Vector2(40,board._timeline._scroll_y()+12))
		menu = board.find_child("StorySceneHeadingMenu",true,false)
	elif board._scenes.get_window() == root:
		await _right(board._scenes,Vector2(43,37 if track.is_empty() else 65))
		menu = board.find_child("StoryListMenu",true,false)
	else:
		await _right(board._scenes,Vector2(43,65))
		menu = board._scenes.get_window().find_child("StoryListMenu",true,false)
	if not menu:
		_check(false,"右クリックにシーン名を変更")
		return null
	_check(not menu.is_item_disabled(menu.get_item_index(5)), "シーン名を変更を選べる")
	menu.id_pressed.emit(5)
	menu.hide()
	await _settle()
	var host: Window = board._timeline.get_window() if heading else board._scenes.get_window()
	return host.find_child("StorySceneRename",true,false) as Window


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

		var dialog := await _open_name(board,false)
		if dialog == null:
			board.free()
			continue
		print("名前窓 ",dialog.size," ",dialog.caption.get_global_rect()," ",dialog.tag.get_global_rect())
		_check(dialog.size == Vector2i(363,72),"窓の寸法")
		_check(dialog.caption.get_global_rect() == Rect2(51,12,300,21) and dialog.tag.get_global_rect() == Rect2(51,39,278,25),"2段の位置")
		_check(dialog.caption.has_selection() and dialog.caption.text == "Root","名前を選択")
		dialog.caption.text = "取消"
		dialog.tag.text = "仮"
		await _key_in_window(dialog,KEY_ESCAPE)
		_check(model == before and not is_instance_valid(dialog),"Escで両方取消")
		dialog = await _open_name(board,true)
		if not dialog:
			board.free()
			continue
		dialog.caption.text = "Scene13"
		dialog.tag.text = "Chapter13"
		dialog.tag.grab_focus()
		await _key_in_window(dialog,KEY_ENTER)
		_check(model.get("scene_name") == "Scene13" and model.get("scene_settings",{}).get("label") == "Chapter13","ラベルでEnter")
		_check(board.undo_edit() and model == before,"一度で両方戻す")
		_check(board.redo_edit(),"再適用")
		dialog = await _open_name(board,false)
		_check(dialog.caption.text == "Scene13" and dialog.tag.text == "Chapter13","再表示")
		var path := OS.get_environment("VAHREN_BAND_CAPTURE")
		if not path.is_empty():
			dialog.get_texture().get_image().save_png(path.replace(".png","-%d.png"%extent.y))
		dialog.caption.text = "取消"
		dialog.close_requested.emit()
		await _settle()
		_check(board._scene_title() == "Scene13","×で取消")
		board._navigation.create_scene(board,"Scene1",{"width":"1280","label":"Chapter2"})
		await _settle()
		board._panel_layout._detach("scenes")
		await _settle()
		dialog = await _open_name(board,false)
		_check(dialog.get_parent() == panel.get_window(),"別窓の上に表示")
		var menu: PopupMenu = dialog._choices.get_popup()
		_check(menu.item_count == 2 and menu.get_item_text(0) == "Chapter13","ラベル候補")
		_check(not dialog.is_embedded() and dialog.size == Vector2i(363,72),"細い別窓でも名前欄を切らない")
		dialog._choices.show_popup()
		await _settle()
		print("候補 ",menu.visible," ",menu.size," ",menu.position," ",dialog.position," ",panel.get_window().position," ",dialog.gui_embed_subwindows," ",dialog.tag.get_screen_position()," ",menu.is_embedded())
		_check(menu.visible and menu.size.x == 300 and menu.position.x == dialog.position.x + 51,"候補をラベル欄の左端に合わせる")
		menu.index_pressed.emit(0)
		menu.hide()
		dialog.caption.grab_focus()
		await _key_in_window(dialog,KEY_ENTER)
		_check(board.shot.scene_settings == {"width":"1280","label":"Chapter13"} and board._scene_title()=="Scene1","ラベルだけ変更")
		board._panel_layout._integrate("scenes")
		await _settle()
		board.free()
	print("シーン名 成功 %d 失敗 %d" % [passed,failed])
	quit(int(failed > 0))


func _key_in_window(dialog: Window, code: Key) -> void:
	for down in [true,false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.pressed = down
		dialog.push_input(event,true)
	await _settle()
