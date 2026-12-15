extends "res://tests/editor_issue_1619_band_selection.gd"

const Hit := Board.Timeline.BandHit


func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	root.gui_embed_subwindows = true
	var fit := root.get_node("ScreenFit")
	if root.size_changed.is_connected(fit.fit):
		root.size_changed.disconnect(fit.fit)
	_board = Board.new()
	root.add_child(_board)
	_board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_timeline = _board._timeline
	for extent in [Vector2i(1920,1080),Vector2i(1366,768)]:
		root.size = extent
		root.content_scale_size = extent
		await _probe(60, [[-9,Hit.OUTSIDE],[-8,Hit.LEFT_EDGE],[-6,Hit.LEFT_EDGE],[0,Hit.LEFT_EDGE],
			[6,Hit.LEFT_EDGE],[7,Hit.LEFT_EDGE],[8,Hit.LEFT_EDGE],[0,Hit.LEFT_EDGE,-15],[6,Hit.LEFT_EDGE,-15],[9,Hit.BODY],[51,Hit.BODY],
			[52,Hit.RIGHT_EDGE],[59,Hit.RIGHT_EDGE],[60,Hit.RIGHT_EDGE],[67,Hit.RIGHT_EDGE],[68,Hit.OUTSIDE]])
		await _probe(8, [[-1,Hit.LEFT_EDGE],[0,Hit.LEFT_EDGE],[3,Hit.LEFT_EDGE],[4,Hit.RIGHT_EDGE],[7,Hit.RIGHT_EDGE]])
		await _probe(12, [[0,Hit.LEFT_EDGE],[5,Hit.LEFT_EDGE],[6,Hit.RIGHT_EDGE],[11,Hit.RIGHT_EDGE]])
	_board.free()
	print("端の判定 成功 ",_passed," 失敗 ",_failed)
	quit(int(_failed > 0))


func _probe(width: int, cases: Array) -> void:
	_board.edit_shot({"duration":10.0, "layer_order":"free", "tracks":[
		{"id":"a","kind":"text","layer":1,"start":40.0/60,"end":(40.0+width)/60,"properties":{"text":"a"}}]})
	await process_frame
	await process_frame
	_timeline.set_scale_level(18,0.0)
	_timeline.scroll_to_time(0)
	await process_frame
	var original := _board.shot.duplicate(true)
	for data in cases:
		# 空白からの操作で残った再生線に次の帯が吸着しないよう、実測時の位置に戻す。
		_board.seek(379.0/60)
		var point := _point(1,40.0/60) + Vector2(data[0],0)
		var label := str([width,data[0]])
		var cursor := Control.CURSOR_HSIZE
		if data[1] == Hit.BODY:
			cursor = Control.CURSOR_MOVE
		elif data[1] == Hit.OUTSIDE:
			cursor = Control.CURSOR_ARROW
		_check(_timeline._get_cursor_shape(point) == cursor,"カーソル "+label)
		var delta := -15 if width < 15 and data[1] == Hit.LEFT_EDGE else 15
		if data.size() > 2:
			delta = data[2]
		var dest := point + Vector2(delta,0)
		_button(point,true,false)
		_motion(dest,false)
		_check(_board.shot == original,"確定前 "+label)
		_button(dest,false,false)
		var track: Dictionary = _board.shot.tracks[0]
		var first := 40 + (delta if data[1] in [Hit.LEFT_EDGE,Hit.BODY] else 0)
		var last := 40 + width + (delta if data[1] in [Hit.RIGHT_EDGE,Hit.BODY] else 0)
		_check(roundi(track.start*60) == first and roundi(track.end*60) == last,"移動と伸縮 "+label+str([track.start*60,track.end*60]))
		if _board.shot != original:
			_check(_board.undo_edit() and _board.shot == original,"取消 "+label)
