extends "res://tests/editor_issue_1645_mark_menu.gd"


func _run() -> void:
	root.gui_embed_subwindows = true
	root.mode = Window.MODE_WINDOWED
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
		board.edit_shot({"duration": 3.6, "layer_order": "free", "tracks": [
			{"id": "a", "kind": "text", "layer": 2, "start": 0.0, "end": 3.6, "properties": {"text": "霧の渡し場"}}]})
		await _settle()
		var line := board._timeline
		line.set_scale_level(18, 0.0)
		board.seek(0.5)
		var menu := await _mark_menu(board, 9.4)
		_choose(menu, "フレームをマーク")
		menu.hide()
		await _settle()
		var dialog := root.find_child("StoryMarkDialog", true, false) as Window
		dialog.memo.text = "ここまで伸ばす"
		dialog.memo.text_submitted.emit(dialog.memo.text)
		await _settle()
		_check(board.shot.duration == 3.6 and board.time == 0.5, "メモだけで尺や現在位置を変えない")
		_check(is_equal_approx(board._markers()[0].time, 9.4) and board._marker_kind.disabled, "外の目盛りに置く")
		_check(preload("res://scripts/strategy/cutscene_sample.gd")._marker_problem(board._markers(), 3.6).is_empty(), "編集メモは範囲外で有効")
		_check(board.undo_edit() and board._markers().is_empty() and board.redo_edit(), "追加の取消とやり直し")
		await _settle()
		await _drag(line, 9.4, 0)
		_check(is_equal_approx(board._markers()[0].time, 9.4), "クリックでもメモ位置を維持")
		menu = await _mark_menu(board, 9.4)
		_check(menu.get_item_text(0) == "マークのメモを変更", "外でも専用メニュー")
		menu.hide()
		await _drag(line, 7.0, 0)
		_check(is_equal_approx(board.time, 3.6 - 1.0 / line.FPS) and board._adjacent_marker(1) == -1, "最終コマで止まる")
		await _settle()
		var picture := root.get_texture().get_image()
		var point := Vector2i(line.global_position + Vector2(line.pixel(5.1), line.HEADER + line.row_height * 0.5))
		_check(picture.get_pixelv(point).to_html(false) == "343434", "終端より先の背景")
		if path:
			picture.save_png(path if extent.x == 1920 else path.get_basename() + "-small.png")
		_check(picture.get_pixelv(point + Vector2i(0, int(line.row_height))).to_html(false) == "3c4054", "選択段は暗くしない")
		board._add_marker_at(1.0, "通常")
		await _drag(line, 9.4, 30)
		_check(is_equal_approx(line.pixel(board._markers()[0].time) - line.pixel(9.4), 30.0), "後から通常マークを追加しても場面外で移動")
		_check(board.shot.duration == 3.6 and board._markers()[1].time == 1.0, "通常マークと尺を維持")
		board.free()
	print("終端の外の目盛り 成功 %d 失敗 %d" % [passed, failed])
	quit(int(failed > 0))
