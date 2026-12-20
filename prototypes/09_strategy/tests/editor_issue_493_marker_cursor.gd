extends SceneTree
const Board := preload("res://scripts/strategy/cutscene_editor.gd")
func _initialize()->void:
	go.call_deferred()
func go()->void:
	var board:=Board.new()
	root.add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var failures:=0
	var total:=0
	for size in [Vector2i(1920,1080),Vector2i(1366,768)]:
		root.size=size
		board.edit_shot({"duration":8.0,"markers":[{"name":"memo","time":2.0,"kind":"memo"},{"name":"wait","time":5.0,"kind":"stop"},{"name":"locked","time":7.0,"kind":"memo","locked":true}],"tracks":[{"id":"txt","kind":"text","start":0.3,"end":7.0,"properties":{"text":"sample"}}]})
		board.seek(0.5)
		await settle()
		var t:Control=board._timeline
		var y:float=(t.MARKER_TOP+t.HEADER)/2.0+t._scroll_y()
		var tx:=t.get_global_transform_with_canvas()
		for data in [[0,2.0,3.0],[1,5.0,6.0]]:
			var index:int=data[0]
			var from:Vector2=tx*Vector2(t.pixel(data[1]),y)
			var into:Vector2=tx*Vector2(t.pixel(data[2]),y)
			var blank:Vector2=tx*Vector2(t.pixel(7.7),y)
			var handle:Vector2=tx*Vector2(t.pixel(board.time),t.MARKER_TOP/2+t._scroll_y())
			move(blank)
			var arrow:=Input.get_current_cursor_shape()
			move(handle)
			var seek:=Input.get_current_cursor_shape()
			move(from)
			var hit:=root.gui_get_hovered_control()==t
			var hover:=Input.get_current_cursor_shape()
			var undo_before:int=board.get_edit_history().labels.size()
			var tracks: Array = board.shot.tracks.duplicate(true)
			button(from,true)
			var picked:bool=t.marker_drag==index
			move(into,true)
			var during:=Input.get_current_cursor_shape()
			button(into,false)
			await settle()
			var at:float=board.shot.markers[index].time
			move(t.get_global_transform_with_canvas()*Vector2(t.pixel(at),(t.MARKER_TOP+t.HEADER)/2.0+t._scroll_y()))
			# Read the cursor and the hit target of this exact motion event.
			var release_hit := root.gui_get_hovered_control() == t
			var final:=Input.get_current_cursor_shape()
			var valid:bool=hit and picked and absf(at-float(data[2]))<0.04 and board.get_edit_history().labels.size()==undo_before+1
			var checks: Array[bool] = [arrow==Input.CURSOR_ARROW, seek==Input.CURSOR_HSIZE,
				hover==Input.CURSOR_MOVE, during==Input.CURSOR_DRAG, release_hit and final==Input.CURSOR_MOVE,
				valid and board.shot.tracks==tracks]
			for passed in checks: failures += int(not passed)
			total += checks.size()
			print("MARK493 ",size," idx=",index," blank/seek/hover/held/release=",[arrow,seek,hover,during,final]," moved=",at," selected=",picked," valid=",valid)
		var locked: Vector2 = tx*Vector2(t.pixel(7.0),y)
		move(locked)
		var locked_cursor:=Input.get_current_cursor_shape()
		button(locked,true)
		var locked_started: bool = t.marker_drag>=0
		button(locked,false)
		failures += int(locked_cursor != Input.CURSOR_HSIZE or locked_started or not is_equal_approx(float(board.shot.markers[2].time),7.0))
		total += 1
	board.queue_free()
	await process_frame
	print("MARK493 checks=",total-failures,"/",total)
	quit(int(failures>0))
func move(point:Vector2,held:=false)->void:
	var e:=InputEventMouseMotion.new()
	e.position=point
	e.global_position=point
	e.button_mask=MOUSE_BUTTON_MASK_LEFT if held else 0
	root.push_input(e,true)
func button(point:Vector2,down:bool)->void:
	var e:=InputEventMouseButton.new()
	e.position=point
	e.global_position=point
	e.button_index=MOUSE_BUTTON_LEFT
	e.button_mask=MOUSE_BUTTON_MASK_LEFT if down else 0
	e.pressed=down
	root.push_input(e,true)
func settle()->void:
	for i in 5:await process_frame
	await RenderingServer.frame_post_draw
