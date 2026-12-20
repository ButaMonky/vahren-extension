# #1645：帯本体の横移動の解放を、端の操作とは分けて照合する。
extends "res://tests/editor_issue_1619_band_selection.gd"

class Metered:
	extends "res://scripts/strategy/cutscene_editor.gd"
	var measure := false
	var rebuilds := 0
	func _rebuild_fields() -> void:
		if measure:
			rebuilds += 1
		super._rebuild_fields()

func _run() -> void:
	root.size = Vector2i(1366,768)
	root.content_scale_size = root.size
	var fit := root.get_node_or_null("ScreenFit")
	if fit != null and root.size_changed.is_connected(fit.fit):
		root.size_changed.disconnect(fit.fit)
	var probe := Metered.new()
	_board = probe
	root.add_child(probe)
	_board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_timeline = probe._timeline
	var cases := ["text_right","text_left","png_right","keyed","other","other_layer"]
	var good := 0
	for mode: String in cases:
		good += int(await _case(probe, mode))
	print("BODY1645_RESULT ",good,"/",cases.size())
	probe.queue_free()
	await process_frame
	quit(int(good!=cases.size()))

func _case(probe: Metered, mode: String) -> bool:
	var a := {"id":"target","kind":"text","layer":1,"start":2.0,"end":4.0,"properties":{"text":"移動する字幕"}}
	if mode=="png_right":
		a.kind="portrait"
		a.source="res://data/strategy/world.png"
		a.properties={}
	if mode=="keyed":
		a.keys={"x":[[0.25,100.0],[1.75,300.0]]}
	var b := {"id":"other","kind":"text","layer":2 if mode=="other_layer" else 1,"start":6.0,"end":8.0,"properties":{"text":"動かさない字幕"}}
	probe.edit_shot({"duration":10.0,"layer_order":"free","tracks":[a,b]})
	probe._settings_open=true
	probe.select_track(1 if mode=="other" else 0)
	var split := probe.find_child("StoryTimelineSplit",true,false) as VSplitContainer
	split.split_offset=-260
	await process_frame
	await process_frame
	_timeline.set_scale_level(18)
	_timeline.scroll_to_time(0.0)
	_timeline.snap_objects=false
	_timeline.focus_on_click=true
	_timeline.preview_click=_timeline.PreviewClick.OFF
	probe.seek(0.6)
	await process_frame
	var first := probe.find_child("StoryTrackStart",true,false) as SpinBox
	if first==null:
		print("BODY1645_MISSING ",mode)
		return false
	var first_id := first.get_instance_id()
	var before: Dictionary = probe.shot.duplicate(true)
	var history: int = probe.get_edit_history().position
	var p: Vector2 = _point(1,3.0)
	var dt := -0.3 if mode=="text_left" else 0.3
	var layer := 2 if mode=="other_layer" else 1
	var z: Vector2 = _point(layer,3.0+dt)
	_button(p,true,false)
	_motion(z,false)
	var grabbed:bool=_timeline._band_id=="target"
	var stamp:=Time.get_ticks_usec()
	probe.rebuilds=0
	probe.measure=true
	_button(z,false,false)
	var elapsed:=Time.get_ticks_usec()-stamp
	probe.measure=false
	if DisplayServer.get_name()=="Windows":
		await RenderingServer.frame_post_draw
	else:
		await process_frame
	var paint:=Time.get_ticks_usec()-stamp
	var field:=probe.find_child("StoryTrackStart",true,false) as SpinBox
	var end:=probe.find_child("StoryTrackEnd",true,false) as SpinBox
	if field==null or end==null:
		print("BODY1645_MISSING_AFTER ",mode)
		return false
	var control_same:=field.get_instance_id()==first_id
	var continue_case:= mode in ["text_right","text_left","png_right"]
	var actual:Dictionary=probe.shot.duplicate(true)
	var a_row:int=actual.tracks.find_custom(func(value: Dictionary)->bool: return value.id=="target")
	var b_row:int=actual.tracks.find_custom(func(value: Dictionary)->bool: return value.id=="other")
	var actual_a:Dictionary=actual.tracks[a_row]
	var actual_b:Dictionary=actual.tracks[b_row]
	var ref:=before.tracks[0].duplicate(true) as Dictionary
	ref.start=2.0+dt
	ref.end=4.0+dt
	ref.layer=layer
	var relative_ok:bool=actual_a.get("keys",{})==ref.get("keys",{})
	var time_unchanged:=is_equal_approx(probe.time,0.6)
	var selected_ok:bool=probe._current().id=="target"
	var valid_model:bool=is_equal_approx(actual_a.start,ref.start) and is_equal_approx(actual_a.end,ref.end) \
		and int(actual_a.layer)==layer and relative_ok and actual_b==before.tracks[1] and is_equal_approx(actual.duration,10.0)
	var start_frames:=field.get_meta("frames_field",null) as SpinBox
	var end_frames:=end.get_meta("frames_field",null) as SpinBox
	var fields_ok:=is_equal_approx(field.value,ref.start) and is_equal_approx(end.value,ref.end) and start_frames!=null and end_frames!=null \
		and int(start_frames.value)==roundi(ref.start*60.0) and int(end_frames.value)==roundi(ref.end*60.0)
	var history_ok:bool=probe.get_edit_history().position==history+1
	end.value=5.25
	var edited:bool=is_equal_approx(probe._current().end,5.25) and probe.get_edit_history().position==history+2
	history_ok=history_ok and probe.undo_edit() and probe.shot==actual and probe.undo_edit() and probe.shot==before and probe.redo_edit() and probe.shot==actual
	var ok:=grabbed and valid_model and fields_ok and selected_ok and time_unchanged and edited and history_ok \
		and control_same==continue_case and (probe.rebuilds==0 if continue_case else probe.rebuilds>=1)
	print("BODY1645 ",mode," ok=",ok," release=",elapsed," paint=",paint," rebuilds=",probe.rebuilds,
		" grabbed=",grabbed," model=",valid_model," fields=",fields_ok," selected=",selected_ok," cursor=",time_unchanged,
		" edited=",edited," undo=",history_ok," same_control=",control_same," now=",actual_a.start,"–",actual_a.end," layer=",actual_a.layer)
	return ok
