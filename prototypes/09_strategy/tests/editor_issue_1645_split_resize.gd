extends "res://tests/editor_issue_1645_ctrl_drag.gd"


func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	var fit := root.get_node("ScreenFit")
	if root.size_changed.is_connected(fit.fit):
		root.size_changed.disconnect(fit.fit)
	_board = Board.new()
	root.add_child(_board)
	_board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_timeline = _board._timeline
	var parts := Board.Cuts.split_track({"duration":260.0/60,"layer_order":"free","tracks":[
		{"id":"A","name":"A","kind":"text","layer":1,"start":100.0/60,"end":180.0/60},
		{"id":"C","name":"C","kind":"text","layer":1,"start":220.0/60,"end":260.0/60}]},0,140.0/60,"B")
	parts.shot.tracks[1].name = "B"
	parts.shot.tracks[1].layer = 2
	for size in [Vector2i(1920,1080),Vector2i(1366,768)]:
		root.size = size
		root.content_scale_size = size
		await process_frame
		for grouped in [false,true]:
			var scene: Dictionary = parts.shot.duplicate(true)
			if grouped:
				scene.tracks[1].band_group = "linked"
				scene.tracks.append({"id":"D","kind":"text","layer":3,"start":140.0/60,"end":190.0/60,"band_group":"linked"})
			_board.edit_shot(scene)
			await process_frame
			await process_frame
			_timeline.set_scale_level(18)
			_timeline.scroll_to_time(0)
			_board.seek(140.0/60)
			await process_frame
			var before := _board.shot.duplicate(true)
			var b: Dictionary = before.tracks[Board.KeyTools.track_index(before,"B")]
			_check(roundi(_board._track_timing_limits(b).start_min*60)==140,"数値欄の制約を保つ")
			var a_row := Board.KeyTools.track_index(_board.shot,"A")
			var b_row := Board.KeyTools.track_index(_board.shot,"B")
			var length := _board._aligned_edge_plan(_board.shot.tracks[a_row],false,160.0/60,{a_row:false})
			var point := _board._aligned_edge_plan(_board.shot.tracks[b_row],true,120.0/60,{b_row:true})
			_check(roundi(length.guide[1]*60)==140,"区間長入力では分割境界を越えない")
			_check(roundi(point.guide[0]*60)==140,"中間点移動では分割境界を越えない")
			for dx in ([-20,-60] if grouped else [-20,20,-60,60,100]):
				var left: bool = dx < 0
				var from := _point(2 if left else 1,140.0/60)+Vector2(1 if left else -1,0)
				var to := from+Vector2(dx,0)
				var expected := mini(140+dx,220)
				var tag := str([size,grouped,dx])
				_button(from,true,false)
				_motion(to,false)
				_check(roundi(_timeline._band_guide[0 if left else 1]*60)==expected,"案内 "+tag)
				_check(_board.shot==before,"案内中は元のまま "+tag)
				_button(to,false,false)
				await process_frame
				var after := _board.shot.duplicate(true)
				var item: Dictionary = after.tracks[Board.KeyTools.track_index(after,"B" if left else "A")]
				var fixed: Dictionary = after.tracks[Board.KeyTools.track_index(after,"A" if left else "B")]
				_check(roundi(item.start*60)==(expected if left else 100) and roundi(item.end*60)==(180 if left else expected),"確定 "+tag)
				_check(fixed.split_group=="A" and item.split_group!="A" and item.get("motion_origin_id")=="A","動かした側だけ分ける "+tag)
				_check(_position("C",1,220) and Board.Cuts.validate(after).is_empty(),"同段保護 "+tag)
				if grouped:
					_check(_position("D",3,expected),"組の左端をそろえる "+tag)
				if not grouped and absi(dx)==20:
					await RenderingServer.frame_post_draw
					var path := OS.get_environment("VAHREN_BAND_CAPTURE")
					if not path.is_empty():
						var rect := Rect2i(_timeline.global_position,Vector2i(400,105))
						root.get_texture().get_image().get_region(rect).save_png(path.replace(".png","-%d-%d.png"%[size.y,dx]))
				_check(_board.undo_edit() and _board.shot==before,"取消 "+tag)
				_check(_board.redo_edit() and _board.shot==after,"やり直し "+tag)
				_board.undo_edit()
				_board.seek(140.0/60)
				await process_frame
	_board.free()
	print("分割片の伸縮 成功 ",_passed," 失敗 ",_failed)
	quit(int(_failed>0))
