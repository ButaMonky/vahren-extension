extends "res://tests/editor_issue_1645_ctrl_drag.gd"

const Tools := preload("res://scripts/strategy/cutscene_key_tools.gd")


func _item(id: String, layer: int, first: int, last: int) -> Dictionary:
	return {"id":id, "name":id, "kind":"text", "layer":layer, "start":first/60.0, "end":last/60.0}


# 各段で別々の帯に当たる。コマ単位の総当たりと同じ空き位置になるか確認する。
func _compare() -> void:
	var tracks := [_item("A",1,100,140),_item("B",2,110,150),
		_item("C",2,10,25),_item("D",2,65,100),_item("E",3,110,130),_item("F",3,220,245)]
	var shot := {"duration":6.0, "tracks":tracks}
	for dx in range(-110,161):
		var best := 999
		for shift in range(-100,162):
			if (shift+100<25 and shift+140>10) or (shift+100<100 and shift+140>65):
				continue
			if (shift+110<130 and shift+150>110) or (shift+110<245 and shift+150>220):
				continue
			if abs(shift-dx)<=abs(best-dx):
				best = shift
		var plan := Tools.group_drag_plan(shot,["A","B"],dx/60.0,1,true)
		if roundi(plan.shift*60)!=best:
			_check(false,"横移動%d 期待%d 実際%d" % [dx,best,roundi(plan.shift*60)])
			return
	_check(true,"271通りの前後比較。隙間がちょうど40コマの場合を含む")


func _run() -> void:
	_compare()
	root.mode = Window.MODE_WINDOWED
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
		await process_frame
		for sample in [[false,-10,60],[false,0,140],[true,0,60],[true,24,60],[true,25,190]]:
			var tracks := [_item("A",1,100,140),_item("B",2,100,140)]
			if sample[0]:
				tracks.append(_item("C",2,150,190))
			tracks.append(_item("D",3,100,140))
			_board.edit_shot({"duration":8.0,"layer_order":"free","tracks":tracks})
			await process_frame
			await process_frame
			_timeline.set_scale_level(18)
			_timeline.scroll_to_time(0.0)
			_board.seek(22.0/60)
			await process_frame
			var original := _board.shot.duplicate(true)
			_click(_point(3,2.0),false)
			var grab := _point(1,2.0)
			_click(grab)
			_click(_point(2,2.0))
			_button(grab,true,false)
			var dest := grab+Vector2(sample[1],32)
			_motion(dest,false)
			await RenderingServer.frame_post_draw
			var tag := str(sample)
			_check(_board.shot==original, "下見 "+tag)
			_check(roundi(_timeline._group_plan.get("shift",999)*60)==sample[2]-100,"ガイド "+tag)
			var path := OS.get_environment("VAHREN_BAND_CAPTURE")
			if not path.is_empty() and sample[1] in [24,25]:
				var region := Rect2i(_timeline.global_position,Vector2i(392,136))
				root.get_texture().get_image().get_region(region).save_png(path.replace(".png","-%d-%d.png"%[extent.y,sample[1]]))
			_button(dest,false,false)
			_check(_position("A",2,sample[2]) and _position("B",3,sample[2]), "一緒に移動 "+tag)
			_check(_position("D",3,100) and (not sample[0] or _position("C",2,150)), "固定帯 "+tag)
			_check(_board.undo_edit() and _board.shot==original, "一括で戻す "+tag)
	_board.free()
	print("複数段移動 成功 ",_passed," 失敗 ",_failed)
	quit(int(_failed>0))
