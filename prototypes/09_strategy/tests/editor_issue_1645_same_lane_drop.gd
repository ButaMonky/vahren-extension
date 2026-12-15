extends "res://tests/editor_issue_1645_ctrl_drag.gd"


func _item(id: String, layer: int, start: int) -> Dictionary:
	return {"id":id,"name":id,"kind":"text","layer":layer,"start":start/60.0,"end":(start+40)/60.0}


func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	var fit := root.get_node("ScreenFit")
	if root.size_changed.is_connected(fit.fit):
		root.size_changed.disconnect(fit.fit)
	_board = Board.new()
	root.add_child(_board)
	_board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_timeline = _board._timeline
	for size in [Vector2i(1920,1080), Vector2i(1366,768)]:
		root.size = size
		root.content_scale_size = size
		await process_frame
		for multi in [false,true]:
			_board.edit_shot({"duration":220.0/60,"layer_order":"free","tracks":[
				_item("A",1,100),_item("C",1,180),_item("B",2,100)]})
			await process_frame
			await process_frame
			_timeline.set_scale_level(18)
			_timeline.scroll_to_time(0)
			_board.seek(22.0/60)
			await process_frame
			var before := _board.shot.duplicate(true)
			var grab := _point(1,2.0)
			_click(_point(1,200.0/60),false)
			if multi:
				_click(grab)
				_click(_point(2,2.0))
			_button(grab,true,false)
			for pair in [[24,124],[50,140],[71,140],[72,220],[90,220],[130,230],[70,140],[130,230]]:
				var point := grab+Vector2(pair[0],0)
				_motion(point,false)
				var shift: float = _timeline._group_plan.get("shift",_timeline._band_shift)
				_check(roundi(shift*60)+100==pair[1], "ガイド %s 複数%s 実測%d" % [pair,multi,roundi(shift*60)+100])
				_check(before==_board.shot, "押下中は変更しない")
				if pair[0] in [71,72]:
					await RenderingServer.frame_post_draw
					var path := OS.get_environment("VAHREN_BAND_CAPTURE")
					if not path.is_empty():
						var region := Rect2i(_timeline.global_position,Vector2i(403,105))
						root.get_texture().get_image().get_region(region).save_png(path.replace(".png","-%d-%d-%d.png"%[size.y,int(multi),pair[0]]))
			_button(grab+Vector2(130,0),false,false)
			await process_frame
			_check(_position("A",1,230) and _position("B",2,230 if multi else 100) and _position("C",1,180), "隣を越えて確定")
			_check(roundi(_board.shot.duration*60)==270, "後ろに運んだ分を延長")
			_check(_board.undo_edit() and _board.shot==before, "一度で戻す")
			_check(_board.redo_edit() and _position("A",1,230), "やり直し")
			await process_frame
			var back := _point(1,250.0/60)
			_click(_point(1,200.0/60),false)
			if multi:
				_click(back)
				_click(_point(2,250.0/60))
			_button(back,true,false)
			_motion(grab,false)
			_button(grab,false,false)
			_check(_position("A",1,100) and _position("B",2,100) and _position("C",1,180), "逆方向に越える")
	# 2段の固定帯を手前に避けると、3段に残した分割片に重なる。
	var a := _item("A",1,100)
	var sibling := _item("D",3,20)
	a.split_group = "pair"
	sibling.split_group = "pair"
	var scene := {"duration":3.0,"layer_order":"free","tracks":[a,_item("B",2,100),_item("C",2,60),sibling]}
	var plan := Board.KeyTools.group_drag_plan(scene,["A","B"],-50.0/60,0,true,true)
	_check(roundi(plan.shift*60)==-80, "他段の分割片と同時に置ける")
	var clip := _item("clip",4,20)
	clip.clip_base = "pair"
	scene.tracks.append(clip)
	plan = Board.KeyTools.group_drag_plan(scene,["A","B"],-50.0/60,0,true,true)
	_check(is_zero_approx(plan.shift), "土台の参照を共有する分割片に重なる候補は除く")
	sibling.split_group = "other"
	plan = Board.KeyTools.group_drag_plan(scene,["A","B"],-50.0/60,0,true,true)
	_check(roundi(plan.shift*60)==-80, "他グループなら手前へ置ける")
	_board.free()
	print("同段移動 成功 ",_passed," 失敗 ",_failed)
	quit(int(_failed>0))
