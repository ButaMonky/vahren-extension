extends "res://tests/editor_issue_1645_selected_edges.gd"


func _send_key(code: Key, down: bool, shift: bool, ctrl: bool) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.pressed = down
	event.shift_pressed = shift
	event.ctrl_pressed = ctrl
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
	for size in [Vector2i(1920,1080),Vector2i(1366,768)]:
		root.size = size
		root.content_scale_size = size
		_board.edit_shot({"duration":380.0/60,"layer_order":"free","tracks":[_item("A",1,100,180),_item("B",2,130,230),_item("C",1,320,380)]})
		await process_frame
		await process_frame
		_timeline.set_scale_level(18)
		_timeline.scroll_to_time(0)
		await process_frame
		var before := _board.shot.duplicate(true)
		# 複数、右端、修飾キー、先にマウスで送る量、左右、終了を含むコマ範囲。
		for data in [
			[false,false,KEY_NONE,0,KEY_RIGHT,[102,179],[130,229]],
			[false,false,KEY_SHIFT,0,KEY_RIGHT,[102,181],[130,229]],
			[false,true,KEY_SHIFT,0,KEY_RIGHT,[102,181],[130,229]],
			[false,false,KEY_SHIFT,8,KEY_RIGHT,[110,189],[130,229]],
			[true,false,KEY_NONE,0,KEY_RIGHT,[102,179],[102,229]],
			[true,false,KEY_SHIFT,0,KEY_RIGHT,[102,181],[102,201]],
			[true,true,KEY_SHIFT,0,KEY_RIGHT,[102,181],[82,181]],
			[true,false,KEY_SHIFT,8,KEY_RIGHT,[110,189],[110,209]],
			[false,false,KEY_CTRL,0,KEY_RIGHT,[102,179],[130,229]],
			[false,true,KEY_CTRL,0,KEY_RIGHT,[100,181],[130,229]],
			[true,false,KEY_CTRL,0,KEY_RIGHT,[102,179],[102,229]],
			[true,true,KEY_CTRL,0,KEY_RIGHT,[100,181],[130,181]],
			[false,false,KEY_SHIFT,0,KEY_LEFT,[98,177],[130,229]],
			[true,true,KEY_SHIFT,0,KEY_LEFT,[98,177],[78,177]],
			[true,false,KEY_CTRL,0,KEY_LEFT,[98,179],[98,229]]]:
			_click(_point(1,350.0/60),false)
			if data[0]:
				_click(_point(1,140.0/60))
				_click(_point(2,180.0/60))
			_board.seek(22.0/60)
			var at := _point(1,(179.0 if data[1] else 101.0)/60)
			var shift: bool = data[2]==KEY_SHIFT
			var ctrl: bool = data[2]==KEY_CTRL
			_button(at,true,false,false,shift and data[4]==KEY_RIGHT)
			if ctrl or shift:
				_send_key(data[2],true,shift,ctrl)
			if data[3]:
				at.x += data[3]
				_move(at,shift)
			for j in 2:
				_send_key(data[4],true,shift,ctrl)
				_send_key(data[4],false,shift,ctrl)
			var keep_shift: bool = shift and data[4]==KEY_RIGHT
			if ctrl or (shift and not keep_shift):
				_send_key(data[2],false,false,false)
			var tag := str([size,data])
			_check(_board.shot==before,"押下中 "+tag)
			_check([roundi(_timeline._band_guide[0]*60),roundi(_timeline._band_guide[1]*60)-1]==data[5],"案内 "+tag)
			if data[0] and data[1] and data[4]==KEY_RIGHT:
				await RenderingServer.frame_post_draw
				var path := OS.get_environment("VAHREN_BAND_CAPTURE")
				if not path.is_empty():
					var rect := Rect2i(_timeline.global_position,Vector2i(428,96))
					root.get_texture().get_image().get_region(rect).save_png(path.replace(".png","-%d-%d.png"%[size.y,int(shift)]))
			_button(at,false,false,false,keep_shift)
			var after := _board.shot.duplicate(true)
			var actual := {}
			for track: Dictionary in after.tracks:
				actual[track.id] = _frames(track)
			_check(actual=={"A":data[5],"B":data[6],"C":[320,379]},"確定 "+tag+str(actual))
			_check(roundi(_board.time*60)==22,"再生位置 "+tag)
			_check(_board.undo_edit() and _board.shot==before,"取消 "+tag)
			_check(_board.redo_edit() and _board.shot==after,"再実行 "+tag)
			_board.undo_edit()
			await process_frame
	_board.free()
	print("端のキー操作 成功 ",_passed," 失敗 ",_failed)
	quit(int(_failed>0))
