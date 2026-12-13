extends "res://tests/editor_issue_1645_layer_view_menu.gd"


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


func _rename(board: Control, menu: PopupMenu, value: String) -> void:
	var i := _index(menu, "シーン名を変更")
	_check(i >= 0 and not menu.is_item_disabled(i), "シーン名変更を選択")
	menu.id_pressed.emit(menu.get_item_id(i))
	menu.hide()
	await _settle()
	var dialog := board.find_child("StorySceneRename", true, false) as ConfirmationDialog
	var field := dialog.find_child("StorySceneName", true, false) as LineEdit
	field.text = value
	dialog.confirmed.emit()
	await _settle()


func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	root.gui_embed_subwindows = true
	var path := OS.get_environment("VAHREN_BAND_CAPTURE")
	for extent in [Vector2i(1920, 1080), Vector2i(1366, 768)]:
		root.size = extent
		await _settle()
		var board := Board.new()
		root.add_child(board)
		board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		board.edit_shot({"duration": 8.0, "layer_order": "free", "tracks": []})
		board.add_short_text()
		var scenes := board._scenes
		var line := board._timeline
		board._panel_layout._set_open("scenes", true)
		await _settle()
		_check(board._scene_title() == "Root", "未命名はRoot")
		await _right(line, Vector2(40, line._scroll_y() + 12))
		var menu := board.find_child("StorySceneHeadingMenu", true, false) as PopupMenu
		if menu == null:
			_check(false, "時間軸のシーン名でメニュー")
			board.free()
			continue
		_check(_index(menu, "コピー") == -1 and _index(menu, "ウィンドウ配置") == -1 and menu.item_count == 12, "時間軸の9項目と区切り")
		await _rename(board, menu, "霧の渡し場")
		_check(board._scene_title() == "霧の渡し場" and board._status.right.begins_with("霧の渡し場 "), "一覧と下端")
		_check(board.undo_edit() and board._scene_title() == "Root", "名前を戻す")
		_check(board.redo_edit() and board._scene_title() == "霧の渡し場", "名前をやり直す")
		await _settle()
		await _right(scenes, Vector2(45, 35))
		menu = board.find_child("StoryListMenu", true, false)
		_check(menu != null and _index(menu, "コピー") >= 0 and _index(menu, "ウィンドウ配置") > 0, "一覧行はコピー・配置付き")
		if menu:
			print("一覧メニュー ", menu.size)
			menu.position = Vector2i(210, 90)
			await _settle()
			if path:
				root.get_texture().get_image().save_png(path if extent.x == 1920 else path.get_basename() + "-small.png")
			menu.hide()
			await _settle()
		await _right(scenes, Vector2(45, 72))
		menu = board.find_child("StoryListMenu", true, false)
		_check(menu != null and menu.item_count == 4 and _index(menu, "シーン名を変更") == -1, "一覧の余白は3項目と区切り")
		if menu:
			menu.hide()
		board._panel_layout._set_open("player", true)
		await _settle()
		_check(board._scene_player.title.text.ends_with("霧の渡し場"), "シーン再生に名前を反映")
		board._panel_layout._set_open("player", false)
		var child := board._new_track(Board.Cuts.COMPOSITION)
		child.shot = {"duration": 8.0, "tracks": []}
		board._place_new_track(child)
		board._changed("子を追加")
		await _settle()
		await _right(scenes, Vector2(45, 62))
		menu = board.find_child("StoryListMenu", true, false)
		if menu:
			await _rename(board, menu, "夜の門")
		_check(child.shot.get("scene_name") == "夜の門" and board._scene_title() == "霧の渡し場", "子だけを変更")
		_check(board.undo_edit() and not board.shot.tracks[1].shot.has("scene_name"), "子の名前を取り消す")
		_check(board.redo_edit() and board.shot.tracks[1].shot.get("scene_name") == "夜の門", "子の名前を復元")
		child = board.shot.tracks[1]
		child.locked = true
		await _right(scenes, Vector2(45, 62))
		menu = board.find_child("StoryListMenu", true, false)
		_check(_disabled(menu, "シーン名を変更"), "鍵付きの子は変更できない")
		menu.hide()
		child.erase("locked")
		await _settle()
		board._open_embedded_scene(child)
		await _settle()
		var dialog := board.find_child("StoryCompositionEdit", true, false) as ConfirmationDialog
		var nested := dialog.find_child("StoryCompositionWorkbench", true, false) as Control
		nested._timeline._open_row_menu(Vector2(30, 10))
		await _settle()
		await _rename(nested, nested.find_child("StorySceneHeadingMenu", true, false), "夜明け")
		_check(dialog.title == "夜明け" and child.shot.scene_name == "夜の門", "子の見出しを確定前に更新")
		dialog.confirmed.emit()
		await _settle()
		_check(child.shot.scene_name == "夜明け" and board._scene_title() == "霧の渡し場", "反映時だけ親の子名を更新")
		for i in 50:
			var copy := child.duplicate(true)
			copy.id = "sub_%d" % i
			copy.layer = i + 10
			board.shot.tracks.append(copy)
		scenes.sync_rows()
		await _settle()
		await _right(scenes, Vector2(42, 155), Vector2(0, -81))
		_check(scenes._scroll.value == 3 and board.find_child("StoryListMenu", true, false) == null, "3行ドラッグはメニューなし")
		board.free()
	print("シーン見出し 成功 %d 失敗 %d" % [passed, failed])
	quit(int(failed > 0))
