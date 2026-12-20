# #2444：左伸長でキーの表示時刻だけが動く場合と従来の経路を照合する。
extends "res://tests/editor_issue_1619_band_selection.gd"

class Metered:
	extends "res://scripts/strategy/cutscene_editor.gd"
	var measuring := false
	var builds := 0

	func _rebuild_fields() -> void:
		if measuring:
			builds += 1
		super._rebuild_fields()

func _run() -> void:
	root.size = Vector2i(1366, 768)
	root.content_scale_size = root.size
	var fit := root.get_node_or_null("ScreenFit")
	if fit != null and root.size_changed.is_connected(fit.fit):
		root.size_changed.disconnect(fit.fit)
	var probe := Metered.new()
	_board = probe
	root.add_child(probe)
	_board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_timeline = _board._timeline
	var failed := 0
	for mode: String in ["left_edge_a", "left_edge_b", "left_edge_c", "left_edge_curve", "left_edge_shrink", "key_extend", "shrink"]:
		if not await _observe(probe, mode):
			failed += 1
	_board.queue_free()
	await process_frame
	print("EDGE2444_RESULT ",7-failed,"/7")
	quit(int(failed > 0))

func _observe(probe: Metered, mode: String) -> bool:
	var a := {"id":"target","kind":"text","layer":1,"start":2.0,"end":4.0,"properties":{"text":"帯A"},"keys":{}}
	var b := {"id":"other","kind":"text","layer":1,"start":4.0 if mode=="joined" else 6.0,"end":8.0,"properties":{"text":"帯B"}}
	var axis := "y" if mode=="y_key" else "x"
	a.keys = {axis:[[0.25,100.0],[2.15 if mode=="hidden_key" else 1.75,300.0]]}
	if mode=="grouped":
		a["band_group"]="対照の組"
		b["band_group"]="対照の組"
	_board.edit_shot({"duration":10.0,"layer_order":"free","tracks":[a,b]})
	_board._settings_open = true
	_board.select_track(1 if mode=="other" else 0)
	var split := _board.find_child("StoryTimelineSplit",true,false) as VSplitContainer
	split.split_offset = -260
	await process_frame
	await process_frame
	_timeline.set_scale_level(18)
	_timeline.scroll_to_time(0.0)
	_timeline.move_adjacent = true
	_timeline.snap_objects = false
	_timeline.focus_on_click = true
	_timeline.preview_click = _timeline.PreviewClick.OFF
	_timeline.snap_cursor = false
	_board.seek(0.6)
	await process_frame
	if mode in ["open_curve", "left_edge_curve"]:
		_board._curve_panel.bind_curve(axis)
	var before_keys := _board.find_child("StoryTextKeyList",true,false) as OptionButton
	var before_count:int=before_keys.item_count if before_keys else -1
	var original:Dictionary=_board._current()
	var field := _board.find_child("StoryTrackEnd",true,false) as SpinBox
	if field == null:
		print("EDGE2444_SETUP missing timing field ", mode)
		return false
	var field_id := field.get_instance_id()
	var history: int = _board.get_edit_history().position
	var before: Dictionary = _board.shot.duplicate(true)
	var left := mode.begins_with("left_edge")
	var edge_offset := Vector2(1,0) if left else Vector2(-1,0)
	var p:Vector2 = _point(1,2.0 if left else 4.0)+edge_offset
	var new_start := 2.25 if mode=="left_edge_shrink" else 1.7
	var new_end:=3.85 if mode=="shrink" else 4.3
	var z:Vector2 = _point(1,new_start if left else new_end)+edge_offset
	var stamp := Time.get_ticks_usec()
	_button(p,true,false)
	var press := Time.get_ticks_usec()-stamp
	_motion(z,false)
	var grabbed:bool = _timeline._band_id == "target"
	probe.builds = 0
	probe.measuring = true
	stamp = Time.get_ticks_usec()
	_button(z,false,false)
	var release := Time.get_ticks_usec()-stamp
	probe.measuring = false
	var builds := probe.builds
	if DisplayServer.get_name() == "Windows":
		await RenderingServer.frame_post_draw
	else:
		await process_frame
	var first_paint := Time.get_ticks_usec()-stamp
	var next_field := _board.find_child("StoryTrackEnd",true,false) as SpinBox
	var preserved:bool = next_field != null and next_field.get_instance_id()==field_id
	var left_field := _board.find_child("StoryTrackStart",true,false) as SpinBox
	var expected := before.duplicate(true)
	expected.tracks[0]["start" if left else "end"] = new_start if left else new_end
	var expect_reuse:bool = mode == "key_extend" or (left and mode not in ["left_edge_curve", "left_edge_shrink"])
	var time_and_selection:bool = is_equal_approx(_board.time,0.6) and _board._current().id=="target"
	var active_after:Dictionary=_board._current()
	var identity_ok:bool=is_same(original,active_after) == (mode!="grouped")
	var model_ok:bool = expected==_board.shot and _board.get_edit_history().position==history+1 and identity_ok
	var value_ok:bool = next_field!=null and is_equal_approx(next_field.value,float(expected.tracks[0].end))
	var frames:SpinBox = next_field.get_meta("frames_field", null) as SpinBox if next_field else null
	value_ok = value_ok and frames != null and int(frames.value)==roundi(float(expected.tracks[0].end)*60.0)
	var after_keys := _board.find_child("StoryTextKeyList",true,false) as OptionButton
	value_ok = value_ok and (not left or (left_field != null and is_equal_approx(left_field.value,new_start) and int((left_field.get_meta("frames_field") as SpinBox).value)==roundi(new_start*60.0)))
	var keys_ok:bool = before_count>=0 and after_keys!=null and after_keys.item_count==before_count+int(mode=="hidden_key")
	_board._curve_panel.bind_curve(axis)
	var labels_ok:bool = not left or mode=="left_edge_shrink" or ((after_keys.get_item_text(0).begins_with("1.95") or after_keys.get_item_text(0).begins_with("117")) and (after_keys.get_item_text(1).begins_with("3.45") or after_keys.get_item_text(1).begins_with("207")))
	var curve:Dictionary=_board._curve_panel._curve_model()
	var curve_ok:bool=is_equal_approx(float(curve.get("length",-1)),float(expected.tracks[0].end)-float(expected.tracks[0].start)) and not curve.get("points",[]).is_empty()
	var callback_ok:=false
	var undo_ok:=false
	if next_field!=null:
		next_field.value=4.6
		callback_ok=is_same(active_after,_board._current()) and is_equal_approx(float(_board._current().end),4.6) \
			and _board._current().keys==before.tracks[0].keys and _board.get_edit_history().position==history+2
		undo_ok=_board.undo_edit() and _board.shot==expected and _board.undo_edit() and _board.shot==before \
			and _board.redo_edit() and _board.shot==expected
	var selected_key_ok := true
	if left and mode!="left_edge_shrink":
		var choose := _board.find_child("StoryTextKeyList",true,false) as OptionButton
		if choose==null:
			selected_key_ok = false
		else:
			choose.select(0)
			choose.item_selected.emit(0)
			var key_field := _board.find_child("StoryKeyTime",true,false) as SpinBox
			var k_frame := key_field.get_meta("frames_field",null) as SpinBox if key_field else null
			selected_key_ok = _board.selected_key==0 and is_equal_approx(_board.time,1.95) \
				and key_field!=null and is_equal_approx(key_field.value,1.95) \
				and k_frame!=null and int(k_frame.value)==117 and _board.shot==expected
	var ok:bool = selected_key_ok and grabbed and time_and_selection and model_ok and value_ok and undo_ok and preserved==expect_reuse \
		and keys_ok and curve_ok and callback_ok and labels_ok and (builds==0 if expect_reuse else builds>=1)
	print("KEYED2444 ",mode," ok=",ok," release=",release," paint=",first_paint," builds=",builds,
		" labels=",str(after_keys.get_item_text(0)) if is_instance_valid(after_keys) else "", " grabbed=",grabbed," selection=",time_and_selection," model=",model_ok," timing=",value_ok,
		" undo=",undo_ok," widget=",preserved," key_selection=",selected_key_ok," keys=",keys_ok," curve=",curve_ok," callback=",callback_ok,
		" keycounts=",before_count,"/",after_keys.item_count if is_instance_valid(after_keys) else -1)
	return ok
