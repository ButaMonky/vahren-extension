extends "res://tests/editor_issue_1646_preview_context.gd"


func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	var fit := root.get_node("ScreenFit")
	if root.size_changed.is_connected(fit.fit):
		root.size_changed.disconnect(fit.fit)
	for extent in [Vector2i(1920,1080),Vector2i(1366,768)]:
		root.size = extent
		root.content_scale_size = extent
		await _settle()
		var board := Board.new()
		root.add_child(board)
		board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		board.edit_shot({"duration":5.0,"tracks":[
			{"kind":"text","id":"caption","text":"字幕","start":0.0,"end":5.0}]})
		board.select_track(0)
		await _settle()
		await _transport(board, false)
		board.seek(0.0)
		board._panel_layout._detach("preview")
		await _settle()
		board._preview_row.get_window().size = Vector2i(1078,644)
		await _settle()
		await _transport(board, true)
		board._panel_layout._integrate("preview")
		await _settle()
		board.free()
	print("再生記号 成功 ",passed," 失敗 ",failed)
	quit(int(failed>0))


func _transport(board: Board, separate: bool) -> void:
	var row := board._preview_row
	var win := row.get_window()
	_check(not row.forward.disabled and row.back.disabled,"字幕先頭のセクション移動")
	var frame := win.get_texture().get_image()
	var start := Vector2i(row.play.get_global_rect().position)
	var path := OS.get_environment("VAHREN_BAND_CAPTURE")
	if not path.is_empty() and root.size.x == 1920 and separate:
		frame.get_region(Rect2i(start - Vector2i(0,6),Vector2i(320,40))).save_png(path)
	for key: Button in [row.play,row.stop,row.previous,row.next,row.back,row.forward,row.range_start,row.range_end,row.volume.key,row.lens.key]:
		var rect := Rect2i(key.get_global_rect())
		var pixels := frame.get_region(rect)
		var bright := 0
		for x in range(2,rect.size.x-2):
			for y in range(2,rect.size.y-2):
				if pixels.get_pixel(x,y).r8 > (120 if key.disabled else 185):
					bright += 1
		_check(bright >= 24, key.tooltip_text + " 記号の描画")
		if key.get_draw_mode() == BaseButton.DRAW_NORMAL and not key.flat:
			_check(abs(pixels.get_pixel(1,14).r8-120)<=2 and abs(pixels.get_pixel(0,14).r8-144)<=2,"二段の枠")
	var hover := InputEventMouseMotion.new()
	hover.position = row.next.get_global_rect().get_center()
	win.push_input(hover,true)
	await _settle()
	_check(row.next.get_draw_mode()==BaseButton.DRAW_HOVER,"コマ送りのホバー")
	for down in [true,false]:
		var click := InputEventMouseButton.new()
		click.position = hover.position
		click.button_index = MOUSE_BUTTON_LEFT
		click.pressed = down
		win.push_input(click,true)
		await _settle()
		if down:
			_check(row.next.get_draw_mode() in [BaseButton.DRAW_PRESSED,BaseButton.DRAW_HOVER_PRESSED],"押下")
	_check(board.time>0 and row.previous.disabled==false,"離すとコマ送り")
