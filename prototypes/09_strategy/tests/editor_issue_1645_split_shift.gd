extends "res://tests/editor_issue_1645_ctrl_drag.gd"


func _move_shift(point: Vector2) -> void:
	var event := InputEventMouseMotion.new()
	event.position = _timeline.get_global_transform_with_canvas() * point
	event.global_position = event.position
	event.button_mask = MOUSE_BUTTON_MASK_LEFT
	event.shift_pressed = true
	root.push_input(event,true)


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
	var touch: Dictionary = parts.shot.duplicate(true)
	touch.tracks = touch.tracks.slice(0,2)
	for index in [0,1]:
		touch.tracks[index].start = (104+index*40)/60.0
		touch.tracks[index].end = (144+index*40)/60.0
		touch.tracks[index].key_start = 104.0/60
	var contact := Board.KeyTools.translate_bands(touch,["B"],-80.0/60,{},60.0,true)
	_check(contact.problem.is_empty() and contact.shot.tracks[1].end==contact.shot.tracks[0].start
		and contact.shot.tracks[1].split_group=="A","コマ境界で接するだけなら分離しない")
	var protected_scene: Dictionary = parts.shot.duplicate(true)
	protected_scene.tracks[2].clip_base = "A"
	var plan := preload("res://scripts/strategy/cutscene_edge_motion.gd").plan(protected_scene,1,true,-20.0/60,60.0)
	_check(is_zero_approx(plan.shift),"共通土台の分割片に重なる案内を出さない")
	for size in [Vector2i(1920,1080),Vector2i(1366,768)]:
		root.size = size
		root.content_scale_size = size
		await process_frame
		for adjacent in [false,true]:
			var scene: Dictionary = parts.shot.duplicate(true)
			if adjacent:
				scene.tracks[1].band_group = "g"
				scene.tracks.append({"id":"D","name":"D","kind":"text","layer":2,"start":60.0/60,"end":140.0/60})
				scene.tracks.append({"id":"E","name":"E","kind":"text","layer":3,"start":140.0/60,"end":190.0/60,"band_group":"g"})
			_board.edit_shot(scene)
			await process_frame
			await process_frame
			_timeline.set_scale_level(18)
			_timeline.scroll_to_time(0)
			_board.seek(140.0/60)
			await process_frame
			if adjacent:
				_click(_point(1,240.0/60),false)
			var before := _board.shot.duplicate(true)
			for dx in ([-20] if adjacent else [-20,20,-60,60]):
				var left: bool = dx<0
				var from := _point(2 if left else 1,140.0/60)+Vector2(1 if left else -1,0)
				var to := from+Vector2(dx,0)
				var expected: int = (140 if left else 100)+dx
				var tag := str([size,adjacent,dx])
				_button(from,true,false,false,true)
				_move_shift(to)
				_check(roundi(_timeline._band_guide[0]*60)==expected and roundi(_timeline._band_guide[1]*60)==expected+40,"案内 "+tag)
				_check(_board.shot==before,"案内中 "+tag)
				_button(to,false,false,false,true)
				await process_frame
				var after := _board.shot.duplicate(true)
				var item: Dictionary = after.tracks[Board.KeyTools.track_index(after,"B" if left else "A")]
				_check(roundi(item.start*60)==expected and roundi(item.end*60)==expected+40,"確定 "+tag)
				_check(item.split_group!="A" and item.get("motion_origin_id")=="A" and Board.Cuts.validate(after).is_empty(),"再生ID "+tag)
				_check(_position("A",1,100) if left else _position("B",2,140),"反対側は保つ "+tag)
				if adjacent:
					var neighbor: Dictionary = after.tracks[Board.KeyTools.track_index(after,"D")]
					_check(roundi(neighbor.end*60)==expected and _position("E",3,expected),"隣の右端と組の移動 "+tag)
				if not adjacent and absi(dx)==20:
					await RenderingServer.frame_post_draw
					var path := OS.get_environment("VAHREN_BAND_CAPTURE")
					if not path.is_empty():
						var rect := Rect2i(_timeline.global_position,Vector2i(400,105))
						root.get_texture().get_image().get_region(rect).save_png(path.replace(".png","-%d-%d.png"%[size.y,dx]))
				_check(_board.undo_edit() and _board.shot==before,"取消 "+tag)
				_check(_board.redo_edit() and _board.shot==after,"再実行 "+tag)
				_board.undo_edit()
				_board.seek(140.0/60)
				await process_frame
	_board.free()
	print("分割片のShift移動 成功 ",_passed," 失敗 ",_failed)
	quit(int(_failed>0))
