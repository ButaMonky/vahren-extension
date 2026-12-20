extends "res://tests/editor_issue_1645_layer_view_menu.gd"


func _open(board: Control, index: int) -> PopupMenu:
	board._open_band_menu(index)
	await _settle()
	return board.find_child("StoryBandMenu", true, false) as PopupMenu


func _press(menu: PopupMenu, label: String) -> void:
	_choose(menu, label)
	menu.hide()
	await _settle()


func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	root.gui_embed_subwindows = true
	var fit := root.get_node("ScreenFit")
	if root.size_changed.is_connected(fit.fit):
		root.size_changed.disconnect(fit.fit)
	var path := OS.get_environment("VAHREN_BAND_CAPTURE")
	for extent in [Vector2i(1920, 1080), Vector2i(1366, 768)]:
		root.size = extent
		root.content_scale_size = extent
		await _settle()
		var board := Board.new()
		root.add_child(board)
		board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		board.edit_shot({"duration": 10.0, "layer_order": "free", "tracks": [
			{"id": "one", "kind": "text", "layer": 1, "start": 0.0, "end": 3.0, "properties": {"text": "霧の渡し場"}},
			{"id": "two", "kind": "text", "layer": 2, "start": 0.0, "end": 3.0, "properties": {"text": "夜明け"}}]})
		await _settle()
		board._select_band(0, false)
		board.seek(1.0)
		var menu := await _open(board, 1)
		_check(board.selected == 0 and _disabled(menu, "貼り付け") and _disabled(menu, "グループ化"), "開いただけでは選択を変えない")
		_check(_sub(menu, "整列").item_count == 8 and _sub(menu, "オブジェクトにフィルタ効果を追加").item_count == 15, "階層")
		menu.position = Vector2i(170, 54)
		menu.set_focused_item(_index(menu, "オブジェクトにフィルタ効果を追加"))
		var key := InputEventKey.new()
		key.keycode = KEY_RIGHT
		key.pressed = true
		root.push_input(key, true)
		await create_timer(0.35).timeout
		await _settle()
		_check(_sub(menu, "オブジェクトにフィルタ効果を追加").visible, "フィルタ分類を開く")
		if not path.is_empty():
			root.get_texture().get_image().save_png(path if extent.x == 1920 else path.get_basename() + "-small.png")
		await _press(menu, "コピー")
		_check(board._band_clipboard.size() == 1 and board._band_clipboard[0].id == "two", "右クリックした帯をコピー")
		board._select_band(0, true)
		await _press(await _open(board, 1), "グループ化")
		_check(board.shot.tracks[0].has("band_group") and board.shot.tracks[0].band_group == board.shot.tracks[1].band_group, "組にする")
		menu = await _open(board, 0)
		_check(_disabled(menu, "グループ化") and not _disabled(menu, "分割"), "組の再グループ化は無効、途中で分割できる")
		await _press(menu, "グループ解除")
		_check(not board.shot.tracks[1].has("band_group"), "組を解除")
		board._select_band(0, false)
		await _press(await _open(board, 0), "複製")
		_check(board.shot.tracks.size() == 3 and board._current().layer == 3 and board._current().start == 0.0 and board.time == 1.0, "右クリック複製で時刻維持")
		await _press(await _open(board, board.selected), "削除")
		_check(board.shot.tracks.size() == 2, "削除")
		board.seek(1.0)
		await _press(await _open(board, 0), "分割")
		_check(board.shot.tracks.size() == 3 and board.shot.tracks[0].end == 1.0, "再生位置で分割")
		var bounds := Rect2i(root.get_visible_rect())
		var corner := bounds.end - Vector2i(12, 12)
		menu = preload("res://scripts/strategy/cutscene_band_menu.gd").build(board, 0)
		root.add_child(menu)
		menu.popup_hide.connect(menu.queue_free)
		menu.position = corner
		menu.popup()
		await _settle()
		print("下端 ", corner, " ", bounds, " ", menu.position, " ", menu.size)
		_check(menu.position.y >= 0 and bounds.encloses(Rect2i(menu.position, menu.size)), "右下で開いても末尾まで収まる")
		_check(_index(menu, "ウィンドウ配置") < 0 and menu.get_item_text(menu.item_count - 1) == "エイリアスを作成", "帯の末尾に配置を混ぜない")
		menu.set_focused_item(_index(menu, "オブジェクトにフィルタ効果を追加"))
		root.push_input(key, true)
		await create_timer(0.35).timeout
		await _settle()
		var effects := _sub(menu, "オブジェクトにフィルタ効果を追加")
		_check(effects.visible and bounds.encloses(Rect2i(effects.position, effects.size)), "右下でもフィルタ分類を開ける")
		menu.hide()
		await _settle()
		await _press(await _open(board, 0), "オブジェクト名を変更")
		var field := board.find_child("StoryLayerName", true, false) as LineEdit
		field.text = "舟"
		field.text_submitted.emit(field.text)
		await _settle()
		_check(board.shot.tracks[0].name == "舟", "オブジェクト名の変更")
		await _press(await _open(board, 0), "切り取り")
		_check(board.shot.tracks.size() == 2, "切り取り")
		board.seek(5.0)
		await _press(await _open(board, 0), "貼り付け")
		_check(board.shot.tracks.size() == 3 and board._current().start == 5.0 and board._current().name == "舟", "再生位置に貼付")
		board.free()
	print("帯メニュー 成功 %d 失敗 %d" % [passed, failed])
	quit(int(failed > 0))
