extends "res://tests/editor_issue_1645_layer_view_menu.gd"

var board: Board


func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	root.gui_embed_subwindows = true
	root.size = Vector2i(1920,1080)
	await _settle()
	board = Board.new()
	root.add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var folder := ProjectSettings.globalize_path("user://model_%d_%d" % [OS.get_process_id(), Time.get_ticks_usec()])
	var source := folder.path_join("三角形.obj")
	var created := DirAccess.make_dir_absolute(folder) == OK
	_check(created, "試験専用フォルダを作成")
	if not created:
		board.free()
		quit(1)
		return
	var stream := FileAccess.open(source, FileAccess.WRITE)
	_check(stream != null, "三角形のOBJを作成")
	if stream == null:
		DirAccess.remove_absolute(folder)
		board.free()
		quit(1)
		return
	stream.store_string("o Triangle\nv 0 0 0\nv 1 0 0\nv 0 1 0\nf 1 2 3\n")
	stream.close()
	for extent in [Vector2i(1920,1080), Vector2i(1366,768)]:
		root.size = extent
		await _exercise(extent, source)
	board.free()
	DirAccess.remove_absolute(source)
	DirAccess.remove_absolute(folder)
	print("モデルファイル 成功 ", passed, " 失敗 ", failed)
	quit(int(failed > 0))


func _menu_key(code: Key) -> void:
	for down in [true,false]:
		var key := InputEventKey.new()
		key.keycode = code
		key.pressed = down
		root.push_input(key, true)


func _add_model() -> void:
	var line := board._timeline
	line.set_scale_level(18, 0.0)
	line.scroll_to_time(0)
	board._timeline_scroll.scroll_vertical = 0
	await _settle()
	var point := Vector2(line.pixel(1.0), line.HEADER + (line.layer_slot(2) + 0.5) * line.row_height)
	for down in [true,false]:
		var event := InputEventMouseButton.new()
		event.position = line.get_global_transform_with_canvas() * point
		event.global_position = event.position
		event.button_index = MOUSE_BUTTON_RIGHT
		event.pressed = down
		root.push_input(event, true)
	await _settle()
	var menu := board.find_child("StoryAddObjectMenu", true, false) as PopupMenu
	_check(menu != null and menu.visible, "空白を右クリック")
	if menu == null:
		return
	var label := "メディアオブジェクトを追加"
	var media := _sub(menu, label)
	menu.set_focused_item(_index(menu, label))
	_menu_key(KEY_RIGHT)
	await create_timer(0.35).timeout
	await _settle()
	var index := _index(media, "モデルファイル")
	var enabled := media.visible and index >= 0 and not media.is_item_disabled(index)
	_check(enabled, "モデルファイルを選択できる")
	if not enabled:
		menu.hide()
		return
	media.set_focused_item(index)
	_menu_key(KEY_ENTER)
	await _settle()


func _exercise(extent: Vector2i, source: String) -> void:
	board.edit_shot({"duration":8.0, "layer_order":"free", "tracks":[]})
	await _settle()
	var empty := board.shot.duplicate(true)
	await _add_model()
	var item := board._current()
	_check(board.shot.tracks.size() == 1 and item.get("kind") == Board.Cuts.FRAME_CLIP and item.has("model_object"), "モデルを1本追加して選択")
	if not item.has("model_object"):
		return
	_check(item.layer == 2 and is_equal_approx(item.start,1.0) and item.end > item.start, "押した段と時刻")
	_check(item.model_object == {"file":"", "adjust":false} and not item.has("frame_clip") and not item.has("video") and not item.has("figure"), "未指定、座標系の調整なし")
	_check(Board.Cuts.validate(board.shot).is_empty(), "ファイル未指定の状態で検証")
	var added := board.shot.duplicate(true)
	_check(board.undo_edit() and board.shot == empty, "追加を取り消す")
	_check(board.redo_edit() and board.shot == added, "追加をやり直す")
	await _settle()
	var file := board._fields.find_child("StoryModelFile",true,false) as Button
	var adjust := board._fields.find_child("StoryModelAdjust",true,false) as BaseButton
	_check(file != null and adjust != null, "ファイルと座標系の設定欄")
	if file == null or adjust == null:
		return
	_check(file.is_visible_in_tree() and not file.disabled and adjust.text == "座標系を調整" and not adjust.button_pressed, "設定の初期表示")
	file.pressed.emit()
	await _settle()
	var dialog := root.find_child("StoryModelDialog",true,false) as FileDialog
	_check(dialog != null and dialog.visible, "モデルファイルの選択窓")
	if dialog == null:
		return
	_check(dialog.title == "モデルファイル", "モデル選択窓のタイトル")
	_check(dialog.file_mode == FileDialog.FILE_MODE_OPEN_FILE and dialog.filters == PackedStringArray(["*.obj, *.pmx, *.pmd ; モデルファイル"]), "単一選択とモデル（OBJ・PMX・PMD）フィルター")
	dialog.current_dir = source.get_base_dir()
	await _settle()
	var lists := dialog.get_vbox().find_children("*", "Tree", true, false)
	for list: Tree in lists:
		if list.get_root() == null:
			continue
		for entry: TreeItem in list.get_root().get_children():
			if entry.get_text(0) == source.get_file():
				entry.select(0)
				list.item_selected.emit()
	await _settle()
	_check(not dialog.get_ok_button().disabled and dialog.current_file == source.get_file(), "OBJを選択して開ける")
	if dialog.get_ok_button().disabled:
		print("一覧 ",lists.size()," 指定 ",dialog.current_file)
		dialog.hide()
		dialog.queue_free()
		return
	dialog.get_ok_button().pressed.emit()
	await _settle()
	var loaded := board._current()
	_check(board.shot.tracks.size() == 1 and loaded.id == item.id and loaded.layer == item.layer and loaded.start == item.start and loaded.end == item.end, "同じ帯の段と時間を維持")
	_check(loaded.model_object == {"file":source, "adjust":false} and board.track_title(loaded) == source.get_file() and board._object_label(loaded) == source.get_file(), "選んだOBJの名前を表示")
	_check(Board.Cuts.validate(board.shot).is_empty(), "OBJを指定して検証")
	_check(board._inspector.master.tooltip_text == source.get_file(), "見出しにも選択したファイル名を表示")
	var assigned := board.shot.duplicate(true)
	adjust = board._fields.find_child("StoryModelAdjust",true,false) as BaseButton
	_check(adjust != null and adjust.is_visible_in_tree() and not adjust.disabled, "座標系を調整できる")
	if adjust == null:
		return
	adjust.button_pressed = true
	await _settle()
	var edited := board.shot.duplicate(true)
	_check(board._current().model_object == {"file":source, "adjust":true} and Board.Cuts.validate(edited).is_empty(), "座標系の変更を保存")
	var path := OS.get_environment("VAHREN_BAND_CAPTURE")
	if not path.is_empty() and extent.x == 1920:
		_check(root.get_texture().get_image().save_png(path) == OK, "設定後の画面を撮影")
	_check(board.undo_edit() and board.shot == assigned, "座標系だけ取り消す")
	_check(board.undo_edit() and board.shot == added, "ファイル指定を取り消す")
	_check(board.redo_edit() and board.shot == assigned, "ファイル指定を復元")
	_check(board.redo_edit() and board.shot == edited, "座標系を復元")
	await _settle()
	adjust = board._fields.find_child("StoryModelAdjust",true,false) as BaseButton
	_check(adjust != null and adjust.button_pressed and board.track_title(board._current()) == source.get_file(), "復元後の設定欄と帯名")
