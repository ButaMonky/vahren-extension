extends "res://tests/editor_issue_1646_preview_context.gd"

const ITEMS := ["再生", "一時停止", "停止", "繰り返し", "再生バッファの最大まで取得して再生",
	"再生速度", "指定時間に移動", "フレーム範囲選択を解除", "フレーム範囲選択を再生範囲にする"]


func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	var fit := root.get_node("ScreenFit")
	if root.size_changed.is_connected(fit.fit):
		root.size_changed.disconnect(fit.fit)
	for extent in [Vector2i(1920,1080), Vector2i(1366,768)]:
		root.size = extent
		root.content_scale_size = extent
		await _settle()
		var board := Board.new()
		root.add_child(board)
		board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		for separate in [false, true]:
			board.edit_shot({"duration":8.0, "tracks":[]})
			board.seek(4.0)
			if separate:
				board._panel_layout._detach("preview")
				await _settle()
				board._preview_row.get_window().size = Vector2i(1100,700)
			board._set_preview_percent(50)
			await _settle()
			print(extent, " 別窓 ", separate)
			await _exercise_bar(board)
		board._panel_layout._integrate("preview")
		await _settle()
		board.free()
	print("再生バー 成功 %d 失敗 %d" % [passed,failed])
	quit(int(failed>0))


func _exercise_bar(board: Board) -> void:
	var scrub := board._preview_row.scrub
	var win := scrub.get_window()
	var point := scrub.get_global_rect().get_center()
	var original := board.shot.duplicate(true)
	var history := board.get_edit_history()
	var menu := await _open(win, point)
	var rows := []
	if menu:
		for i in menu.item_count:
			rows.append(menu.get_item_text(i))
	_check(rows == ITEMS, "再生バーの9項目 " + str(rows))
	if rows != ITEMS:
		if menu:
			menu.hide()
		await _settle()
		return
	_check(menu.visible and menu.get_parent().get_window() == win, "操作した窓に表示")
	_check(board.time == 4.0 and not board._playing, "右クリックでシークしない")
	_check(not menu.is_item_disabled(0) and menu.is_item_disabled(1) and menu.is_item_disabled(2), "再生前")
	_check(menu.is_item_disabled(7) and menu.is_item_checked(8), "範囲なし")
	_check(menu.is_item_disabled(3) and menu.is_item_disabled(4) and menu.is_item_disabled(8), "未接続項目を無効化")
	var speed := menu.get_item_submenu_node(5)
	_check(speed.item_count == 7, "倍率の候補")
	var labels := ["×1.0","×1.2","×1.5","×2.0","×3.0","×5.0","×8.0"]
	for i in speed.item_count:
		_check(speed.is_item_disabled(i) and speed.get_item_text(i) == labels[i] and speed.is_item_checked(i) == (i == 0), "速度 " + str(i))
	var path := OS.get_environment("VAHREN_BAND_CAPTURE")
	if not path.is_empty() and root.size.x == 1920 and win != root:
		menu.get_texture().get_image().save_png(path)
	menu.set_focused_item(0)
	for down in [true, false]:
		var key := InputEventKey.new()
		key.keycode = KEY_ENTER
		key.window_id = menu.get_window_id()
		key.pressed = down
		Input.parse_input_event(key)
	await _settle()
	_check(board._playing, "再生を開始")
	menu = await _open(win, point)
	_check(menu.is_item_disabled(0) and not menu.is_item_disabled(1) and not menu.is_item_disabled(2), "再生中")
	_choose(menu, "一時停止")
	menu.hide()
	await _settle()
	_check(not board._playing and board.time > 4.0, "一時停止")
	board._timeline.frame_range.set_endpoint(board._timeline, true)
	menu = await _open(win, point)
	_choose(menu, "フレーム範囲選択を解除")
	menu.hide()
	await _settle()
	_check(board._timeline.frame_range.anchor < 0, "範囲解除")
	menu = await _open(win, point)
	_choose(menu, "停止")
	menu.hide()
	await _settle()
	_check(board.time == 4.0 and not board._playing, "開始位置に戻る")
	menu = await _open(win, point)
	_choose(menu, "指定時間に移動")
	menu.hide()
	await _settle()
	var dialog := root.find_child("StorySeekDialog", true, false) as Window
	_check(dialog != null and dialog.visible, "指定時間の入力窓")
	if dialog:
		dialog.close_requested.emit()
	await _settle()
	_check(board.shot == original and board.get_edit_history() == history, "作品と履歴を維持")
