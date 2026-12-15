extends "res://tests/editor_issue_1645_ctrl_drag.gd"


# 接点の差を足し戻すと左右どちらでも端数が重なる例。実際の重なりは拒む。
func _check_contacts() -> void:
	for left in [true,false]:
		var start := 0.51 if left else 0.26
		var base := {"duration":6.0,"layer_order":"free","tracks":[
			{"id":"A","kind":"text","layer":1,"start":start,"end":2.52}]}
		var parts := Board.Cuts.split_track(base,0,2.22,"B")
		var ids := ["B" if left else "A"]
		var delta := start-2.52 if left else 2.52-start
		var move := Board.KeyTools.translate_bands(parts.shot,ids,delta)
		_check(move.problem.is_empty() and move.shot.tracks[1].end==move.shot.tracks[0].start,
			"追い越して接する "+str(left))
		var overlap := Board.KeyTools.translate_bands(parts.shot,ids,delta+(0.001 if left else -0.001))
		_check(not overlap.problem.is_empty(), "重なりは拒否 "+str(left))


func _run() -> void:
	_check_contacts()
	root.mode = Window.MODE_WINDOWED
	var fit := root.get_node("ScreenFit")
	if root.size_changed.is_connected(fit.fit):
		root.size_changed.disconnect(fit.fit)
	_board = Board.new()
	root.add_child(_board)
	_board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_timeline = _board._timeline
	var split := Board.Cuts.split_track({"duration":260.0/60, "layer_order":"free", "tracks":[
		{"id":"A","name":"A","kind":"text","layer":1,"start":100.0/60,"end":180.0/60,
			"keys":{"opacity":[[0.0,0.0],[1.0,1.0]]}},
		{"id":"C","name":"C","kind":"text","layer":1,"start":220.0/60,"end":260.0/60}]},0,140.0/60,"B")
	if not split.problem.is_empty():
		push_error(split.problem)
		quit(1)
		return
	split.shot.tracks[1].name = "B"
	for size in [Vector2i(1920,1080),Vector2i(1366,768)]:
		root.size = size
		root.content_scale_size = size
		await process_frame
		_board.edit_shot(split.shot.duplicate(true))
		await process_frame
		await process_frame
		_timeline.set_scale_level(18)
		_timeline.scroll_to_time(0)
		_board.seek(140.0/60)
		await process_frame
		var before := _board.shot.duplicate(true)
		for pair in [[71,1,180],[72,1,260],[130,1,270],[-32,1,140],[-49,1,60],[-90,1,50],[-90,2,50],[-32,2,100],[-40,2,100],[-56,2,84]]:
			var grab := _point(1,160.0/60)
			var dest := _point(pair[1],160.0/60) + Vector2(pair[0],0)
			var tag := str([size,pair])
			_button(grab,true,false)
			_motion(dest,false)
			_check(roundi(_timeline._band_guide[0]*60)==pair[2] and _timeline._band_layer==pair[1], "案内 "+tag)
			_check(before==_board.shot, "押下中 "+tag)
			if pair[0] in [72,-49]:
				await RenderingServer.frame_post_draw
				var path := OS.get_environment("VAHREN_BAND_CAPTURE")
				if not path.is_empty():
					var rect := Rect2i(_timeline.global_position,Vector2i(440,105))
					root.get_texture().get_image().get_region(rect).save_png(path.replace(".png","-%d-%d.png"%[size.y,pair[0]]))
			_button(dest,false,false)
			await process_frame
			_check(_position("B",pair[1],pair[2]) and _position("A",1,100) and _position("C",1,220), "確定 "+tag)
			var b: Dictionary = _board.shot.tracks[Board.KeyTools.track_index(_board.shot,"B")]
			_check(roundi(b.end*60)==pair[2]+40 and roundi((b.start-b.key_start)*60)==40
				and b.keys==before.tracks[1].keys and (b.split_group!="A" and b.get("motion_origin_id")=="A" if pair[1]==2 and pair[2] in [84,100] else b.split_group=="A"), "長さとキー "+tag)
			_check(Board.Cuts.validate(_board.shot).is_empty(), "分割制約 "+tag)
			if pair[2]!=140 or pair[1]!=1:
				_check(_board.undo_edit() and _board.shot==before, "取り消し "+tag)
				_check(_board.redo_edit() and _position("B",pair[1],pair[2]), "やり直し "+tag)
				_board.undo_edit()
			_board.seek(140.0/60)
			await process_frame
	_board.free()
	print("分割片の移動 成功 ",_passed," 失敗 ",_failed)
	quit(int(_failed>0))
