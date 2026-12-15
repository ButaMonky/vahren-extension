extends "res://tests/editor_issue_1645_layer_edge_scroll.gd"

const Drop := preload("res://scripts/strategy/cutscene_lane_drop.gd")


func _band(id: String, layer: int, first: int, last: int) -> Dictionary:
	return {"id":id,"kind":"text","layer":layer,"start":first/60.0,"end":last/60.0,"name":id}


func _positions() -> void:
	var held := _band("移動",1,100,140)
	for pair in [
		[[[80,180]],9,40], [[[80,180]],10,180], [[[80,180]],11,180],
		[[[140,180],[80,120]],9,40], [[[140,180],[80,120]],10,180],
		[[[10,140]],-75,140], [[[10,140]],-60,140],
		[[[80,120],[160,200]],20,120], [[[80,120],[160,200]],30,120],
		[[[100,140]],-61,39], [[[100,140]],-40,60], [[[100,140]],-30,60],
		[[[100,140]],-1,60], [[[100,140]],0,140], [[[100,140]],60,160]]:
		var tracks := [held]
		for span in pair[0]:
			tracks.append(_band(str(tracks.size()),2,span[0],span[1]))
		var shift := Drop.nearest_shift({"tracks":tracks},held,2,pair[1]/60.0)
		_check(roundi(shift*60)+100 == pair[2], str(pair))


func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(1920, 1080)
	var fit := root.get_node("ScreenFit")
	if root.size_changed.is_connected(fit.fit):
		root.size_changed.disconnect(fit.fit)
	await _settle()
	root.add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	line = board._timeline
	for extent in [Vector2i(1920, 1080), Vector2i(1366, 768)]:
		root.size = extent
		root.content_scale_size = extent
		await _settle()
		_positions()
		for sample in [[-10,60],[-8,140],[0,140],[10,140],[39,140],[40,140],[60,160]]:
			board.edit_shot({"duration":140.0/60, "layer_order":"free", "tracks":[
				_band("移動",1,100,140),_band("固定",2,100,140)]})
			line.set_scale_level(18)
			line.scroll_to_time(0)
			line.snap_objects = true
			await _settle()
			var original := board.shot.duplicate(true)
			var grab := _grab(1)
			var drop := grab + Vector2(sample[0],line.row_height)
			await _drag(drop)
			_check(board.shot == original, "仮位置は作品に反映しない")
			_check(line._band_layer == 2 and roundi(line._band_guide[0]*60)==sample[1], "ガイド "+str(sample))
			if sample[0] in [39,40]:
				_check(roundi(line._band_snap.get("time",-1.0)*60)==140, "隣接する端への吸着を維持")
			else:
				_check(line._band_snap.is_empty(), "移動先に合わない吸着を解除")
			var path := OS.get_environment("VAHREN_BAND_CAPTURE")
			if not path.is_empty() and sample[0] in [-10,0]:
				print("描画 ",line.global_position,line.size)
				root.get_texture().get_image().save_png(path.replace(".png","-%d-%d.png"%[extent.y,sample[1]]))
			_mouse(drop,false,MOUSE_BUTTON_LEFT)
			await _settle()
			var moved: Dictionary = board.shot.tracks.filter(func(t): return t.id == "移動")[0]
			var fixed: Dictionary = board.shot.tracks.filter(func(t): return t.id == "固定")[0]
			_check(moved.layer==2 and roundi(moved.start*60)==sample[1] and roundi(moved.end*60)==sample[1]+40, "確定 "+str(sample))
			_check(fixed == original.tracks[1], "移動先は不変")
			_check(roundi(board.shot.duration*60)==maxi(140,sample[1]+40), "必要なときだけ延長")
			_check(board.undo_edit() and board.shot==original, "尺と移動を一括取消")
		board.edit_shot({"duration":8.0, "layer_order":"free", "tracks":[
			_band("移動",1,100,140),_band("固定",2,100,180)]})
		line.set_scale_level(18)
		line.scroll_to_time(0)
		await _settle()
		var point := _grab(1)
		var arrow := InputEventKey.new()
		arrow.keycode = KEY_DOWN
		arrow.pressed = true
		root.push_input(arrow,true)
		await _settle()
		_mouse(point,false,MOUSE_BUTTON_LEFT)
		await _settle()
		var key_band: Dictionary = board.shot.tracks.filter(func(t): return t.id == "移動")[0]
		_check(key_band.layer==2 and roundi(key_band.start*60)==60, "下キーでも手前の近い空きへ")
	board.free()
	print("段移動 成功 %d 失敗 %d" % [passed,failed])
	quit(int(failed>0))
