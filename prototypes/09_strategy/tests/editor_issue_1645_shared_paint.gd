extends "res://tests/editor_issue_1645_drag_paint.gd"


# Layer2 の境界を左右からつかみ、移動中の描画と確定位置を比較する。
func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(1920, 1080)
	_board = Board.new()
	root.add_child(_board)
	_board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_timeline = _board._timeline
	var tracks := []
	for data in [["a",2,50,89], ["b",2,89,130], ["c",3,50,130]]:
		tracks.append({"id":data[0], "kind":"text", "layer":data[1], "name":"画像ファイル",
			"start":data[2]/60.0, "end":data[3]/60.0, "properties":{"text":"灯"}})
	_board.edit_shot({"duration":10.0, "layer_order":"free", "tracks":tracks})
	_board.select_track(0)
	await process_frame
	await process_frame
	_timeline.set_scale_level(18, 0.0)
	_timeline.scroll_to_time(0.0)
	_timeline.show_edge_time = false
	_board.seek(0.0)
	await process_frame
	var saved := _board.shot.duplicate(true)
	var path := OS.get_environment("VAHREN_BAND_CAPTURE")
	# 名前、押下位置、移動量、Shift、確定後の開始・境界・終了
	for sample in [["shareR221",87,18,false,50,107,130], ["shareL221",91,-14,false,50,75,130],
			["release221",91,25,true,50,114,155], ["shrink221",91,-14,true,50,75,116],
			["restoreShift221",87,-15,true,35,74,130]]:
		var tag: String = sample[0]
		var grab := _point(2, sample[1]/60.0)
		var dest := grab + Vector2(sample[2], 0)
		_button(grab, true, false)
		var held := await _paint()
		_check(held.get_pixel(151,73).r8 == 88 and held.get_pixel(219,73).r8 == 88, tag+" 押下時の両側")
		_drag_edge(dest, sample[3])
		var frame := await _paint()
		if not path.is_empty():
			frame.save_png(path.get_base_dir().path_join(tag+".png"))
		var x: int = 96 + sample[5] - int(sample[1] < 89)
		_check(frame.get_pixel(x,73).r8 == 224 and frame.get_pixel(x-1,73).r8 == 156 and frame.get_pixel(x+1,73).r8 == 156, tag+" 境界3画素")
		_check(frame.get_pixel(x-5,73).r8 == 88 and frame.get_pixel(x+5,73).r8 == 88, tag+" 両側の選択色")
		_check(_board.shot == saved, tag+" 仮表示で台本不変")
		_button(dest, false, false, false, sample[3])
		var a: Dictionary = _board.shot.tracks[0]
		var b: Dictionary = _board.shot.tracks[1]
		_check(roundi(a.start*60) == sample[4] and roundi(a.end*60) == sample[5] and is_equal_approx(a.end,b.start)
			and roundi(b.end*60) == sample[6] and _board.shot.tracks[2] == saved.tracks[2], tag+" 確定位置")
		_check(_board.undo_edit() and _board.shot == saved, tag+" 一度で戻す")
	var start := _point(2,91.0/60)
	var end := start + Vector2(25,0)
	_board.seek(0.0)
	_button(start,true,false)
	_drag_edge(end,true)
	_key(KEY_ESCAPE,false)
	_button(end,false,false,false,true)
	_check(_board.shot == saved, "Shift移動の取消")
	_board.shot.tracks[0].locked = true
	_board.seek(0.0)
	_button(start,true,false)
	_drag_edge(end,true)
	_button(end,false,false,false,true)
	_board.shot.tracks[0].erase("locked")
	_check(_board.shot == saved, "隣が固定なら動かさない")
	_board.shot.tracks[1].keys = {"x":[[40.0/60,20.0]]}
	_board.seek(0.0)
	_button(start,true,false)
	_drag_edge(end,true)
	_button(end,false,false,false,true)
	_check(roundi(_board.shot.tracks[1].start*60) == 114 and roundi(_board.shot.tracks[1].end*60) == 155,
		"移動側の末尾キーは伸縮の制約に使わない")
	_check(_board.undo_edit(), "キー付き移動の取消")
	_board.shot.tracks[1].band_group = "pair"
	_board.shot.tracks[2].band_group = "pair"
	_board.shot.tracks[2].start = 89.0/60
	_board.shot.tracks[2].end = 104.0/60
	_board.seek(0.0)
	_button(start,true,false)
	_drag_edge(end,true)
	_button(end,false,false,false,true)
	_check(roundi(_board.shot.tracks[0].end*60) == 114 and roundi(_board.shot.tracks[1].start*60) == 114
		and roundi(_board.shot.tracks[2].end*60) == 129, "短い組員も同量移動")
	_check(_board.undo_edit(), "組移動の取消")
	_board.edit_shot(saved.duplicate(true))
	await process_frame
	_timeline.set_scale_level(18,0.0)
	_timeline.scroll_to_time(0.0)
	_timeline.move_adjacent = false
	_board.seek(0.0)
	_button(start,true,false)
	_drag_edge(end,true)
	_button(end,false,false,false,true)
	_check(_board.shot.tracks[0] == saved.tracks[0] and roundi(_board.shot.tracks[1].start*60) == 114, "連動を切る")
	print("共有境界の描画 成功 ", _passed, " 失敗 ", _failed)
	quit(int(_failed > 0))


func _drag_edge(dest: Vector2, shift: bool) -> void:
	var event := InputEventMouseMotion.new()
	event.position = _timeline.get_global_transform_with_canvas() * dest
	event.global_position = event.position
	event.button_mask = MOUSE_BUTTON_MASK_LEFT
	event.shift_pressed = shift
	root.push_input(event,true)
