extends "res://tests/editor_issue_1645_drag_paint.gd"


# 実機と同じ1px/コマで、押した帯が元位置から消えて行き先へ移ることを調べる。
func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(1920, 1080)
	_board = Board.new()
	root.add_child(_board)
	_board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_timeline = _board._timeline
	_board.edit_shot({"duration":10.0, "layer_order":"free", "tracks":[
		{"id":"a", "kind":"text", "layer":2, "name":"画像ファイル", "start":51.0/60, "end":132.0/60, "properties":{"text":"灯"}}]})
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
	for sample in [["horizontal",89,74,0], ["right",130,120,0], ["left",53,30,0], ["single",89,130,32]]:
		var tag: String = sample[0]
		var grab := _point(2, sample[1] / 60.0)
		var dest := grab + Vector2(sample[2], sample[3])
		_button(grab, true, false)
		var pressed := await _paint()
		_check(pressed.get_pixel(190, 73).to_html(false) == "5868ff", tag + " 押した帯を塗る")
		_motion(dest, false)
		var frame := await _paint()
		if not path.is_empty():
			frame.save_png(path.get_base_dir().path_join(tag + ".png"))
		_check(_board.shot == saved, tag + " 確定前は台本不変")
		match tag:
			"horizontal":
				_check(frame.get_pixel(161, 73).to_html(false) == "3c4054", "横移動の元位置")
				_check(frame.get_pixel(301, 73).to_html(false) == "5868ff" and frame.get_pixel(302, 48).r8 == 85, "横移動と末尾")
			"single":
				_check(frame.get_pixel(161, 73).to_html(false) == "3c4054" and frame.get_pixel(350, 105).to_html(false) == "5868ff", "下段への移動")
				_check(frame.get_pixel(134, 105).to_html(false) == "404040" and frame.get_pixel(358, 48).r8 == 85, "選択段と末尾")
			"right", "left":
				var x := 347 if tag == "right" else 177
				var side := -1 if tag == "right" else 1
				_check(frame.get_pixel(x, 73).to_html(false) == "e0e0e0" and frame.get_pixel(x, 95).r8 == 224, tag + " 操作端")
				_check(absi(frame.get_pixel(x + side, 73).r8 - 156) <= 1 and frame.get_pixel(x + 2 * side, 73).r8 == 88, tag + " 端の内側")
				_check(frame.get_pixel(147 if tag == "right" else 227, 73).r8 == 88, tag + " 反対端を強調しない")
				_check(frame.get_pixel(348 if tag == "right" else 228, 48).r8 == 85, tag + " 長さ変更時の末尾")
		_button(dest, false, false)
		var track: Dictionary = _board.shot.tracks[0]
		var begin: int = 51 + (0 if tag == "right" else sample[2])
		var end: int = 132 + (0 if tag == "left" else sample[2])
		_check(track.layer == (3 if tag == "single" else 2) and roundi(track.start*60) == begin and roundi(track.end*60) == end, tag + " 確定")
		_check(_board.undo_edit() and _board.shot == saved, tag + " 取り消し")
	_timeline.grab_focus()
	var start := _point(2, 89.0/60)
	_button(start, true, false)
	var last: int = _timeline.rows.last_layer()
	for i in last - 1:
		_key(KEY_DOWN, false)
	_key(KEY_RIGHT, false)
	var beyond := await _paint()
	_check(_timeline._band_layer == last + 1 and _timeline._scroll_y() == 0, "下端を越えても表示段を保つ")
	_check(beyond.get_pixel(148, 73).to_html(false) == "5868ff" and beyond.get_pixel(147, 73).r8 == 60, "段外では元の段で横位置を示す")
	_key(KEY_ESCAPE, false)
	_button(start, false, false)
	_check(_board.shot == saved and not _board.can_undo_edit(), "段外への移動を取り消す")
	print("単体移動の描画 成功 ", _passed, " 失敗 ", _failed)
	quit(int(_failed > 0))
