extends "res://tests/editor_issue_1645_layer_view_menu.gd"

const TITLE := "グループ制御(音声)"
var board: Board


func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	root.gui_embed_subwindows = true
	var fit := root.get_node("ScreenFit")
	if root.size_changed.is_connected(fit.fit):
		root.size_changed.disconnect(fit.fit)
	board = Board.new()
	root.add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for extent in [Vector2i(1920,1080), Vector2i(1366,768)]:
		root.size = extent
		root.content_scale_size = extent
		await _settle()
		await _exercise(extent)
	board.free()
	print("グループ制御(音声) 成功 ",passed," 失敗 ",failed)
	quit(int(failed > 0))


func _menu_key(code: Key) -> void:
	for down in [true,false]:
		var key := InputEventKey.new()
		key.keycode = code
		key.pressed = down
		root.push_input(key, true)


func _add_source(layer: int, title: String) -> void:
	var line := board._timeline
	line.set_scale_level(18, 0.0)
	line.scroll_to_time(0)
	board._timeline_scroll.scroll_vertical = 0
	await _settle()
	var point := Vector2(line.pixel(1.0), line.HEADER + (line.layer_slot(layer) + 0.5) * line.row_height)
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
	var branch := "オブジェクト制御"
	media.set_focused_item(_index(media, branch))
	_menu_key(KEY_RIGHT)
	await create_timer(0.35).timeout
	await _settle()
	media = _sub(media, branch)
	var index := _index(media, title)
	var enabled := media.visible and index >= 0 and not media.is_item_disabled(index)
	_check(enabled, title + "を選択できる")
	if not enabled:
		menu.hide()
		return
	media.set_focused_item(index)
	_menu_key(KEY_ENTER)
	await _settle()


# 音声素材や映像グループと別の制御帯として追加し、下段と右欄を照合。
func _exercise(extent: Vector2i) -> void:
	board.edit_shot({"duration":8.0, "layer_order":"free", "tracks":[]})
	await _settle()
	var empty := board.shot.duplicate(true)
	await _add_source(2, TITLE)
	var track := board._current()
	_check(track.get("kind") == Board.Cuts.AUDIO_GROUP_CONTROL, "音声の制御帯")
	if track.get("kind") != Board.Cuts.AUDIO_GROUP_CONTROL:
		return
	_check(track.layer == 2 and track.start == 1.0, "右クリックした段と時刻")
	_check(board._object_label(track) == TITLE and board._inspector.master.text == TITLE, "帯と見出し")
	_check(not board._inspector.groups.has("drawing") and not board._inspector.groups.has("playback"), "単独の制御")
	var added := board.shot.duplicate(true)
	var rows: Dictionary = board._property_rows
	_check(rows.keys() == ["volume", "pan", "layers"], "実機の保存順 " + str(rows.keys()))
	for prop: String in Board.Cuts.ObjectControl.AUDIO_GROUP_FIELDS:
		var row: Dictionary = rows[prop]
		_check(row.input.is_visible_in_tree() and row.caption.text == Board.Cuts.ObjectControl.AUDIO_GROUP_FIELDS[prop][0], "項目 " + prop)
	_check(rows.volume.input._display_number() == "100.00" and rows.pan.input._display_number() == "0.00" and rows.layers.input._display_number() == "0", "既定値")
	_check(rows.volume.input.max_value == 1000.0 and rows.pan.input.min_value == -100.0 and rows.pan.input.max_value == 100.0, "音量と左右の範囲")
	_check(not Board.Cuts.channels_for(track).has("layers"), "段数は固定")
	var line := board._timeline
	var ranges := Board.Timeline.ControlRanges.collect(line, board.shot.tracks, Vector2i(0,6))
	_check(ranges.size() == 1 and ranges[0].position.y == 2 and ranges[0].size.y == 4, "全下段")
	rows.volume.input.value = 75.25
	await _settle()
	board._property_rows.pan.input.value = -20.5
	await _settle()
	board._property_rows.layers.input.value = 2
	await _settle()
	var saved := board.shot.duplicate(true)
	_check(board._current().properties == {"volume":75.25, "pan":-20.5, "layers":2.0}, "3項目の編集 " + str(board._current().properties))
	_check(Board.Cuts.validate(board.shot).is_empty() and Board.Cuts.sample(board.shot,1.1).audio.is_empty(), "音声ファイル扱いしない")
	ranges = Board.Timeline.ControlRanges.collect(line, board.shot.tracks, Vector2i(0,6))
	_check(ranges.size() == 1 and ranges[0].size.y == 2, "指定した下2段")
	var path := OS.get_environment("VAHREN_BAND_CAPTURE")
	if not path.is_empty() and extent.x == 1920:
		_check(root.get_texture().get_image().save_png(path) == OK, "帯と右欄を撮影")
	board._inspector.groups.object.button.pressed.emit()
	await _settle()
	_check(not board._property_rows.volume.input.is_visible_in_tree(), "折りたたみ")
	board._inspector.groups.object.button.pressed.emit()
	await _settle()
	_check(board._property_rows.layers.input.is_visible_in_tree(), "再展開")
	for i in 3:
		_check(board.undo_edit(), "設定取消")
	_check(board.shot == added and board.undo_edit() and board.shot == empty, "追加取消")
	for i in 4:
		_check(board.redo_edit(), "やり直し")
	_check(board.shot == saved, "全復元")
	# 実機が保存した範囲外の値も数値入力で受け付け、再同期後の横棒は通常幅に戻す。
	for count: float in [-150.0, 999999.0]:
		board._property_rows.layers.input.value = count
		await _settle()
		_check(board._current().properties.layers == count and Board.Cuts.validate(board.shot).is_empty(), "対象段数 " + str(count))
		board._property_rows.layers.input.set_value_no_signal(0.0)
		board._sync_property_rows()
		var slider: Control = board._property_rows.layers.input
		_check(slider.value == count and slider.min_value == minf(count, 0.0) and slider.max_value == maxf(count, 1000.0), "横棒の再同期")
