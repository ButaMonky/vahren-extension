extends "res://tests/editor_issue_1645_interval_length.gd"


func _open_length(board: Control) -> Window:
	board._open_band_menu(0)
	await _settle()
	await _use(board.find_child("StoryBandMenu", true, false), "長さを変更")
	return root.find_child("StoryLengthDialog", true, false)


func _set_count(dialog: Window, count: String) -> void:
	dialog.frames.text = count
	dialog.frames.text_changed.emit(count)


func _apply(dialog: Window) -> void:
	dialog.ok.pressed.emit()
	await _settle()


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
		var model := {"duration":115.0/60, "layer_order":"free", "tracks":[
			{"id":"a", "kind":"text", "layer":1, "start":34.0/60, "end":115.0/60, "properties":{"text":"渡し舟"}}]}
		board.edit_shot(model.duplicate(true))
		board.select_track(0)
		board.seek(100.0/60)
		await _settle()
		var before := board.shot.duplicate(true)
		var dialog := await _open_length(board)
		_check(dialog.frames.text == "81" and dialog.size == Vector2i(407,105), "実機と同じ窓・初期コマ数")
		_check(dialog.seconds.get_rect() == Rect2(95,12,300,21) and dialog.frames.get_rect() == Rect2(95,39,300,21) and dialog.ok.get_rect() == Rect2(311,72,84,21), "秒、コマ、OKの配置")
		_set_count(dialog,"0")
		await _settle()
		_check(dialog.seconds.text == "0" and not dialog.ok.disabled and board.shot == before, "0入力で確定可能、まだ適用しない")
		if path:
			root.get_texture().get_image().save_png(path if extent.x == 1920 else path.get_basename()+"-small.png")
		await _apply(dialog)
		_check(is_equal_approx(board._current().start,34.0/60) and is_equal_approx(board._current().end,35.0/60), "開始位置を維持して1コマ")
		_check(is_equal_approx(board.shot.duration,35.0/60) and is_equal_approx(board.time,34.0/60) and board._status.left.ends_with("35 / 35"), "場面の終端と再生線")
		_check(board.undo_edit() and board.shot == before and is_equal_approx(board.time,100.0/60), "時刻も一括で戻す")
		_check(board.redo_edit() and is_equal_approx(board.shot.duration,35.0/60), "やり直し")
		await _settle()
		dialog = await _open_length(board)
		_check(dialog.frames.text == "1" and dialog.seconds.text == "0.016667", "再表示は1コマ")
		_set_count(dialog,"120")
		await _apply(dialog)
		_check(is_equal_approx(board.shot.duration,154.0/60) and board._current().end == board.shot.duration, "元の場面を超えて延長")
		dialog = await _open_length(board)
		_set_count(dialog,"-2")
		_check(dialog.seconds.text == "-0.033333", "負の入力も連動")
		await _apply(dialog)
		_check(not is_instance_valid(dialog) and is_equal_approx(board.shot.duration,154.0/60), "負の確定は変更なし")
		dialog = await _open_length(board)
		dialog.seconds.text = "0.029"
		dialog.seconds.text_changed.emit("0.029")
		_check(dialog.frames.text == "1", "秒の端数を切り捨て")
		await _apply(dialog)
		_check(is_equal_approx(board.shot.duration,35.0/60), "秒から1コマへ")
		var crowded := model.duplicate(true)
		crowded.duration = 151.0/60
		crowded.tracks.append({"id":"b","kind":"text","layer":1,"start":130.0/60,"end":151.0/60,"properties":{"text":"対岸"}})
		board.edit_shot(crowded)
		board.select_track(0)
		await _settle()
		dialog = await _open_length(board)
		_set_count(dialog,"120")
		await _apply(dialog)
		_check(board._current().end == board.shot.tracks[1].start and is_equal_approx(board.shot.duration,151.0/60), "後続の直前で止める")
		var marked := model.duplicate(true)
		marked.markers = [{"time":1.5,"name":"到着"}]
		board.edit_shot(marked.duplicate(true))
		board.select_track(0)
		await _settle()
		dialog = await _open_length(board)
		_set_count(dialog,"0")
		await _apply(dialog)
		_check(board.shot.markers == marked.markers and board.shot.duration == 1.5 and board.Cuts.validate(board.shot).is_empty(), "目印まで残す")
		var padded := model.duplicate(true)
		padded.duration = 5.0
		board.edit_shot(padded)
		board.select_track(0)
		await _settle()
		dialog = await _open_length(board)
		_set_count(dialog,"0")
		await _apply(dialog)
		_check(board.shot.duration == 5.0 and is_equal_approx(board._current().end,35.0/60), "明示した余白は維持")
		var keyed := model.duplicate(true)
		keyed.tracks[0].keys = {"x":[[0.5,300.0]]}
		board.edit_shot(keyed.duplicate(true))
		board.select_track(0)
		await _settle()
		dialog = await _open_length(board)
		_set_count(dialog,"0")
		await _apply(dialog)
		_check(board._current().keys == keyed.tracks[0].keys and is_equal_approx(board._current().end,34.0/60 + 0.5) and board.Cuts.validate(board.shot).is_empty(), "既存の最終キーを残す")
		board.free()
	print("単独帯の長さ 成功 %d 失敗 %d" % [passed,failed])
	quit(int(failed > 0))
