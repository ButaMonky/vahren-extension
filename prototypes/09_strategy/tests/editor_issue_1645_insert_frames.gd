extends "res://tests/editor_issue_1645_object_length.gd"


func _insert(board: Control, at := 1.25) -> Window:
	board._open_add_menu(2, at)
	await _settle()
	await _use(board.find_child("StoryAddObjectMenu", true, false), "空のフレームを挿入")
	return root.find_child("StoryInsertFrames", true, false)


func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	root.gui_embed_subwindows = true
	var fit := root.get_node("ScreenFit")
	if root.size_changed.is_connected(fit.fit):
		root.size_changed.disconnect(fit.fit)
	var path := OS.get_environment("VAHREN_BAND_CAPTURE")
	for extent in [Vector2i(1920,1080),Vector2i(1366,768)]:
		root.size = extent
		root.content_scale_size = extent
		await _settle()
		var board := Board.new()
		root.add_child(board)
		board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		var model := {"duration":2.7, "layer_order":"free", "tracks":[
			{"id":"a","kind":"text","layer":1,"start":0.0,"end":2.7,"properties":{"text":"渡し舟"}}]}
		board.edit_shot(model.duplicate(true))
		board.seek(0.0)
		await _settle()
		var before := board.shot.duplicate(true)
		var dialog := await _insert(board)
		_check(dialog.visible and dialog.exclusive and not dialog.stretch.button_pressed, "モーダルと初期OFF")
		_set_count(dialog, "60")
		_check(dialog.seconds.text == "1", "60コマから1秒")
		await _apply(dialog)
		_check(board.shot == before and board.time == 0.0, "伸長なしなら変化なし")
		dialog = await _insert(board)
		dialog.seconds.text = "1"
		dialog.seconds.text_changed.emit("1")
		dialog.stretch.button_pressed = true
		await _settle()
		_check(dialog.frames.text == "60", "1秒から60コマ")
		if path:
			root.get_texture().get_image().save_png(path if extent.x == 1920 else path.get_basename() + "-small.png")
		await _apply(dialog)
		_check(board.shot.duration == 3.7 and board.shot.tracks[0].end == 3.7 and board.time == 0.0, "別段の帯だけ伸長し現在コマを保持")
		_check(board.undo_edit() and board.shot == before and board.redo_edit() and board.shot.duration == 3.7, "伸長の取消とやり直し")
		model.tracks[0].midpoints = [0.5,1.25,2.0]
		model.tracks[0].keys = {"x":[[0.5,50.0],[2.0,100.0]]}
		model.tracks.append({"id":"b","kind":"text","layer":3,"start":1.25,"end":3.0,"properties":{"text":"岸辺"}})
		model.duration = 3.0
		board.edit_shot(model.duplicate(true))
		await _settle()
		before = board.shot.duplicate(true)
		dialog = await _insert(board)
		_set_count(dialog, "30")
		dialog.stretch.button_pressed = true
		await _apply(dialog)
		var tracks: Array = board.shot.tracks
		_check(tracks[0].midpoints == [0.5,1.75,2.5] and tracks[0].keys.x[1][0] == 2.5, "基準以降の中間点とキー")
		_check(tracks[1].start == 1.75 and tracks[1].end == 3.5 and board.shot.duration == 3.5, "基準から始まる帯を移動")
		_check(board.undo_edit() and board.shot == before, "全段を一度で戻す")
		dialog = await _insert(board)
		_set_count(dialog, "30")
		await _apply(dialog)
		_check(board.shot.tracks[0] == before.tracks[0] and board.shot.tracks[1].start == 1.75, "OFFでも後続は移動")
		model.tracks.resize(1)
		model.tracks[0].erase("midpoints")
		model.tracks[0].end = 0.2
		model.tracks[0].keys = {"x":[[0.2,100.0]]}
		model.duration = 0.2
		for stretch in [false, true]:
			board.edit_shot(model.duplicate(true))
			await _settle()
			dialog = await _insert(board, 0.1 if stretch else 0.0)
			_set_count(dialog, "6")
			dialog.stretch.button_pressed = stretch
			await _apply(dialog)
			_check(board.shot.duration == 0.3 and board.Cuts.validate(board.shot).is_empty(), "最終キーとコマ境界を両立")
		# 分割するとキー未設定の字幕にも元の開始が曲線の起点として記録される。
		for first: int in [9, 18]:
			board.edit_shot({"duration":3.0, "layer_order":"free", "tracks":[
				{"id":"a","kind":"text","layer":1,"start":first / 60.0,"end":3.0,"properties":{"text":"橋"}}]})
			board.select_track(0)
			board.seek(1.0)
			await _settle()
			board._split_current_track()
			await _settle()
			before = board.shot.duplicate(true)
			_check(before.tracks.size() == 2 and board.Cuts.validate(before).is_empty(), "挿入前の分割が有効")
			dialog = await _insert(board, 0.0)
			_set_count(dialog, str(first * 2))
			await _apply(dialog)
			var moved := board.shot.duplicate(true)
			var expected := first * 3 / 60.0
			var rejected := is_instance_valid(dialog) and dialog.visible
			_check(not rejected and moved.tracks[0].start == expected and moved.tracks[0].key_start == expected,
				"分割後の左片は開始と起点が同じコマに移動")
			_check(moved.tracks[1].start == 1.0 + first * 2 / 60.0 and is_equal_approx(moved.tracks[1].key_start, expected)
				and board.Cuts.validate(moved).is_empty(), "右片の起点は右片の開始より前を保つ")
			if rejected:
				dialog.close_requested.emit()
				await _settle()
			_check(not rejected and board.undo_edit() and board.shot == before and board.redo_edit() and board.shot == moved,
				"分割後の挿入を一度で取消・再実行")
		board.free()
	print("空のフレームを挿入 成功 %d 失敗 %d" % [passed, failed])
	quit(int(failed > 0))
