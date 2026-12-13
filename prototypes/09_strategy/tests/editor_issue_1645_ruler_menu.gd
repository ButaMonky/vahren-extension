extends "res://tests/editor_issue_1645_layer_view_menu.gd"


func _right(control: Control, point: Vector2) -> void:
	for down in [true, false]:
		var event := InputEventMouseButton.new()
		event.position = point
		event.button_index = MOUSE_BUTTON_RIGHT
		event.pressed = down
		control._gui_input(event)
	await _settle()


func _ruler(board: Control) -> PopupMenu:
	var line: Control = board._timeline
	await _right(line, Vector2(line.pixel(2.0), line._scroll_y() + 8))
	return board.find_child("StoryRulerMenu", true, false) as PopupMenu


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
		var menu := await _ruler(board)
		var units := _sub(menu, "目盛りの表示形式")
		_check(units.is_item_checked(0) and not units.is_item_checked(1) and _disabled(menu, "フレーム範囲選択を解除"), "時間単位と未選択")
		_check(_sub(menu, "オプション").item_count == 23 and _index(menu, "ウィンドウ配置") == menu.item_count - 1, "共通の表示設定")
		_choose(units, "フレーム単位")
		menu.hide()
		await _settle()
		_check(line._ruler_label(0.0) == "1" and line._ruler_label(2.0) == "121" and board.time == 1.0, "目盛りだけをフレーム表示へ")
		_check(board.seek_text(line._ruler_label(2.0) + "f") and board.time == 2.0, "目盛りの番号で同じコマに移動")
		board.seek(1.0)
		line.frame_range.set_endpoint(line, true)
		board._timeline_scroll.scroll_vertical = 64
		await _settle()
		menu = await _ruler(board)
		units = _sub(menu, "目盛りの表示形式")
		_check(units.is_item_checked(1) and not units.is_item_checked(0), "縦送り後もフレーム単位")
		menu.position = Vector2i(360, 440)
		menu.set_focused_item(_index(menu, "目盛りの表示形式"))
		var key := InputEventKey.new()
		key.keycode = KEY_RIGHT
		key.pressed = true
		root.push_input(key, true)
		await create_timer(0.35).timeout
		await _settle()
		_check(board._status.left.begins_with("00:00:01.00 / 00:00:40.00") and board._status.left.ends_with("61 / 2400"), "下端の時刻は単位切替の影響を受けない")
		_check(units.visible, "右キーで単位を表示")
		if not path.is_empty():
			root.get_texture().get_image().save_png(path if extent.x == 1920 else path.get_basename() + "-small.png")
		_choose(menu, "フレーム範囲選択を解除")
		menu.hide()
		await _settle()
		_check(line.frame_range.anchor == -1, "範囲解除")
		var scale := board.find_child("StoryTimelineScale", true, false) as Control
		await _right(scale, Vector2(20, 8))
		menu = board.find_child("StoryScaleMenu", true, false)
		_check(menu.get_item_text(0) == "グリッド(BPM)の表示" and _index(menu, "目盛りの表示形式") < 0, "横倍率は共通部分だけ")
		_choose(menu, "音声波形の表示")
		menu.hide()
		await _settle()
		menu = await _ruler(board)
		_check(not menu.is_item_checked(_index(menu, "音声波形の表示")), "波形を共有")
		_choose(_sub(menu, "目盛りの表示形式"), "時間単位")
		menu.hide()
		await _settle()
		_check(line._ruler_label(2.0) == "00:00:02.00" and board.get_edit_history().position == history, "時間単位に戻しても作品履歴なし")
		menu = await _ruler(board)
		_choose(menu, "指定時間に移動")
		menu.hide()
		await _settle()
		var dialog := root.find_child("StorySeekDialog", true, false) as Window
		_check(dialog.visible and dialog.exclusive and dialog.seconds.has_focus(), "移動窓にフォーカス")
		_check(dialog.seconds.text == "1" and dialog.frames.text == "60", "現在位置から0起点")
		dialog.seconds.text = "2"
		dialog.seconds.text_changed.emit("2")
		_check(dialog.frames.text == "120" and board.time == 1.0, "秒からコマへ、確定前は移動しない")
		dialog.seconds.text = "0.029"
		dialog.seconds.text_changed.emit("0.029")
		_check(dialog.frames.text == "1", "秒の端数を切り捨て")
		dialog.frames.text = "90"
		dialog.frames.text_changed.emit("90")
		await _settle()
		_check(dialog.seconds.text == "1.5", "コマから秒へ")
		var img := root.get_texture().get_image()
		if path:
			img.save_png(path.get_basename() + ("-seek.png" if extent.x == 1920 else "-seek-small.png"))
		var origin := Vector2i(line.global_position.round()) + Vector2i(int(line.LABELS) + 200, int(line._scroll_y() + line.HEADER) - 1)
		for step in 10:
			var x := origin.x + step * 10
			var y := origin.y - (16 if step == 0 else 8)
			_check(absf(img.get_pixel(x, y).r - 88.0/255) < 0.01 and absf(img.get_pixel(x, y+1).r - 144.0/255) < 0.01, "主目盛り16px・小目盛り8px %d" % step)
		dialog.ok.pressed.emit()
		await _settle()
		_check(board.time == 1.5 and board.get_edit_history().position == history, "履歴を変えずに移動")
		line.ruler_frames = true
		menu = await _ruler(board)
		_choose(menu, "指定時間に移動")
		menu.hide()
		await _settle()
		dialog = root.find_child("StorySeekDialog", true, false)
		_check(dialog.frames.text == "90" and line._ruler_label(1.5) == "91", "表示番号と入力を区別")
		dialog.frames.text = "60"
		dialog.frames.text_changed.emit("60")
		dialog.frames.text_submitted.emit("60")
		await _settle()
		_check(board.time == 1.0 and not is_instance_valid(dialog), "Enterで確定")
		for n in [-2, 6000, 0]:
			board._focus_seek()
			await _settle()
			dialog = root.find_child("StorySeekDialog", true, false)
			dialog.frames.text = str(n)
			dialog.frames.text_changed.emit(str(n))
			dialog.ok.pressed.emit()
			await _settle()
			var expected := 60 if n < 0 else mini(n, 2399)
			_check(roundi(board.time * line.FPS) == expected and line.pixel(board.time) >= line.LABELS and line.pixel(board.time) < line.size.x, "負数は維持・末尾と先頭に移動 %d" % n)
		board.seek(1.0)
		line.ruler_frames = false
		menu = await _ruler(board)
		_choose(menu, "フレームをマーク")
		menu.hide()
		await _settle()
		root.find_child("StoryMarkDialog", true, false).memo.text_submitted.emit("")
		await _settle()
		_check(board._markers().size() == 1 and board._markers()[0].time == 2.0 and board.time == 1.0, "クリック位置にマーク")
		line.set_scale_level(24)
		line.scroll_to_time(5.0)
		await _right(line, Vector2(line.pixel(6.257), line._scroll_y() + 10))
		menu = board.find_child("StoryRulerMenu", true, false)
		_choose(menu, "フレームをマーク")
		menu.hide()
		await _settle()
		root.find_child("StoryMarkDialog", true, false).memo.text_submitted.emit("")
		await _settle()
		_check(board._markers().size() == 2 and board._markers()[1].time == 6.25, "横送り・倍率変更後も該当コマの開始点")
		board.free()
	print("目盛りメニュー 成功 %d 失敗 %d" % [passed, failed])
	quit(int(failed > 0))
