# #2444：タイムラインの端を押して離す場合だけ、表示済みの欄を保つ。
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
	var target := "user://trim-edge-%d-%d.png" % [OS.get_process_id(), Time.get_ticks_usec()]
	var picture := Image.create_empty(24, 24, false, Image.FORMAT_RGBA8)
	picture.fill(Color("#cc5511"))
	assert(picture.save_png(target) == OK)
	var probe := Metered.new()
	_board = probe
	root.add_child(probe)
	_board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_timeline = _board._timeline
	var failed := 0
	for mode: String in ["text", "png", "key", "joined", "dialogue", "other", "resize"]:
		if not await _observe(probe, mode, target):
			failed += 1
	_board.queue_free()
	await process_frame
	DirAccess.remove_absolute(ProjectSettings.globalize_path(target))
	print("EDGE2444_RESULT ",7-failed,"/7")
	quit(int(failed > 0))

func _observe(probe: Metered, mode: String, png: String) -> bool:
	var a := {"id":"target","kind":"text","layer":1,"start":2.0,"end":4.0,"properties":{"text":"帯A"},"keys":{}}
	var b := {"id":"other","kind":"text","layer":1,"start":4.0 if mode=="joined" else 6.0,"end":8.0,"properties":{"text":"帯B"}}
	if mode == "png":
		a.kind = "portrait"
		a["source"] = png
		a.properties = {"opacity":0.8}
	elif mode == "key":
		a.keys = {"x":[[0.25,100.0],[1.75,300.0]]}
	elif mode == "dialogue":
		a.properties = {"text":"待つ<p>","reveal_speed":30.0}
		a["voice"] = "res://assets/sounds/rumble.wav"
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
	var field := _board.find_child("StoryTrackEnd",true,false) as SpinBox
	if field == null:
		print("EDGE2444_SETUP missing timing field ", mode)
		return false
	var field_id := field.get_instance_id()
	var history: int = _board.get_edit_history().position
	var before: Dictionary = _board.shot.duplicate(true)
	var p:Vector2 = _point(1,4.0)+Vector2(-1,0)
	var z:Vector2 = _point(1,4.3)+Vector2(-1,0) if mode=="resize" else p
	var stamp := Time.get_ticks_usec()
	_button(p,true,false)
	var press := Time.get_ticks_usec()-stamp
	if mode == "resize":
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
	var expected := before.duplicate(true)
	if mode=="resize":
		expected.tracks[0].end = 4.3
	var expect_reuse:bool = mode in ["text","png","resize"]
	var time_and_selection:bool = is_equal_approx(_board.time,0.6) and _board._current().id=="target"
	var model_ok:bool = expected==_board.shot and _board.get_edit_history().position==history+int(mode=="resize")
	var value_ok:bool = next_field!=null and is_equal_approx(next_field.value,float(expected.tracks[0].end))
	var undo_ok := true
	if mode=="resize":
		undo_ok = _board.undo_edit() and _board.shot==before and _board.redo_edit() and _board.shot==expected
	var ok:bool = grabbed and time_and_selection and model_ok and value_ok and undo_ok and preserved==expect_reuse \
		and (builds==0 if expect_reuse else (mode=="other" or builds>=1))
	print("EDGE2444 ",mode," ok=",ok," press=",press," release=",release," paint=",first_paint,
		" builds=",builds," grabbed=",grabbed," selection=",time_and_selection," model=",model_ok,
		" timing=",value_ok," undo=",undo_ok," widget=",preserved)
	return ok
