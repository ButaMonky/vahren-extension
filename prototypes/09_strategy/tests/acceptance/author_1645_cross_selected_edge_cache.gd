extends "res://tests/acceptance/author_band_trim_inspector_reuse.gd"

const TimeUnits := preload("res://scripts/strategy/cutscene_time_units.gd")

func _run()->void:
	root.mode=Window.MODE_WINDOWED
	root.gui_embed_subwindows=true
	root.size=Vector2i(1366,768) if not OS.get_cmdline_user_args().has("--narrow") else Vector2i(1080,720)
	root.content_scale_size=root.size
	var fit:=root.get_node_or_null("ScreenFit")
	if fit!=null and root.size_changed.is_connected(fit.fit):root.size_changed.disconnect(fit.fit)
	var probe:=MeteredBoard.new()
	_board=probe
	root.add_child(_board)
	_board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_timeline=_board._timeline
	var rows: Array[Dictionary]=[]
	for mode in ["same","cold","warm","warm","warm","warm","warm","stale_text","stale_layout","warm_click"]:
		var result:=await sample(probe,mode)
		rows.append(result)
		print("TRIM1645 ",JSON.stringify(result))
	_board.free()
	await process_frame
	var ok:=rows.size()==10 and rows.all(func(x):return x.get("ok",false))
	print("TRIM1645 valid=",ok)
	quit(int(not ok))

func sample(probe:MeteredBoard,mode:String)->Dictionary:
	var tracks:Array[Dictionary]=[_track("target",1,2.0,4.0),_track("other",2,0.0,8.0)]
	_board._settings_open=true
	_board.edit_shot({"duration":12.0,"layer_order":"free","tracks":tracks})
	_board.select_track(0)
	var old_text_node := _board.find_child("TextBody",true,false) as TextEdit
	var prior_text_id := old_text_node.get_instance_id() if old_text_node != null else 0
	if mode != "same":
		_board.select_track(1)
	probe._last_input_msec=Time.get_ticks_msec()
	var split:=_board.find_child("StoryTimelineSplit",true,false) as VSplitContainer
	if split==null:return {"missing":"split"}
	split.split_offset=-260
	await process_frame
	await process_frame
	_timeline.set_scale_level(18)
	_timeline.scroll_to_time(0.0)
	_timeline.move_adjacent=false
	_timeline.snap_objects=false
	_timeline.focus_on_click=true
	_timeline.preview_click=_timeline.PreviewClick.OFF
	_timeline.snap_cursor=false
	_board.seek(2.75)
	for i in 8:await RenderingServer.frame_post_draw
	var idle:Array[float]=[]
	for i in 10:
		var mark:=Time.get_ticks_usec()
		await RenderingServer.frame_post_draw
		idle.append((Time.get_ticks_usec()-mark)/1000.0)
	var from:=_point(1,4.0)+Vector2(-1,0)
	var to:=from if mode=="warm_click" else (_point(1,4.35)+Vector2(-1,0))
	var hist:int=_board.get_edit_history().position
	var before_selected:String=String(_board._current().get("id"))
	var press:=Time.get_ticks_usec()
	_button(from,true,false)
	var cpu_press:float=(Time.get_ticks_usec()-press)/1000.0
	var hit:bool=String(_timeline._band_id)=="target"
	var dragframes:Array[float]=[]
	var dragcpu:Array[float]=[]
	for i in range(1,9):
		await RenderingServer.frame_post_draw
		var mark:=Time.get_ticks_usec()
		_motion(from.lerp(to,float(i)/8.0),false)
		dragcpu.append((Time.get_ticks_usec()-mark)/1000.0)
		await RenderingServer.frame_post_draw
		dragframes.append((Time.get_ticks_usec()-mark)/1000.0)
	await RenderingServer.frame_post_draw
	if mode == "cold":
		probe._inspector_cache.forget("target")
	elif mode == "stale_text":
		_board.shot.tracks[0].properties.text="target refreshed"
	elif mode == "stale_layout":
		_board.shot.tracks[1].end=7.5
	var ready_before:bool=probe._inspector_cache.ready_for(_board,_board.shot.tracks[0])
	var layout_before:int=probe._inspector_cache.layout_key(_board)
	var model_before: Dictionary=_board.shot.tracks[0].duplicate(true)
	var shot_before: Dictionary=_board.shot.duplicate(true)
	probe._begin_meter()
	var release:=Time.get_ticks_usec()
	_button(to,false,false)
	var cpu:float=(Time.get_ticks_usec()-release)/1000.0
	probe.meter=false
	await RenderingServer.frame_post_draw
	var release_frame:float=(Time.get_ticks_usec()-release)/1000.0
	var at:float=_board.shot.tracks[0].end
	var hist_delta:int=_board.get_edit_history().position-hist
	var preview_time:float=_board.time
	var rebuilt_body := _board.find_child("TextBody",true,false) as TextEdit
	var time_field := _board.find_child("StoryTrackEnd",true,false) as SpinBox
	var start_field := _board.find_child("StoryTrackStart",true,false) as SpinBox
	var frame_field: SpinBox = time_field.get_meta("frames_field",null) if time_field != null else null
	var field_ok := time_field != null and absf(time_field.value-at)<0.001 and start_field != null \
		and is_equal_approx(start_field.value,2.0) and frame_field != null \
		and is_equal_approx(frame_field.value,float(TimeUnits.to_frames(at)))
	var text_ok := rebuilt_body != null and rebuilt_body.text==String(model_before.properties.text)
	var id_after := rebuilt_body.get_instance_id() if rebuilt_body!=null else 0
	var ready_expected:=mode in ["warm","warm_click"]
	var model_expected:=4.0 if mode=="warm_click" else 4.35
	var history_expected:=0 if mode=="warm_click" else 1
	var selected_expected := "target" if mode=="same" else "other"
	var geometry_ok: bool = hit and absf(at-model_expected)<0.03 and hist_delta==history_expected \
		and before_selected==selected_expected and String(_board._current().get("id"))=="target" \
		and ready_before==ready_expected and is_equal_approx(preview_time,2.75) and field_ok and text_ok \
		and _board.shot.tracks[1]==shot_before.tracks[1]
	var rebuilds: int = probe.c.get("rebuild",0)
	var exclusive_us: int = probe.ticks.get("inspector_fields",{}).get("exclusive_us",-1)
	var reuse_ok: bool = (prior_text_id==id_after)==(mode in ["same","warm","warm_click"]) \
		and rebuilds==int(mode in ["cold","stale_text","stale_layout"])
	var enter_ok := true
	var history_views: Array[Dictionary] = []
	if geometry_ok and mode == "warm":
		var shot_after: Dictionary = _board.shot.duplicate(true)
		enter_ok = start_field != null and is_equal_approx(start_field.value, 2.0)
		enter_ok = enter_ok and await enter_seconds(time_field, "5.0")
		enter_ok = enter_ok and is_equal_approx(_board.shot.tracks[0].end, 5.0) and _board.shot.tracks[1] == shot_after.tracks[1]
		enter_ok = enter_ok and _board.get_edit_history().position == hist + 2
		enter_ok = enter_ok and _board.undo_edit() and _board.shot == shot_after
		history_views.append(current_view())
		enter_ok = enter_ok and _board.undo_edit() and _board.shot == shot_before
		history_views.append(current_view())
		enter_ok = enter_ok and _board.redo_edit() and _board.shot == shot_after
		history_views.append(current_view())
		var start_after_redo := _board.find_child("StoryTrackStart",true,false) as SpinBox
		enter_ok = enter_ok and start_after_redo != null and await enter_seconds(start_after_redo,"2.5")
		enter_ok = enter_ok and is_equal_approx(_board.shot.tracks[0].start,2.5) \
			and is_equal_approx(_board.shot.tracks[0].end,4.35) and _board.shot.tracks[1] == shot_after.tracks[1]
	# Measured on the unmodified current base: Undo the field, Undo the trim, Redo the trim.
	if mode == "warm":
		enter_ok = enter_ok and history_views == [
			{"selected":"target","time":2.75},
			{"selected":"other","time":2.75},
			{"selected":"target","time":2.75},
		]
	var ok: bool = geometry_ok and reuse_ok and enter_ok
	return {"mode":mode,"preselection":before_selected,"ready_before":ready_before,"ready_expected":ready_expected,
		"layout_changed":layout_before!=probe._inspector_cache.layout_key(_board),"same_body_widget":prior_text_id==id_after,
		"idle_max_ms":idle.max(),"held_cpu_max_ms":dragcpu.max(),"held_next_frame_max_ms":dragframes.max(),
		"press_cpu_ms":cpu_press,"release_cpu_ms":cpu,"release_first_draw_ms":release_frame,"history":hist_delta,
		"inspector_exclusive_us":exclusive_us,
		"geometry_ok":geometry_ok,"history_views":history_views,"enter_ok":enter_ok,"preview_time":preview_time,"end":at,"field_ok":field_ok,"text_ok":text_ok,"rebuilds":rebuilds,"ok":ok}

func current_view() -> Dictionary:
	return {"selected":String(_board._current().get("id","")),"time":_board.time}


func enter_seconds(field: SpinBox, value: String) -> bool:
	var input := field.get_line_edit()
	input.grab_focus()
	await process_frame
	if not input.has_focus():
		return false
	var shot_before: Dictionary = _board.shot.duplicate(true)
	var view_before: Dictionary = current_view()
	var history_before: int = _board.get_edit_history().position
	input.text = value
	await process_frame
	if _board.shot != shot_before or current_view() != view_before or _board.get_edit_history().position != history_before:
		return false
	for pressed in [true, false]:
		var key := InputEventKey.new()
		key.keycode = KEY_ENTER
		key.pressed = pressed
		root.push_input(key, true)
	await process_frame
	return true
