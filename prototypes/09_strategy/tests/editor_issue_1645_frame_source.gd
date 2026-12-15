extends "res://tests/editor_issue_1645_layer_view_menu.gd"

const BUFFER := "フレームバッファ"
const PREVIOUS := "直前オブジェクト"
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
	print("フレームバッファと直前オブジェクト 成功 ",passed," 失敗 ",failed)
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
	var index := _index(media, title)
	var enabled := media.visible and index >= 0 and not media.is_item_disabled(index)
	_check(enabled, title + "を選択できる")
	if not enabled:
		menu.hide()
		return
	media.set_focused_item(index)
	_menu_key(KEY_ENTER)
	await _settle()


func _option(suffix: String) -> BaseButton:
	return board._fields.find_child("StoryFrame" + suffix,true,false) as BaseButton


func _check_source(title: String, layer: int, expected: Dictionary) -> bool:
	var item := board._current()
	var correct: bool = item.get("kind") == Board.Cuts.FRAME_CLIP and item.get("frame_source") == expected
	_check(correct, title + "の種類と設定")
	if not correct:
		return false
	_check(item.layer == layer and is_equal_approx(item.start,1.0) and item.end > item.start, title + "の段と時刻")
	_check(board.track_title(item) == title, title + "の帯名")
	_check(board._inspector.master.text.contains("標準描画") and board._property_rows.has("x") and board._property_rows.has("y"), title + "の標準描画")
	_check(Board.Cuts.validate(board.shot).is_empty(), title + "の作品検査")
	return true


func _exercise(extent: Vector2i) -> void:
	board.edit_shot({"duration":8.0, "layer_order":"free", "tracks":[]})
	await _settle()
	var empty := board.shot.duplicate(true)
	await _add_source(2, BUFFER)
	if not _check_source(BUFFER,2,{"type":"frame_buffer","keep_alpha":true,"clear_buffer":false}):
		return
	var buffer_id: String = board._current().id
	var added := board.shot.duplicate(true)
	var keep := _option("KeepAlpha")
	var clear := _option("ClearBuffer")
	_check(keep != null and clear != null, "バッファの2項目")
	if keep == null or clear == null:
		return
	_check(keep.text == "アルファチャンネルを維持" and keep.button_pressed and not keep.disabled, "アルファ維持の初期表示")
	_check(clear.text == "フレームバッファをクリア" and not clear.button_pressed and not clear.disabled, "クリアの初期表示")
	keep.button_pressed = false
	await _settle()
	var changed := board.shot.duplicate(true)
	_check(board._current().frame_source == {"type":"frame_buffer","keep_alpha":false,"clear_buffer":false}, "アルファ維持だけ解除")
	_option("ClearBuffer").button_pressed = true
	await _settle()
	var both := board.shot.duplicate(true)
	var settings := {"type":"frame_buffer","keep_alpha":false,"clear_buffer":true}
	_check(board._current().frame_source == settings, "クリアを有効にする")
	await _add_source(3, PREVIOUS)
	if not _check_source(PREVIOUS,3,{"type":"previous_object"}):
		return
	_check(board.shot.tracks.size() == 2 and board._current().id != buffer_id, "別の帯を追加")
	_check(_option("KeepAlpha") == null and _option("ClearBuffer") == null, "直前オブジェクトにバッファのチェックを出さない")
	var pair := board.shot.duplicate(true)
	var index := Board.KeyTools.track_index(board.shot,buffer_id)
	_check(index >= 0, "追加前の帯が残る")
	if index < 0:
		return
	board.select_track(index)
	board.seek(1.1)
	await _settle()
	_check_source(BUFFER,2,settings)
	keep = _option("KeepAlpha")
	clear = _option("ClearBuffer")
	_check(keep != null and clear != null and not keep.button_pressed and clear.button_pressed, "再選択で設定欄を復元")
	var path := OS.get_environment("VAHREN_BAND_CAPTURE")
	if not path.is_empty() and extent.x == 1920:
		_check(root.get_texture().get_image().save_png(path) == OK, "2本の帯とバッファの設定を撮影")
	_check(board.undo_edit() and board.shot == both, "直前オブジェクトだけ取り消す")
	_check(board.undo_edit() and board.shot == changed, "クリアの取消")
	_check(board.undo_edit() and board.shot == added, "アルファ維持の取消")
	_check(board.undo_edit() and board.shot == empty, "バッファ追加の取消")
	for expected in [added,changed,both,pair]:
		_check(board.redo_edit() and board.shot == expected, "一操作ずつやり直す")
	_check(Board.Cuts.validate(board.shot).is_empty(), "やり直し後の作品検査")
