extends "res://tests/editor_issue_1645_drag_paint.gd"


# 実機の上下2本と同じ開始・終了・段で、押下中と移動中を別々に比較する。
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
			"start":50.0/60, "end":130.0/60, "band_group":"a", "properties":{"text":"灯"}})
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
	for sample in [["body",89,130,32], ["right",128,74,0], ["left",53,30,0]]:
		var tag: String = sample[0]
		var grab := _point(2, sample[1]/60.0)
		var dest := grab + Vector2(sample[2], sample[3])
		_button(grab, true, false)
		var pressed := await _paint()
		_check(pressed.get_pixel(190,73).to_html(false) == "5868ff" and pressed.get_pixel(190,105).to_html(false) == "5868ff", tag+" 押下時の組")
		if tag != "body":
			var edge := 146 if tag == "left" else 225
			_check(pressed.get_pixel(edge,73).r8 == 224 and pressed.get_pixel(edge,105).r8 == 88, tag+" 押した端だけ白")
		_motion(dest, false)
		var frame := await _paint()
		if not path.is_empty():
			frame.save_png(path.get_base_dir().path_join(tag+".png"))
			pressed.save_png(path.get_base_dir().path_join("hold"+tag+".png"))
		_check(_board.shot == saved, tag+" 仮表示で台本不変")
		if tag == "body":
			_check(frame.get_pixel(190,73).to_html(false) == "3c4054" and frame.get_pixel(190,105).r8 == 64, "元位置を空ける")
			for y in [105,137]:
				_check(frame.get_pixel(276,y).r8 == 88 and frame.get_pixel(355,y).r8 == 88, "組の移動先")
		else:
			var edge := 176 if tag == "left" else 299
			_check(frame.get_pixel(edge,73).r8 == 224 and frame.get_pixel(edge,105).r8 == 88, tag+" 操作端だけ強調")
			for y in [73,105]:
				_check(frame.get_pixel(190,y).to_html(false) == "5868ff", tag+" 連動中の選択色")
		_button(dest, false, false)
		for i in 2:
			var track: Dictionary = _board.shot.tracks[i]
			_check(track.layer == i + (3 if tag == "body" else 2) and roundi(track.start*60) == (50 if tag == "right" else 50+sample[2])
				and roundi(track.end*60) == (130 if tag == "left" else 130+sample[2]), tag+" 予告と確定の一致")
		_check(_board.undo_edit() and _board.shot == saved, tag+" 組を一度で戻す")
	print("組の描画 成功 ", _passed, " 失敗 ", _failed)
	quit(int(_failed > 0))
