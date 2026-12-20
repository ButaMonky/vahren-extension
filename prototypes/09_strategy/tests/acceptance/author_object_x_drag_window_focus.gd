extends "res://tests/editor_cutscene_property_panel.gd"
func _watch_count() -> int:
	var count:=0
	for entry in root.focus_exited.get_connections():
		var callable: Callable = entry.callable
		if callable.get_method() == &"_finish_figure_x_embedded_drag":
			count += 1
	return count

func _watcher_cases(popup: AcceptDialog) -> Dictionary:
	await process_frame
	await process_frame
	var stock: Dictionary = _work.shot.duplicate(true)
	_work.edit_shot(stock)
	_work.select_track(0)
	_work.seek(1.25)
	await process_frame
	await process_frame
	var x := _field("x")
	var y := _field("y")
	var xb: Control=x.get("bar")
	var at := xb.get_global_transform_with_canvas()*Vector2(25,10)
	var e := InputEventMouseButton.new()
	e.button_index=MOUSE_BUTTON_LEFT
	e.pressed=true
	e.position=at
	e.global_position=at
	root.push_input(e,true)
	var before_other := _watch_count()
	_work._pointer_edit_input(e,y)
	var after_other := _watch_count()
	var y_is_owner: bool = _work._pointer_owner == y
	_work._finish_current_gesture()
	_mouse(at,false,false,false,false)
	await process_frame
	_work.edit_shot(stock.duplicate(true))
	_work.select_track(0)
	_work.seek(1.25)
	await process_frame
	await process_frame
	x=_field("x")
	xb=x.get("bar")
	at=xb.get_global_transform_with_canvas()*Vector2(25,10)
	var events: Array[int]=[]
	root.focus_exited.connect(func(): events.append(_watch_count()))
	_mouse(at,true,false,false,false)
	_slider_motion(at+Vector2(18,0))
	var before_free := _watch_count()
	var hist: int = _history()
	popup.popup_centered(Vector2i(310,150))
	var owned_focus := popup.has_focus()
	x.free()
	var after_free := _watch_count()
	await process_frame
	await process_frame
	var hist_delta := _history()-hist
	popup.hide()
	await process_frame
	await process_frame
	popup.popup_centered(Vector2i(310,150))
	await process_frame
	await process_frame
	popup.hide()
	await process_frame
	return {"start":[before_other,after_other,y_is_owner],"free":[before_free,after_free,_watch_count(),hist_delta,owned_focus],"focus":events}


func _run() -> void:
	root.mode=Window.MODE_WINDOWED
	root.gui_embed_subwindows=true
	var fit := root.get_node("ScreenFit")
	if root.size_changed.is_connected(fit.fit): root.size_changed.disconnect(fit.fit)
	root.size=Vector2i(1920,1080)
	root.content_scale_size=root.size
	_work=Workbench.new()
	root.add_child(_work)
	_work.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var figure := {"id":"shape","kind":_work.Cuts.FRAME_CLIP,"layer":1,"start":0.0,"end":4.0,
		"figure":{"type":"円","rounded":false},"properties":{"x":960.0,"y":540.0,"scale":1.0,"figure_size":100.0}}
	_shot={"duration":4.0,"layer_order":"free","tracks":[figure]}
	_work.edit_shot(_shot)
	_work.select_track(0)
	_work.seek(1.25)
	await process_frame
	await process_frame
	var entry := _field("x")
	if entry == null:
		quit(3)
		return
	var bar: Control=entry.get("bar")
	var slider := entry
	var at:=bar.get_global_transform_with_canvas()*Vector2(25,10)
	var fails := 0
	var pre_model: Dictionary = _work.shot.duplicate(true)
	var hist_pre: int = _history()
	var ordinary_base := await _rgb(bar)
	_mouse(at,true,false,false,false)
	_slider_motion(at+Vector2(20,0))
	var ordinary_held := await _rgb(bar)
	_mouse(at+Vector2(20,0),false,false,false,false)
	await process_frame
	var ordinary_release := await _rgb(_field("x").get("bar"))
	var hist_delta := _history() - hist_pre
	var edited_model: Dictionary = _work.shot.duplicate(true)
	var undo_ok: bool = _work.undo_edit() and _work.shot == pre_model and _work.redo_edit() and _work.shot == edited_model and _work.undo_edit() and _work.shot == pre_model
	if hist_delta != 1 or not undo_ok: fails += 1
	print("S2336_ORDINARY ",JSON.stringify({"colors":[ordinary_base,ordinary_held,ordinary_release],"hist_delta":hist_delta,"undo":undo_ok}))
	await process_frame
	entry = _field("x")
	bar = entry.get("bar")
	slider = entry
	at = bar.get_global_transform_with_canvas()*Vector2(25,10)

	var focus := {"root_off":0,"popup_on":0,"popup_release":0,"cancel":0}
	root.focus_exited.connect(func(): focus.root_off += 1)
	var popup := AcceptDialog.new()
	popup.visible=false
	popup.transient=true
	popup.exclusive=true
	popup.title="Isolated focus sentinel"
	popup.focus_entered.connect(func(): focus.popup_on += 1)
	popup.window_input.connect(func(e:InputEvent):
		if e is InputEventMouseButton and not e.pressed: focus.popup_release += 1)
	popup.canceled.connect(func(): focus.cancel += 1)
	root.add_child(popup)
	var popup_before: Dictionary = _work.shot.duplicate(true)
	var popup_hist: int = _history()
	var before:=await _rgb(bar)
	_mouse(at,true,false,false,false)
	_slider_motion(at+Vector2(20,0))
	var held_color:=await _rgb(bar)
	var during:=_number_at("x")
	var before_focus: bool = slider.get("held")
	popup.popup_centered(Vector2i(320,160))
	await process_frame
	await process_frame
	var evt := InputEventMouseButton.new()
	evt.button_index=MOUSE_BUTTON_LEFT
	evt.position=Vector2(popup.position)+Vector2(40,40)
	evt.pressed=false
	root.push_input(evt,true)
	await process_frame
	var actual_focus:=popup.has_focus()
	var esc := InputEventKey.new()
	esc.keycode=KEY_ESCAPE
	esc.pressed=true
	root.push_input(esc,true)
	await process_frame
	var closed_by_escape := not popup.visible
	if popup.visible: popup.hide()
	await process_frame
	await process_frame
	var after_bar: Control=_field("x").get("bar")
	var returned:=await _rgb(after_bar)
	var after_focus: bool=_field("x").get("held")
	var no_buttons := InputEventMouseMotion.new()
	no_buttons.position=at+Vector2(33,0)
	no_buttons.button_mask=0
	root.push_input(no_buttons,true)
	await process_frame
	var drift:=_number_at("x")
	var ghost_model: Dictionary = _work.shot.duplicate(true)
	var retained_history: int = _history() - popup_hist
	if not before_focus or after_focus or not actual_focus or not closed_by_escape or focus.root_off != 1 or focus.popup_on != 1 or focus.popup_release != 1 or focus.cancel != 1 or not is_equal_approx(during,drift) or retained_history != 1: fails += 1
	var cleanup_pos:=at+Vector2(33,0)
	_mouse(cleanup_pos,false,false,false,false)
	await process_frame
	var final_bar: Control=_field("x").get("bar")
	var final_color:=await _rgb(final_bar)
	print("S2336_WINDOW ",JSON.stringify({"focus":focus,"actual_focus":actual_focus,"closed_by_escape":closed_by_escape,"held_begin":before_focus,"held_return":after_focus,"colors":[before,held_color,returned,final_color],"dragged":during,"after_motion_no_button":drift,"history":_history()}))
	if _work.shot != ghost_model or _history()-popup_hist != retained_history or not _work.undo_edit() or _work.shot != popup_before or not _work.redo_edit() or _work.shot != ghost_model: fails += 1
	await process_frame
	await process_frame
	var last_gesture: int = _work._pointer_gesture
	var settled_model: Dictionary = _work.shot.duplicate(true)
	var settled_history: int = _history()
	var x_field := _field("x")
	var x_bar: Control = x_field.get("bar")
	var x_at := x_bar.get_global_transform_with_canvas()*Vector2(25,10)
	var peer := LineEdit.new()
	peer.position=Vector2(100,140)
	root.add_child(peer)
	await process_frame
	var hover := InputEventMouseMotion.new()
	hover.position=x_at
	hover.global_position=x_at
	root.push_input(hover,true)
	_mouse(x_at,true,false,false,false)
	var new_gesture: int = _work._pointer_gesture
	print("1625_NEW_BEFORE ",last_gesture," -> ",new_gesture," held=",x_field.get("held")," owner=",_work._pointer_owner==x_field)
	peer.grab_focus()
	_work._finish_pointer_edit(last_gesture)
	if _work.has_method("_finish_figure_x_embedded_drag"):
		var other := _field("y")
		var bound: Array = _work._pointer_embed_exit.get_bound_arguments()
		var owner_arg: Variant = other.get_instance_id() if not bound.is_empty() and bound[0] is int else other
		var window_arg: Variant = root.get_instance_id() if owner_arg is int else root
		_work.call("_finish_figure_x_embedded_drag",owner_arg,window_arg,new_gesture)
	await process_frame
	print("1625_NEW_AFTER ",_work._pointer_gesture," held=",x_field.get("held")," owner=",_work._pointer_owner==x_field," focus=",root.gui_get_focus_owner()==peer)
	var new_survived: bool = x_field.get("held") and _work._pointer_owner==x_field and new_gesture!=last_gesture
	popup.popup_centered(Vector2i(320,160))
	await process_frame
	await process_frame
	var zero_stopped: bool = not x_field.get("held") and _work._pointer_owner==null
	popup.hide()
	await process_frame
	await process_frame
	var zero_edit: bool = _work.shot==settled_model and _history()==settled_history and not x_field.get("editing")
	var old_release := InputEventMouseButton.new()
	old_release.button_index=MOUSE_BUTTON_LEFT
	old_release.position=x_at
	old_release.pressed=false
	root.push_input(old_release,true)
	await process_frame
	if not new_survived or not zero_stopped or not zero_edit or _history()!=settled_history: fails += 1
	peer.queue_free()
	if not zero_stopped:
		_work._finish_current_gesture()
	x_field = _field("x")
	x_field.call("_edit")
	var edit := (x_field as SpinBox).get_line_edit()
	var value_before_direct := _number_at("x")
	edit.text="123456"
	var direct_esc := InputEventKey.new()
	direct_esc.keycode=KEY_ESCAPE
	direct_esc.pressed=true
	root.push_input(direct_esc,true)
	await process_frame
	var direct_ok := is_equal_approx(_number_at("x"),value_before_direct) and _history()==settled_history and not edit.has_focus()
	var y_field := _field("y")
	var y_bar: Control = y_field.get("bar")
	var y_at := y_bar.get_global_transform_with_canvas()*Vector2(25,10)
	_mouse(y_at,true,false,false,false)
	_slider_motion(y_at+Vector2(15,0))
	_mouse(y_at+Vector2(15,0),false,false,false,false)
	await process_frame
	var y_ok: bool = _history()==settled_history+1 and _work.undo_edit() and _work.shot==settled_model
	if not direct_ok or not y_ok: fails += 1
	print("1625_NEGATIVES ",JSON.stringify({"new_gesture":new_survived,"zero_stopped":zero_stopped,"zero_history":zero_edit,"direct_esc":direct_ok,"other_axis":y_ok}))

	var watch := await _watcher_cases(popup)
	print("1625_WATCHER ",JSON.stringify(watch))
	if watch.start != [1,0,true] or watch.free != [1,0,0,1,true] or watch.focus != [1,0]: fails += 1
	popup.queue_free()
	_work.queue_free()
	await process_frame
	print("1625_DRAG_FOCUS_RESULT failures=",fails)
	quit(int(fails>0))
func _rgb(bar: Control) -> String:
	await RenderingServer.frame_post_draw
	return root.get_texture().get_image().get_pixelv(Vector2i(bar.get_global_transform_with_canvas()*Vector2(14,4))).to_html(false)
