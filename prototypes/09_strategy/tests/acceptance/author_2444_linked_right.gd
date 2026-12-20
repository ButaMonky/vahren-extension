
extends "res://tests/editor_issue_1619_band_selection.gd"

class Meter:
	extends "res://scripts/strategy/cutscene_editor.gd"
	var measure := false
	var builds := 0
	func _rebuild_fields() -> void:
		if measure:
			builds += 1
		super._rebuild_fields()

func _run() -> void:
	root.size = Vector2i(1366, 768)
	root.content_scale_size = root.size
	var fit := root.get_node_or_null("ScreenFit")
	if fit != null and root.size_changed.is_connected(fit.fit):
		root.size_changed.disconnect(fit.fit)
	var probe := Meter.new()
	_board = probe
	root.add_child(probe)
	_board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_timeline = _board._timeline
	var fails := 0
	for mode: String in ["right", "many", "keyed", "left", "shorten", "triple", "mixed", "neighbor_key", "overlap", "effect"]:
		fails += int(not await _probe(probe, mode))
	_board.queue_free()
	await process_frame
	print("LINKED2444_RESULT ",10-fails,"/10")
	quit(int(fails != 0))

func _probe(probe: Meter, mode: String) -> bool:
	var a := {"id":"a","kind":"text","layer":1,"start":2.0,"end":4.0,"properties":{"text":"選択済み文字"},"keys":{}}
	var b := {"id":"b","kind":"text","layer":1,"start":4.0,"end":8.0,"properties":{"text":"隣接する文字"},"keys":{}}
	if mode == "keyed":
		a.keys = {"x":[[0.25,100.0],[1.75,200.0]]}
	if mode == "neighbor_key":
		b.keys = {"x":[[1.0,100.0],[2.0,200.0]]}
	if mode == "mixed":
		b.kind = probe.Cuts.FRAME_CLIP
		b.figure = {"type":"四角形","rounded":false}
		b.properties = {"x":960.0,"y":540.0,"figure_size":64.0}
	if mode == "effect":
		var filters := preload("res://scripts/strategy/cutscene_filter_objects.gd")
		var effect := {"kind":filters.kind_for("色調補正",true),"enabled":true}
		preload("res://scripts/strategy/cutscene_effect_context.gd").initialize(effect,"色調補正",preload("res://scripts/strategy/cutscene_attached_effects.gd").valid)
		b.attached_effects = [effect]
	var rows := [a,b]
	if mode == "overlap":
		rows.append({"id":"overlapping","kind":"text","layer":1,"start":4.06,"end":4.2,"properties":{"text":"重なった別の文字"},"keys":{}})
	if mode == "triple":
		b.band_group = "隣の組"
		rows.append({"id":"c","kind":"text","layer":2,"start":4.0,"end":8.0,"properties":{"text":"別の段の組員"},"keys":{},"band_group":"隣の組"})
	if mode == "many":
		for i in 150:
			rows.append({"id":"filler_%s" % i,"kind":"text","layer":i+2,"start":6.0,"end":8.0,"properties":{"text":"別の段"}})
	_board.edit_shot({"duration":10.0,"layer_order":"free","tracks":rows})
	_board._settings_open = true
	var is_left := mode == "left"
	var index := int(is_left)
	var track_id := "b" if is_left else "a"
	_board.select_track(index)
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
	var before: Dictionary = _board.shot.duplicate(true)
	var original: Dictionary = _board._current()
	var old_neighbour: Dictionary = _board.shot.tracks[1-index]
	var field_name := "StoryTrackStart" if is_left else "StoryTrackEnd"
	var field := _board.find_child(field_name,true,false) as SpinBox
	var field_id:=field.get_instance_id()
	var history: int = _board.get_edit_history().position
	var off := Vector2(1,0) if is_left else Vector2(-1,0)
	var p:=_point(1,4.0)+off
	var limit := 3.7 if mode=="shorten" else 4.3
	var z:=_point(1,limit)+off
	_button(p,true,false)
	_motion(z,false)
	var grabbed:bool = _timeline._band_id == track_id
	probe.builds = 0
	probe.measure = true
	var stamp := Time.get_ticks_usec()
	_button(z,false,false)
	var cpu := Time.get_ticks_usec()-stamp
	probe.measure = false
	if DisplayServer.get_name()=="Windows":
		await RenderingServer.frame_post_draw
	else:
		await process_frame
	var elapsed := Time.get_ticks_usec()-stamp
	if mode == "overlap":
		var next_overlap := _board.find_child(field_name,true,false) as SpinBox
		var exact_same: bool = _board.shot == before and is_same(original,_board._current()) and is_same(old_neighbour,_board.shot.tracks[1-index])
		var history_same: bool = _board.get_edit_history().position==history
		var kept: bool = next_overlap!=null and next_overlap.get_instance_id()==field_id and is_equal_approx(next_overlap.value,4.0)
		var ok_overlap: bool = grabbed and exact_same and history_same and kept and probe.builds==0
		print("LINKED2444 ",mode," ok=",ok_overlap," cpu=",cpu," paint=",elapsed," builds=",probe.builds," grabbed=",grabbed," unchanged=",exact_same," history_unchanged=",history_same," status=",_board._track_status.text)
		return ok_overlap
	var expected := before.duplicate(true)
	expected.tracks[0].end = limit
	expected.tracks[1].start = limit
	if mode == "triple":
		expected.tracks[2].start = limit
	var next := _board.find_child(field_name,true,false) as SpinBox
	var reuse := mode in ["right","many"]
	var identity: bool = is_same(original,_board._current())==reuse and not is_same(old_neighbour,_board.shot.tracks[1-index])
	var widget := next != null and next.get_instance_id()==field_id
	var model:bool = _board.shot==expected and _board._current().id==track_id and _board.get_edit_history().position==history+1 and is_equal_approx(_board.time,0.6)
	var timed:=false
	var callback:=false
	var undo:=false
	if next!=null:
		var frame := next.get_meta("frames_field",null) as SpinBox
		timed = is_equal_approx(next.value,limit) and frame!=null and int(frame.value)==roundi(limit*60)
		next.value = 4.6
		callback = is_equal_approx(_board._current().start if is_left else _board._current().end,4.6) and _board.shot.tracks[1-index]==expected.tracks[1-index] and _board.get_edit_history().position==history+2
		undo = _board.undo_edit() and _board.shot==expected and _board.undo_edit() and _board.shot==before and _board.redo_edit() and _board.shot==expected
	var neighbor_ok := true
	if reuse:
		var n := _point(1,6.0)
		_button(n,true,false)
		_button(n,false,false)
		await process_frame
		var n_field := _board.find_child("StoryTrackStart",true,false) as SpinBox
		var n_current: Dictionary = _board._current()
		var after_neighbor := expected.duplicate(true)
		after_neighbor.tracks[1].start = 4.6
		neighbor_ok = n_current.get("id","")=="b" and n_field!=null and is_equal_approx(n_field.value,4.3)
		if neighbor_ok:
			n_field.value=4.6
			neighbor_ok=is_same(n_current,_board._current()) and _board.shot==after_neighbor \
				and _board.undo_edit() and _board.shot==expected and _board._current().id=="b" \
				and _board.redo_edit() and _board.shot==after_neighbor and _board._current().id=="b"
	var good:bool = grabbed and identity and widget==reuse and model and timed and callback and undo and neighbor_ok and (probe.builds==0 if reuse else probe.builds>=1)
	print("LINKED2444 ",mode," ok=",good," cpu=",cpu," paint=",elapsed," builds=",probe.builds," grabbed=",grabbed," id=",identity," widget=",widget," model=",model," timing=",timed," callback=",callback," history=",undo," neighbor=",neighbor_ok)
	return good
