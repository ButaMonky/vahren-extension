extends "res://tests/editor_issue_1645_heading_hover.gd"


# 半透明の重ね描きでの各色1階調の差を許す。
func _gray(frame: Image, x: int, y: int, expected: int) -> bool:
	var ink := frame.get_pixel(x, y)
	if absi(ink.r8 - expected) > 1 or ink.r8 != ink.g8 or ink.r8 != ink.b8:
		print(x, " ", y, " ", ink.to_html(false), " expected ", expected)
		return false
	return true


# 同じコマ幅の実機の色を、制御の下と範囲外で比較する。
func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	var fit := root.get_node("ScreenFit")
	if root.size_changed.is_connected(fit.fit):
		root.size_changed.disconnect(fit.fit)
	root.add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	board.edit_shot({"duration":40.0,"layer_order":"free","tracks":[
		{"id":"time","kind":"time_control_object","layer":1,"start":27.0/60,"end":616.0/60,"properties":{"layers":0.0}},
		{"id":"group","kind":"group_control","layer":2,"start":167.0/60,"end":454.0/60,"properties":{"layers":1.0}},
		{"id":"camera","kind":"camera_control","layer":2,"start":510.0/60,"end":671.0/60,"properties":{"layers":1.0}},
		{"id":"text","kind":"text","layer":4,"start":5.0,"end":6.0,"properties":{"text":"字幕"}},
		{"id":"last","kind":"text","layer":24,"start":20.0,"end":21.0,"properties":{"text":"遠景"}}]})
	line = board._timeline
	board.select_track(0)
	var before := board.shot.duplicate(true)
	for extent in [Vector2i(1920,1080),Vector2i(1366,768)]:
		root.size = extent
		root.content_scale_size = extent
		board._timeline_scroll.scroll_vertical = 0
		await _settle()
		line.set_scale_level(18,0.0)
		line.scroll_to_time(0.0)
		await _settle()
		var y := int(line.HEADER + 16)
		var frame := await _point(50,12)
		_check(_gray(frame,120,y+64,64) and _gray(frame,125,y+64,75),"範囲が始まる位置")
		_check(_gray(frame,123,y+64,104) and _gray(frame,124,y+64,104),"2pxの左枠")
		_check(_gray(frame,300,y+64,83) and _gray(frame,300,y+96,75),"重なりと対象段数")
		_check(_gray(frame,549,y+64,106) and _gray(frame,550,y+64,75),"右端と次のコマ")
		_check(_gray(frame,300,y+47,144),"段の罫線")
		_check(frame.get_pixel(305,y+32).g > 0.55 and frame.get_pixel(305,y+32).r < 0.25,"グループ制御の帯")
		_check(frame.get_pixel(440,y+96).b > 0.7,"字幕の帯は染めない")
		var over := await _point(50,y+64)
		_check(_gray(over,120,y+64,88) and _gray(over,170,y+64,93) and _gray(over,300,y+64,97),"段名ホバーと重なり")
		var path := OS.get_environment("VAHREN_BAND_CAPTURE")
		if not path.is_empty() and extent.x==1920:
			over.save_png(path)
		line.scroll_to_time(1.0)
		var moved := await _point(50,12)
		_check(_gray(moved,100,y+64,75) and _gray(moved,203,y+64,106),"左が見切れた範囲と次の左端")
		board._timeline_scroll.scroll_vertical = 160
		await _settle()
		var below := root.get_texture().get_image()
		var origin := Vector2i(line.global_position)
		_check(board._timeline_scroll.scroll_vertical==160 and _gray(below,origin.x+150,origin.y+y+160,75),"画面上に隠れた制御帯")
		_check(board.shot==before and board.selected==0,"作品と選択は維持")
	board.edit_shot({"duration":12.0,"layer_order":"free","tracks":[
		{"id":"g","kind":"group_control","layer":1,"start":2.0,"end":8.0,"midpoints":[2.0,4.0],"properties":{"layers":0.0}}]})
	board.select_track(0)
	await _settle()
	line.set_scale_level(18,0.0)
	line.scroll_to_time(0.0)
	await _settle()
	var press := InputEventMouseButton.new()
	press.position = line.global_position + Vector2(line.pixel(4.0)-3,line.HEADER+20)
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = true
	press.shift_pressed = true
	root.push_input(press,true)
	var move := InputEventMouseMotion.new()
	move.position = press.position + Vector2(60,0)
	move.button_mask = MOUSE_BUTTON_MASK_LEFT
	move.shift_pressed = true
	root.push_input(move,true)
	await _settle()
	var screen := root.get_texture().get_image()
	var pos := Vector2i(line.global_position)
	_check(_gray(screen,pos.x+240,pos.y+81,64) and _gray(screen,pos.x+300,pos.y+81,75),"中間点連動中の始端に追従")
	press.pressed = false
	press.position = move.position
	root.push_input(press,true)
	_check(board._current().start==3.0,"制御帯の始端を確定")
	print("制御範囲 成功 ",passed," 失敗 ",failed)
	quit(1 if failed else 0)
