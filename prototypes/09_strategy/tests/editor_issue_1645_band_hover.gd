extends "res://tests/editor_issue_1645_drag_paint.gd"


# 実機の上下2本と同じ配置で、通常枠と選択破線の重なりを比較する。
func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(1920, 1080)
	_board = Board.new()
	root.add_child(_board)
	_board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_timeline = _board._timeline
	var tracks := []
	for layer in [2,3]:
		tracks.append({"id":str(layer), "kind":"text", "layer":layer, "name":"画像ファイル",
			"start":50.0/60, "end":130.0/60, "properties":{"text":"灯"}})
	_board.edit_shot({"duration":60.0, "layer_order":"free", "tracks":tracks})
	_board.select_track(0)
	await process_frame
	await process_frame
	_timeline.set_scale_level(18, 0.0)
	_timeline.scroll_to_time(0.0)
	_timeline.show_edge_time = false
	_board.seek(0.0)
	await process_frame
	_board.select_track(-1)
	_board._layer_cursor = 2
	var saved := _board.shot.duplicate(true)
	var path := OS.get_environment("VAHREN_BAND_CAPTURE")
	var clear := await _hover(Vector2(310,81))
	var over := await _hover(Vector2(170,81))
	if path:
		over.save_png(path)
	# undo220.png。中央線、内外の縁、角、隣の段との罫線。
	_row(over,69,[60,91,121,121,121,121,121,121,121,121,121,121,121,121,113,60])
	_row(over,70,[60,121,178,178,178,178,178,178,178,178,172,172,172,172,140,60])
	_row(over,71,[60,121,178,145,113,112,112,112,112,112,103,102,137,172,140,60])
	_row(over,72,[60,121,178,113,48,47,47,47,47,47,33,32,102,172,140,60])
	for x in range(144,228):
		_check(clear.get_pixel(x,96) == over.get_pixel(x,96),"罫線")
	_check(_board.selected == -1 and _board.shot == saved,"乗せても選択しない")
	_board.select_track(0)
	var selected := await _hover(Vector2(170,81))
	if path:
		selected.save_png(path.get_base_dir().path_join("selected.png"))
	# cursor221.png
	_row(selected,69,[60,91,127,127,127,127,121,121,121,127,121,121,121,121,113,60])
	_row(selected,70,[60,121,201,224,224,224,184,178,178,189,179,172,172,185,140,60])
	_check(absi(selected.get_pixel(145,95).r8-127) <= 2 and absi(selected.get_pixel(226,95).r8-151) <= 2,"破線下端の縁")
	var away := await _hover(Vector2(260,81))
	_check(away.get_pixel(151,69) == clear.get_pixel(151,69) and away.get_pixel(148,70).r8 == 224,"離れると破線だけ残る")
	_timeline.scroll_to_time(60.0/60)
	var scrolled := await _hover(Vector2(115,81))
	_check(scrolled.get_pixel(96,74).r8 < 60 and scrolled.get_pixel(165,74).r8 > 150,"左端が隠れた帯")
	_check(scrolled.get_pixel(95,74) == away.get_pixel(95,74),"段名にはみ出さない")
	_board.edit_shot({"duration":60.0,"layer_order":"free","tracks":[
		{"id":"short","layer":2,"start":0.0,"end":1.0/60,"kind":"text","properties":{"text":"灯"}}]})
	await process_frame
	_timeline.set_scale_level(18,0.0)
	_timeline.scroll_to_time(0.0)
	_board.select_track(-1)
	_board.seek(2.0)
	var normal := await _hover(Vector2(250,81))
	var short := await _hover(Vector2(96,81))
	_check(short.get_pixel(95,81) == normal.get_pixel(95,81), "最小幅でも見出しを保つ")
	_check(short.get_pixel(96,81).g8 > 160 and short.get_pixel(97,81).g8 > 160,"最小幅の両端")
	print("帯ホバー 成功 ",_passed," 失敗 ",_failed)
	quit(int(_failed>0))


func _hover(point: Vector2) -> Image:
	var event := InputEventMouseMotion.new()
	event.position = _timeline.get_global_transform_with_canvas() * point
	event.global_position = event.position
	root.push_input(event,true)
	return await _paint()


func _row(frame: Image, y: int, expected: Array) -> void:
	var xs := [144,145,146,147,148,149,150,151,152,153,222,223,224,225,226,227]
	for i in xs.size():
		var value := frame.get_pixel(xs[i],y).r8
		_check(absi(value-expected[i])<=2,str(xs[i],",",y," 実機 ",expected[i]," 描画 ",value))
