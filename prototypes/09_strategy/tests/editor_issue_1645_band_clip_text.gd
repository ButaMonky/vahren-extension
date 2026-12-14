extends "res://tests/editor_issue_1645_drag_paint.gd"


# 長い帯と短い帯で同じ名前を描き、右端まで見える範囲だけが一致することを確かめる。
func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	var fit := root.get_node("ScreenFit")
	if root.size_changed.is_connected(fit.fit):
		root.size_changed.disconnect(fit.fit)
	_board = Board.new()
	root.add_child(_board)
	_board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_timeline = _board._timeline
	var tracks := []
	var widths := [201,81,51,12]
	for i in 4:
		var start := 51
		var width := int(widths[i])
		tracks.append({"id":"a"+str(i), "kind":"text", "name":"画像ファイル", "layer":i+1,
			"start":start/60.0, "end":(start+width)/60.0, "properties":{"text":"灯"}})
		if i > 0:
			tracks.append({"id":"b"+str(i), "kind":"text", "name":"隣", "layer":i+1,
				"start":(start+width)/60.0, "end":5.0, "properties":{"text":"隣"}})
	_board.edit_shot({"duration":60.0, "layer_order":"free", "tracks":tracks})
	_board.seek(0.0)
	_board._select_preview_objects(PackedStringArray(["a0","a1","a2","a3"]), "")
	for extent in [Vector2i(1920,1080), Vector2i(1366,768)]:
		_timeline._view_drag._set_height(_timeline,32,0)
		root.size = extent
		root.content_scale_size = extent
		await process_frame
		await process_frame
		_timeline.set_scale_level(18,0.0)
		_timeline.scroll_to_time(0.0)
		_timeline.follow_band_name = false
		var image := await _paint()
		var path := OS.get_environment("VAHREN_BAND_CAPTURE")
		if not path.is_empty():
			image.save_png(path if extent.x == 1920 else path.get_basename()+"-small.png")
		for i in range(1,4):
			var end := 147 + int(widths[i])
			var matches := true
			var ink := 0
			var overflow := false
			for y in range(43,60):
				for x in range(end-6,end):
					var white := image.get_pixel(x,y).r8 >= 160
					if white:
						ink += 1
					if image.get_pixel(x,y) != image.get_pixel(x,y+32*i):
						matches = false
				for x in range(end,end+4):
					overflow = overflow or image.get_pixel(x,y+32*i).r8 > 80
			_check(ink > 0 and matches, "帯の最後の文字 "+str(end-147))
			_check(not overflow, "隣に漏れない "+str(end-147))
		_timeline.scroll_to_time(66.0/60)
		var fixed := await _paint()
		_timeline.follow_band_name = true
		_timeline.queue_redraw()
		var follow := await _paint()
		_check(fixed.get_region(Rect2i(0,38,94,26)).get_data() == follow.get_region(Rect2i(0,38,94,26)).get_data(), "見出しを保護")
		_check(fixed.get_region(Rect2i(96,38,40,26)).get_data() != follow.get_region(Rect2i(96,38,40,26)).get_data(), "追従で文字が戻る")
		_timeline._view_drag._set_height(_timeline, 24, 0)
		_timeline.scroll_to_time(0.0)
		_board.shot.tracks[0].name = "gyqp髙"
		_board.shot.tracks[1].name = "画像ファイル".repeat(300)
		_board.shot.tracks[5].end = 59.0/60
		_board.shot.tracks[6].start = 59.0/60
		_timeline.queue_redraw()
		var low := await _paint()
		var clean := true
		for x in range(147, 348):
			if low.get_pixel(x, 56).to_html(false) != "909090":
				clean = false
		_check(clean, "低い段でも下の横罫線を保護")
		var partial := 0
		for y in range(110,128):
			for x in range(151,155):
				if low.get_pixel(x,y).r8 > 160:
					partial += 1
		_check(partial > 0, "8pxの帯にも最初の文字が見える")
		_check(low.get_pixel(228,72).r8 < 80, "長い字幕も隣に漏れない")
		_board.shot.tracks[0].name = "画像ファイル"
		_board.shot.tracks[1].name = "画像ファイル"
		_board.shot.tracks[5].end = 63.0/60
		_board.shot.tracks[6].start = 63.0/60
	print("帯名の端 成功 ", _passed, " 失敗 ", _failed)
	quit(int(_failed > 0))
