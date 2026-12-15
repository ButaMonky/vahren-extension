extends "res://tests/editor_issue_1619_band_selection.gd"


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
	for extent in [Vector2i(1920,1080), Vector2i(1366,768)]:
		root.size = extent
		root.content_scale_size = extent
		for width in [8,12]:
			for shared in [false,true]:
				await _shrink(width,shared)
	_check_frames()
	var short := {"id":"tiny","kind":"text","start":0.0,"end":0.01}
	var limits := _board._track_timing_limits(short,true)
	_check(is_zero_approx(limits.start_max) and is_equal_approx(limits.end_min,0.01),"元が1コマ未満なら延ばさない")
	_board.free()
	print("最短の帯 成功 ",_passed," 失敗 ",_failed)
	quit(int(_failed>0))


func _shrink(width: int, shared: bool) -> void:
	var tracks := [{"id":"a","kind":"text","layer":1,"start":40.0/60,"end":(40.0+width)/60,"properties":{"text":"a"}}]
	if shared:
		tracks.push_front({"id":"before","kind":"text","layer":1,"start":0.0,"end":40.0/60,"properties":{"text":"b"}})
		tracks.append({"id":"after","kind":"text","layer":1,"start":(40.0+width)/60,"end":2.0,"properties":{"text":"c"}})
	_board.edit_shot({"duration":10.0,"layer_order":"free","tracks":tracks})
	await process_frame
	await process_frame
	_timeline.set_scale_level(18,0)
	_timeline.scroll_to_time(0)
	_timeline.move_adjacent = shared
	await process_frame
	var original := _board.shot.duplicate(true)
	for left in [true,false]:
		_board.seek(379.0/60)
		var point := _point(1,40.0/60) + Vector2(1 if left else width-1,0)
		var dest := point + Vector2(15 if left else -15,0)
		var first := 40 + (width-1 if left else 0)
		var label := str([width,shared,left])
		_button(point,true,false)
		_motion(dest,false)
		var guide: PackedFloat64Array = _timeline._band_guide
		_check(guide.size()==2 and _at(guide[0],first) and _at(guide[1],first+1),"ガイド "+label+str(guide))
		_check(_board.shot == original,"離すまで不変 "+label)
		_button(dest,false,false)
		var item: Dictionary = _board.shot.tracks[1 if shared else 0]
		_check(_at(item.start,first) and _at(item.end,first+1),"確定 "+label+str([item.start,item.end]))
		_check(Board.Cuts._shown_at(item,first/60.0,10.0) and not Board.Cuts._shown_at(item,(first+1)/60.0,10.0),"次のコマに残らない "+label)
		if shared:
			_check(_board.shot.tracks[0].end == item.start and _board.shot.tracks[2].start == item.end,"隙間なし "+label)
		_check(_board.undo_edit() and _board.shot == original,"取消 "+label)


# 整数に丸めると0.6コマのままでも合格してしまう。
func _at(seconds: float, frame: int) -> bool:
	return absf(seconds*60-frame)<1e-9

# 1秒前後を含め、足し引きの誤差で1コマが消えたり2コマに伸びたりしない。
func _check_frames() -> void:
	for frame in [1,7,15,30,59,60,61,119,120,240]:
		var track := {"id":"one","kind":"text","layer":1,"start":frame/60.0,"end":(frame+8)/60.0}
		_board.shot.tracks = [track]
		for left in [true,false]:
			var first: int = frame+7 if left else frame
			var limits := _board._track_timing_limits(track,true)
			var single: float = limits.start_max if left else limits.end_min
			var plan := _board._aligned_edge_plan(track,left,track.end if left else track.start,{0:left},true,false,true)
			var boundary: float = (first if left else first+1)/60.0
			_check(single == boundary and plan.guide[0 if left else 1] == boundary,"単独と連動の境界 "+str([frame,left]))
