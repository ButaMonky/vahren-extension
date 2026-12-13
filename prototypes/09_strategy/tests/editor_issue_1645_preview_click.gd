extends "res://tests/editor_issue_1645_ruler_menu.gd"


func _space(line: Control, ctrl := false) -> void:
	line.grab_focus()
	var event := InputEventKey.new()
	event.keycode = KEY_SPACE
	event.pressed = true
	event.ctrl_pressed = ctrl
	root.push_input(event, true)


func _click_playing(line: Control, y: float) -> void:
	for down in [true,false]:
		var click := InputEventMouseButton.new()
		click.position = Vector2(line.pixel(3.505),line._scroll_y() + y)
		click.button_index = MOUSE_BUTTON_LEFT
		click.pressed = down
		line._gui_input(click)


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
		board.edit_shot({"duration": 40.0, "layer_order": "free", "tracks": [
			{"id": "a", "kind": "text", "layer": 1, "start": 1.0, "end": 5.0, "properties": {"text": "霧の渡し場"}},
			{"id": "b", "kind": "text", "layer": 21, "start": 3.0, "end": 8.0, "properties": {"text": "灯り"}}]})
		await _settle()
		var line := board._timeline
		line.set_scale_level(20)
		board.seek(1.0)
		var history: int = board.get_edit_history().position
		var top := board.find_child("StoryMainMenu",true,false)
		var before := board.shot.duplicate(true)
		var labels := ["停止","一時停止","クリックした位置へ移動"]
		for mode in labels.size():
			var menu := await _ruler(board)
			var options := _sub(menu, "オプション")
			var choices := _sub(options, "プレビュー再生をクリックで停止")
			_check(choices.item_count == 3 and choices.is_item_checked(maxi(0,mode-1)), "前回の選択を表示")
			var parent := _index(options,"プレビュー再生をクリックで停止")
			_check(options.is_item_checked(parent), "有効なときは親もチェック")
			if mode > 0:
				_choose(choices, labels[mode])
				menu.hide()
				await _settle()
				menu = await _ruler(board)
				options = _sub(menu, "オプション")
				choices = _sub(options, "プレビュー再生をクリックで停止")
			_choose(choices, labels[mode])
			menu.hide()
			await _settle()
			menu = await _ruler(board)
			options = _sub(menu, "オプション")
			choices = _sub(options, "プレビュー再生をクリックで停止")
			_check(not options.is_item_checked(parent), "再選択で親のチェックを解除")
			for item in choices.item_count:
				_check(not choices.is_item_checked(item), "解除時は全候補が未選択")
			if mode == 1:
				menu.set_focused_item(_index(menu,"オプション"))
				options.position = Vector2i(300,90)
				options.popup()
				options.set_focused_item(_index(options,"プレビュー再生をクリックで停止"))
				choices.position = Vector2i(720,120)
				choices.popup()
				await _settle()
				if path:
					root.get_texture().get_image().save_png(path if extent.x == 1920 else path.get_basename() + "-small.png")
				choices.hide()
				options.hide()
			menu.hide()
			await _settle()
			board.seek(1.0)
			board._toggle()
			board._process(0.5)
			_click_playing(line,8.0)
			_check(board._playing and is_equal_approx(board.time,3.505), "解除中は目盛りの通常操作 %f %s" % [board.time, board._playing])
			board.pause()
			menu = await _ruler(board)
			options = _sub(menu, "オプション")
			choices = _sub(options, "プレビュー再生をクリックで停止")
			_choose(choices, labels[mode])
			menu.hide()
			await _settle()
			for y in [8.0, line.HEADER + line.row_height * 0.5, line.HEADER + line.row_height * 1.5]:
				board.seek(1.0)
				board._toggle()
				board._process(0.5)
				_click_playing(line,y)
				_check(not board._playing and is_equal_approx(board.time,[1.0,1.5,3.5][mode]), "再生クリック " + labels[mode])
				_check(line._band_id.is_empty() and not line.dragging and board.shot == before,"帯と目盛りを操作しない")
		board.seek(2.0)
		top.actions["プレビュー再生・停止"].call()
		board._process(0.5)
		top.actions["プレビュー再生・一時停止"].call()
		_check(not board._playing and board.time == 2.5,"一時停止位置を維持")
		top.actions["プレビュー再生・一時停止"].call()
		board._process(0.25)
		top.actions["プレビュー再生・停止"].call()
		_check(not board._playing and board.time == 2.5,"再開した位置へ戻す")
		_space(line)
		_check(board._playing,"Spaceで開始")
		board._process(0.5)
		_space(line)
		_check(not board._playing and board.time == 2.5,"Spaceは停止")
		_space(line,true)
		board._process(0.5)
		_space(line,true)
		_check(not board._playing and board.time == 3.0,"Ctrl+Spaceは一時停止")
		var stop: Button = board._preview_row.stop
		_check(not stop.disabled, "一時停止後の停止ボタン")
		stop.pressed.emit()
		_check(board.time == 2.5 and stop.disabled, "一時停止後にも開始位置へ戻す")
		board.seek(39.5)
		board._toggle()
		board._process(1.0)
		_check(not board._playing and not stop.disabled, "自然終了後の停止ボタン")
		stop.pressed.emit()
		_check(board.time == 39.5 and stop.disabled, "自然終了から開始位置へ戻す")
		board._toggle()
		board.pause()
		board.seek(1.0)
		_check(stop.disabled, "任意位置への移動後は古い開始位置を使わない")
		_check(board.get_edit_history().position == history,"履歴を増やさない")
		board.free()
	print("再生をクリックで停止 成功 %d 失敗 %d" % [passed,failed])
	quit(int(failed > 0))
