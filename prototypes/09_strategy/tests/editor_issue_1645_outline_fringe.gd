extends "res://tests/editor_issue_1645_drag_paint.gd"


func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(1920, 1080)
	_board = Board.new()
	root.add_child(_board)
	_board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_timeline = _board._timeline
	await _setup_case()
	_click(_point(1,62.0/60))
	var c := _point(1,262.0/60)
	_button(c,true,false)
	_motion(c+Vector2(12,0),false)
	_button(c+Vector2(12,0),false,false)
	var frame := await _paint()
	var path := OS.get_environment("VAHREN_BAND_CAPTURE")
	if path:
		frame.save_png(path)
	# 実機 after.png の外側仕切り1pxを除いた座標。
	_samples(frame,Vector2i(496,37),Vector2i.RIGHT,[70,70,70,70,60,60,60,70,70,70,70,60,60,60])
	_samples(frame,Vector2i(496,38),Vector2i.RIGHT,[224,224,224,224,69,47,46,91,224,224,224,101])
	_samples(frame,Vector2i(497,39),Vector2i.RIGHT,[81,69,69,58,47,46,46,68,68,67,56,45])
	_samples(frame,Vector2i(495,38),Vector2i.DOWN,[70,70,70,60,60,60,60,70,70,70,60,60,60,60,70])
	_samples(frame,Vector2i(556,38),Vector2i.DOWN,[104,104,104,87,87,87,96,104,104,104,87,87,87])
	_samples(frame,Vector2i(497,62),Vector2i.RIGHT,[59,47,58,58,58,46,46,46,46,56,56,56])
	_samples(frame,Vector2i(496,64),Vector2i.RIGHT,[144,144,144,144,144,144])
	var tracks := []
	for i in 3:
		tracks.append({"id":str(i),"kind":"text","layer":1,"start":(40+i*60)/60.0,
			"end":(100+i*60)/60.0,"properties":{"text":"灯"}})
	var previous: Image
	for order in 2:
		_board.edit_shot({"duration":10.0,"layer_order":"free","tracks":tracks.duplicate(true)})
		await process_frame
		_timeline.set_scale_level(18,0.0)
		_timeline.scroll_to_time(0)
		_board._select_preview_objects(PackedStringArray(),"1")
		_board.seek(0.0)
		_motion(Vector2(30,15),false)
		var adjacent := await _paint()
		for x in [195,256]:
			_check(absi(adjacent.get_pixel(x,39).r8 - (44 if x == 195 else 70)) <= 2, "隣の帯の終色・始色に縁を重ねる")
			if order:
				for y in range(38,64):
					_check(adjacent.get_pixel(x,y) == previous.get_pixel(x,y),"隣接帯の並び順")
		previous = adjacent
		tracks.reverse()
	print("選択枠の縁 成功 ",_passed," 失敗 ",_failed)
	quit(int(_failed>0))


func _samples(frame: Image, start: Vector2i, step: Vector2i, expected: Array) -> void:
	for i in expected.size():
		var point := start + step*i
		var actual := frame.get_pixelv(point).r8
		_check(absi(actual-expected[i])<=2, str(point," 実測 ",expected[i]," 描画 ",actual))
