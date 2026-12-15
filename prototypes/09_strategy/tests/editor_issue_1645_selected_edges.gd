extends "res://tests/editor_issue_1645_ctrl_drag.gd"


func _item(id: String, layer: int, start: int, end: int) -> Dictionary:
	return {"id":id,"name":id,"kind":"text","layer":layer,"start":start/60.0,"end":end/60.0}


func _move(point: Vector2, shift: bool) -> void:
	var event := InputEventMouseMotion.new()
	event.position = _timeline.get_global_transform_with_canvas()*point
	event.global_position = event.position
	event.button_mask = MOUSE_BUTTON_MASK_LEFT
	event.shift_pressed = shift
	root.push_input(event,true)


func _frames(track: Dictionary) -> Array:
	return [roundi(track.start*60),roundi(track.end*60)-1]


func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	var fit := root.get_node("ScreenFit")
	if root.size_changed.is_connected(fit.fit):
		root.size_changed.disconnect(fit.fit)
	_board = Board.new()
	root.add_child(_board)
	_board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_timeline = _board._timeline
	for size in [Vector2i(1920,1080),Vector2i(1366,768)]:
		root.size = size
		root.content_scale_size = size
		await process_frame
		for same in [false,true]:
			var b := _item("B",1,230,290) if same else _item("B",2,130,230)
			_board.edit_shot({"duration":380.0/60,"layer_order":"free","tracks":[_item("A",1,100,180),b,_item("C",1,320,380)]})
			await process_frame
			await process_frame
			_timeline.set_scale_level(18)
			_timeline.scroll_to_time(0)
			await process_frame
			var before := _board.shot.duplicate(true)
			# 選択順、押下、右端、差、Shift、実機の終了コマを含む区間。
			var cases := [
				["AB","A",false,20,false,[120,179],[120,229]],
				["AB","B",false,20,false,[120,179],[120,229]],
				["AB","A",true,-20,false,[100,159],[130,159]],
				["AB","B",true,-20,false,[100,159],[130,159]],
				["BA","A",false,20,false,[150,179],[150,229]],
				["BA","A",true,-20,false,[100,209],[130,209]],
				["B","A",false,20,false,[100,179],[150,229]],
				["AB","A",false,20,true,[120,199],[120,219]],
				["AB","A",true,-20,true,[80,159],[60,159]],
				["BA","A",false,-20,true,[110,189],[110,209]],
				["AB","A",false,90,false,[179,179],[179,229]],
				["AB","A",true,-90,false,[100,100],[130,130]],
				["AB","A",true,-90,true,[21,100],[1,100]]]
			if same:
				cases = [
					["AB","A",false,20,false,[120,179],[180,289]],
					["AB","A",true,-20,false,[100,159],[230,230]],
					["AB","A",false,20,true,[120,199],[200,259]],
					["AB","A",true,-20,true,[80,159],[160,219]],
					["BA","A",false,20,true,[170,249],[250,309]],
					["BA","A",false,-70,true,[100,179],[180,239]]]
			var arow := Board.KeyTools.track_index(before,"A")
			var brow := Board.KeyTools.track_index(before,"B")
			for data in cases:
				_click(_point(1,350.0/60),false)
				for id in data[0]:
					_click(_point(1,140.0/60) if id=="A" else _point(b.layer,(b.start+b.end)*0.5))
				var held: Dictionary = before.tracks[arow if data[1]=="A" else brow]
				var from := _point(held.layer,held.end if data[2] else held.start)+Vector2(-1 if data[2] else 1,0)
				var to := from+Vector2(data[3],0)
				var tag := str([size,same,data])
				_button(from,true,false,false,data[4])
				_move(to,data[4])
				_check(_board.shot==before,"未確定 "+tag)
				for i in [arow,brow]:
					_check(_frames(_timeline._edge_preview.get(i,before.tracks[i]))==data[5 if i==arow else 6],"案内 "+tag)
				if not same and data[0]=="AB" and data[1]=="A" and data[3]==20:
					await RenderingServer.frame_post_draw
					var path := OS.get_environment("VAHREN_BAND_CAPTURE")
					if not path.is_empty():
						var rect := Rect2i(_timeline.global_position,Vector2i(428,105))
						root.get_texture().get_image().get_region(rect).save_png(path.replace(".png","-%d-%d.png"%[size.y,int(data[4])]))
				_button(to,false,false,false,data[4])
				await process_frame
				var after := _board.shot.duplicate(true)
				_check(_frames(after.tracks[arow])==data[5] and _frames(after.tracks[brow])==data[6],"確定 "+tag+" 実測 "+str([_frames(after.tracks[arow]),_frames(after.tracks[brow])]))
				_check(_board.undo_edit() and _board.shot==before,"取消 "+tag)
				_check(_board.redo_edit() and _board.shot==after,"再実行 "+tag)
				_board.undo_edit()
				await process_frame
		for shift in [false,true]:
			var parts := Board.Cuts.split_track({"duration":5.0,"layer_order":"free","tracks":[_item("A",1,100,180)]},0,140.0/60,"B")
			parts.shot.tracks[1].layer = 2
			_board.edit_shot(parts.shot.duplicate(true))
			await process_frame
			await process_frame
			_timeline.set_scale_level(18)
			_timeline.scroll_to_time(0)
			await process_frame
			var original := _board.shot.duplicate(true)
			_click(_point(1,120.0/60))
			_click(_point(2,160.0/60))
			var edge := _point(1,140.0/60)-Vector2.RIGHT
			var goal := edge+Vector2(20,0)
			_button(edge,true,false,false,shift)
			_move(goal,shift)
			_button(goal,false,false,false,shift)
			await process_frame
			var items: Array = _board.shot.tracks
			var label := str([size,shift])
			_check(_frames(items[0])==[120 if shift else 100,159] and _frames(items[1])==[120 if shift else 140,159],"分割片の端 "+label+str([_frames(items[0]),_frames(items[1])]))
			_check(items[0].split_group=="A" and items[1].split_group!="A" and items[1].get("motion_origin_id")=="A" and Board.Cuts.validate(_board.shot).is_empty(),"分割片の同時再生 "+label)
			_check(_board.undo_edit() and _board.shot==original,"分割片の取消 "+label)
		var base := Board.Cuts.split_track({"duration":5.0,"layer_order":"free","tracks":[_item("A",1,100,180),_item("C",3,100,140)]},0,140.0/60,"B")
		base.shot.tracks[1].layer = 2
		base.shot.tracks[1].start = 200.0/60
		base.shot.tracks[1].end = 240.0/60
		for track: Dictionary in base.shot.tracks:
			track.kind = "portrait"
			track.source = "../../art/codex_v1/preview/grassland/grassland_01.png"
		base.shot.tracks[2].clip_base = "A"
		_check(Board.Cuts.validate(base.shot).is_empty(),"共有土台の初期状態 "+Board.Cuts.validate(base.shot))
		_board.edit_shot(base.shot.duplicate(true))
		await process_frame
		_timeline.set_scale_level(18)
		_timeline.scroll_to_time(0)
		await process_frame
		_click(_point(1,120.0/60))
		_click(_point(2,220.0/60))
		var handle := _point(1,140.0/60)-Vector2.RIGHT
		var dest := handle+Vector2(40,0)
		_button(handle,true,false,false,true)
		_move(dest,true)
		_check(_frames(_timeline._edge_preview.get(1,_board.shot.tracks[1]))==[180,219],"土台の案内")
		_button(dest,false,false,false,true)
		await process_frame
		var pair: Array = _board.shot.tracks
		_check(_frames(pair[0])==[140,179] and _frames(pair[1])==[180,219] and pair[1].split_group=="A" and Board.Cuts.validate(_board.shot).is_empty(),"共有土台の端 "+str(pair))
	var sound := AudioStreamWAV.new()
	sound.format = AudioStreamWAV.FORMAT_8_BITS
	sound.mix_rate = 12000
	var samples := PackedByteArray()
	samples.resize(12000)
	sound.data = samples
	var canvas := _board._canvas
	var main := _item("main",1,100,140)
	main.midpoints = [20.0/60]
	var audio := _item("sound",2,100,140)
	audio.kind = "audio"
	audio.source = "one.wav"
	_board.edit_shot({"duration":5.0,"layer_order":"free","tracks":[main,audio]})
	canvas._sounds[canvas.Rig.image_path(canvas.SOURCE_BASE,"one.wav")] = sound
	_board._ctrl_bands = true
	_board._band_selection.assign({"main":true,"sound":true})
	var selected := preload("res://scripts/strategy/cutscene_selected_edges.gd").new()
	selected.begin(_board,{})
	var resize := selected.plan(_board,false,60.0/60,false,60.0)
	_check(_frames(resize.preview[1])==[100,159],"音声の末尾 "+str(resize.preview[1]))
	var trim := selected.plan(_board,true,35.0/60,false,60.0)
	_check(_frames(trim.preview[0])==[119,139],"中間点の手前")
	_board.shot.tracks[1].locked = true
	_check(selected.plan(_board,true,0.1,true,60.0).is_empty(),"ロック時はまとめて保護")
	_board.free()
	print("複数端 成功 ",_passed," 失敗 ",_failed)
	quit(int(_failed>0))
