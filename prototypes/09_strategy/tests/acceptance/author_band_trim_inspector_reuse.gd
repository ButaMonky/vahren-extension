# #2444: real timeline GUI input, with per-event method and time receipts.
# This one fixture measures stopped vs playing, pointer vs commit, single vs joined.
extends "res://tests/editor_issue_1619_band_selection.gd"

const TrimCuts := preload("res://scripts/strategy/cutscene_sample.gd")
const TRIM_DIALOGUE_VOICE := "res://assets/sounds/rumble.wav"

class MeteredBoard:
	extends "res://scripts/strategy/cutscene_editor.gd"
	var meter: bool = false
	var c: Dictionary = {}
	var _spans: Array[Array] = []
	var ticks: Dictionary = {}

	func _enter_span(name: String) -> Array:
		if not meter:
			return []
		var span: Array = [name, Time.get_ticks_usec(), 0]
		_spans.append(span)
		return span

	func _exit_span(span: Array) -> void:
		if span.is_empty():
			return
		var elapsed: int = Time.get_ticks_usec() - int(span[1])
		_spans.pop_back()
		if not _spans.is_empty():
			var parent: Array = _spans.back()
			parent[2] = int(parent[2]) + elapsed
		var name: String = String(span[0])
		var previous: Dictionary = ticks.get(name, {"calls":0,"inclusive_us":0,"exclusive_us":0})
		previous.calls = int(previous.calls) + 1
		previous.inclusive_us = int(previous.inclusive_us) + elapsed
		previous.exclusive_us = int(previous.exclusive_us) + elapsed - int(span[2])
		ticks[name] = previous

	func _begin_meter() -> void:
		c = {"plan":0,"rebuild":0,"sync":0,"pause":0,"seek":0,"render":0}
		_spans.clear()
		ticks = {}
		meter = true

	func _count(key: String) -> void:
		if meter:
			c[key] += 1

	func _band_drag_plan(track: Dictionary, action: Timeline.BandHit, delta: float, target_layer := -1,
			snap_time := NAN, allow_extension := false) -> Dictionary:
		_count("plan")
		var s: Array = _enter_span("guide_plan")
		var result: Dictionary = super._band_drag_plan(track,action,delta,target_layer,snap_time,allow_extension)
		_exit_span(s)
		return result

	func _commit_band_drag(row: int, action: Timeline.BandHit, guide: PackedFloat64Array, at: float,
			layer := -1, shift := NAN, fps := 0.0) -> void:
		var s: Array = _enter_span("commit")
		super._commit_band_drag(row, action, guide, at, layer, shift, fps)
		_exit_span(s)

	func select_track(i: int, individual := false, explicit_bands := false) -> void:
		var s: Array = _enter_span("public_select")
		super.select_track(i, individual, explicit_bands)
		_exit_span(s)

	func _rebuild_fields() -> void:
		var s: Array = _enter_span("inspector_fields")
		super._rebuild_fields()
		_exit_span(s)

	func _rebuild() -> void:
		_count("rebuild")
		var s: Array = _enter_span("inspector")
		super._rebuild()
		_exit_span(s)

	func _sync_timeline() -> void:
		_count("sync")
		var s: Array = _enter_span("timeline")
		super._sync_timeline()
		_exit_span(s)

	func pause() -> void:
		_count("pause")
		var s: Array = _enter_span("pause")
		super.pause()
		_exit_span(s)

	func seek(seconds: float) -> void:
		_count("seek")
		var s: Array = _enter_span("seek")
		super.seek(seconds)
		_exit_span(s)

	func _render_time() -> void:
		_count("render")
		var s: Array = _enter_span("render")
		super._render_time()
		_exit_span(s)


func _run() -> void:
	var arm: String=OS.get_environment("DOT1_TRIM_ARM")
	if arm not in ["stock","candidate"] or DisplayServer.get_name()!="headless" or AudioServer.get_driver_name()!="Dummy":
		print("TRIM_HOLD_PRIVATE_SCOPE")
		quit(3)
		return
	root.mode=Window.MODE_WINDOWED
	root.gui_embed_subwindows=true
	root.size=Vector2i(1366,768)
	root.content_scale_size=root.size
	var fit: Node=root.get_node_or_null("ScreenFit")
	if fit!=null and root.size_changed.is_connected(fit.fit):
		root.size_changed.disconnect(fit.fit)
	var probe:=MeteredBoard.new()
	_board=probe
	root.add_child(_board)
	_board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_timeline=_board._timeline
	var rows: Array[Dictionary]=[]
	for spec: Array in [
		["small-still-right",8,false,false,false,false],
		["large-still-right",152,false,false,false,false],
		["large-playing-left",152,true,true,false,false],
		["small-joined-right",8,false,false,true,false],
		["large-playing-joined",152,true,false,true,false],
		["native-edge-snap",8,false,false,false,false,true],
		["no-change",8,false,false,false,true],
		["small-fractional-right",8,false,false,false,false],
		["small-dialogue-right",8,false,false,false,false]]:
		var got: Dictionary=await _case(probe,spec)
		if got.is_empty():
			print("TRIM_HOLD_CASE ",spec[0])
			_board.free()
			quit(3)
			return
		var is_no_change: bool=bool(spec[5])
		var expected_sync: int=1 if is_no_change or arm=="candidate" else 2
		var should_reuse: bool=arm=="candidate" and String(spec[0]) in ["small-still-right","large-playing-left","small-fractional-right"]
		var expected_rebuild: int=0 if should_reuse else (1 if is_no_change or bool(spec[4]) or arm=="candidate" else 2)
		var expected_render: int=2 if bool(spec[2]) else 1
		if int(got.release.sync)!=expected_sync or int(got.release.rebuild)!=expected_rebuild \
				or int(got.release.pause)!=(0 if is_no_change else 1) or int(got.release.seek)!=1 \
				or int(got.release.render)!=expected_render \
				or int(got.release_spans.get("inspector", {}).get("calls",0))!=expected_rebuild \
				or bool(got.settings_widgets_preserved)!=should_reuse:
			print("TRIM_HOLD_COUNTS ",spec[0]," ",JSON.stringify(got))
			_board.free()
			quit(3)
			return
		rows.append(got)
	_board.free()
	await process_frame
	print("TRIM_GUI_PHASES ",JSON.stringify({"arm":arm,"cases":rows,"physical_screen":false,"frame_budget_claim":false}))
	if arm=="stock":
		print("EXPECTED_RED_PRECOMMIT_TIMELINE_REBUILT_TWICE")
	quit(1 if arm=="stock" else 0)


func _track(id: String,layer: int,first: float,last: float) -> Dictionary:
	return {"id":id,"kind":"text","layer":layer,"start":first,"end":last,
		"properties":{"text":"帯 "+id},"keys":{}}


func _case(probe: MeteredBoard,spec: Array) -> Dictionary:
	var name: String=spec[0]
	var large: int=spec[1]
	var playing: bool=spec[2]
	var left: bool=spec[3]
	var joined: bool=spec[4]
	var click: bool=spec[5]
	var check_snap: bool=spec.size()>6 and bool(spec[6])
	# A real non-frame snap, from another layer, cannot accidentally use the linked-edge path.
	var fractional_snap: bool=name=="small-fractional-right"
	var dialogue: bool=name=="small-dialogue-right"
	var a:=_track("target",1,2.0,4.0)
	if dialogue:
		# A tracked audio reference is only a model witness; the board starts before the band.
		a["voice"]=TRIM_DIALOGUE_VOICE
		a.properties["text"]="待つ<p>"
		a.properties["reveal_speed"]=30.0
	var neighbor:=_track("neighbor",2 if fractional_snap else 1,4.306 if fractional_snap else (4.0 if joined else 6.0),8.0)
	if check_snap or name=="large-still-right":
		a.keys = {"x":[[0.25,100.0],[1.75,300.0]]}
	if name=="large-playing-left":
		a.kind = "portrait"
		a.source = "res://data/strategy/assets/harbor_lantern_keeper.png"
		a.properties = {"opacity":0.8}
		if FileAccess.get_sha256(a.source) != "5a7316506728cb89d4e5d8b65c0c5836b48377d8cb25c7a8e557feb3f9f8bc36":
			return {}
	var show_timing: bool=check_snap or fractional_snap or dialogue or name in ["small-still-right","large-still-right","large-playing-left"]
	var tracks: Array[Dictionary]=[a,neighbor]
	# Many other rows occupy later time; they enlarge row rebuilding but are
	# not coincident with the tested resize point or the playback witness.
	for i: int in range(large-2):
		tracks.append(_track("filler_%d"%i,i+2,8.0,10.0))
	_board._settings_open = show_timing
	_board.edit_shot({"duration":12.0,"layer_order":"free","tracks":tracks})
	if check_snap:
		# The same snap gesture also covers switching the inspector from a different track.
		_board.select_track(1)
		if _board._current().get("id") != "neighbor":
			return {}
	var split:=_board.find_child("StoryTimelineSplit",true,false) as VSplitContainer
	if split==null:
		return {}
	split.split_offset=-260
	await process_frame
	await process_frame
	_timeline.set_scale_level(18)
	_timeline.scroll_to_time(0.0)
	_timeline.move_adjacent=true
	_timeline.snap_objects=true
	_timeline.focus_on_click=true
	_timeline.preview_click=_timeline.PreviewClick.OFF
	_timeline.snap_cursor=false
	_board.seek(0.60)
	await process_frame
	var field_before: SpinBox = null
	var right_before_id: int = 0
	var right_frames_before_id: int = 0
	if show_timing:
		field_before=_board.find_child("StoryTrackStart",true,false) as SpinBox
		if field_before==null:
			return {}
	if fractional_snap:
		var right_before := _board.find_child("StoryTrackEnd",true,false) as SpinBox
		var right_frames_before := right_before.get_meta("frames_field",null) as SpinBox if right_before != null else null
		if right_frames_before==null:
			return {}
		right_before_id = right_before.get_instance_id()
		right_frames_before_id = right_frames_before.get_instance_id()
	var before: Dictionary=_board.shot.duplicate(true)
	if before.tracks.size()!=large:
		return {}
	var dialogue_stops: Array=[]
	if dialogue:
		var active: Dictionary=before.tracks[0]
		dialogue_stops=TrimCuts.Message.text_stops(active)
		if not TrimCuts.Message.is_dialogue(active) or active.get("voice", "")!=TRIM_DIALOGUE_VOICE \
				or not FileAccess.file_exists(TRIM_DIALOGUE_VOICE) or dialogue_stops.size()!=1:
			return {}
	var history_before: int=_board.get_edit_history().position
	var original_marker: float=_board.time
	if playing:
		_board._play.pressed.emit()
		await create_timer(.03).timeout
		if _board.time<=original_marker or not _board._playing:
			return {}
	var begin_offset: float=1.0 if left else -1.0
	var from: Vector2=_point(1,2.0 if left else 4.0)+Vector2(begin_offset,0.0)
	var target_time: float=5.95 if check_snap else (4.29 if fractional_snap else (1.7 if left else 4.3))
	var to: Vector2=from if click else _point(1,target_time)+Vector2(begin_offset,0.0)
	probe._begin_meter()
	var press_at: int=Time.get_ticks_usec()
	_button(from,true,false)
	var press_us: int=Time.get_ticks_usec()-press_at
	probe.meter=false
	var press: Dictionary=probe.c.duplicate()
	if _board.shot!=before or String(_timeline._band_id)!="target":
		return {}
	var held: Array[Dictionary]=[]
	if not click:
		for step: int in range(1,13):
			await process_frame
			var p: Vector2=from.lerp(to,step/12.0)
			probe._begin_meter()
			var start: int=Time.get_ticks_usec()
			_motion(p,false)
			var spent: int=Time.get_ticks_usec()-start
			probe.meter=false
			if probe.c.plan<1 or probe.c.rebuild!=0 or probe.c.sync!=0 or probe.c.seek!=0 \
					or _board.shot!=before or _board.get_edit_history().position!=history_before:
				return {}
			held.append({"us":spent,"plan":probe.c.plan})
	var g: PackedFloat64Array=_timeline._band_guide.duplicate()
	var at_release: float=_board.time
	if g.size()!=2 or (playing and not _board._playing):
		return {}
	if check_snap or fractional_snap:
		if g[1]!=float(neighbor.start) or _timeline._band_snap.is_empty():
			return {}
	elif not click and absf(g[0 if left else 1]-target_time)>0.025:
		return {}
	probe._begin_meter()
	var stamp: int=Time.get_ticks_usec()
	_button(to,false,false)
	var release_us: int=Time.get_ticks_usec()-stamp
	probe.meter=false
	var release: Dictionary=probe.c.duplicate()
	var release_spans: Dictionary=probe.ticks.duplicate(true)
	if not probe._spans.is_empty() or not release_spans.has("commit"):
		return {}
	var after: Dictionary=_board.shot.duplicate(true)
	if click:
		# PreviewClick.OFF and snap_cursor=false preserve this ordinary band click position.
		if after!=before or _board.get_edit_history().position!=history_before \
				or not is_equal_approx(_board.time,at_release):
			return {}
	else:
		if _board._playing or _board.get_edit_history().position!=history_before+1 \
				or not is_equal_approx(_board.time,at_release) or _board._current().get("id")!="target":
			return {}
		var aa: Dictionary=after.tracks[0]
		var bb: Dictionary=after.tracks[1]
		if float(aa.start)!=g[0] or float(aa.end)!=g[1] or (joined and float(bb.start)!=float(aa.end)) \
				or (not joined and bb!=before.tracks[1]):
			return {}
	if dialogue:
		var expected_dialogue: Dictionary=before.tracks[0].duplicate(true)
		expected_dialogue.end=g[1]
		if after.tracks[0]!=expected_dialogue or TrimCuts.Message.text_stops(after.tracks[0])!=dialogue_stops:
			return {}
	var inspector_check: Dictionary = {}
	var widgets_preserved: bool=false
	if show_timing:
		var start_field: SpinBox = _board.find_child("StoryTrackStart", true, false) as SpinBox
		var end_field: SpinBox = _board.find_child("StoryTrackEnd", true, false) as SpinBox
		if start_field == null or end_field == null or absf(start_field.value - float(g[0])) > 0.006 \
				or absf(end_field.value - float(g[1])) > 0.006 or after.tracks[0].keys != before.tracks[0].keys:
			return {}
		var start_frames: SpinBox = start_field.get_meta("frames_field", null) as SpinBox
		var end_frames: SpinBox = end_field.get_meta("frames_field", null) as SpinBox
		if start_frames == null or end_frames == null:
			return {}
		if fractional_snap and (not is_equal_approx(end_field.value,4.31) or not is_equal_approx(end_frames.value,258.0)):
			print("TRIM_SUBFRAME_ROUNDING ",JSON.stringify({"exact_seconds":g[1],
				"seconds_display":end_field.value,"expected_frames":258,"shown_frames":end_frames.value}))
			return {}
		if int(start_frames.value) != roundi(float(g[0])*60.0) or int(end_frames.value) != roundi(float(g[1])*60.0):
			return {}
		widgets_preserved = is_instance_valid(field_before) and start_field == field_before
		inspector_check = {"selection_changed":check_snap,"first":start_field.value,"last":end_field.value,
			"first_frames":start_frames.value,"last_frames":end_frames.value,"unchanged_keys":before.tracks[0].keys}
		if fractional_snap:
			var right_pair_preserved := end_field.get_instance_id()==right_before_id and end_frames.get_instance_id()==right_frames_before_id
			if right_pair_preserved!=widgets_preserved:
				return {}
			inspector_check["right_pair_preserved"]=right_pair_preserved
			inspector_check["raw_snap_seconds"]=g[1]
	var time_after_release: float=_board.time
	await process_frame
	var released_to_frame_us: int=Time.get_ticks_usec()-stamp
	if not click and (not _board.undo_edit() or _board.shot!=before or not _board.redo_edit() or _board.shot!=after):
		return {}
	return {"name":name,"tracks":large,"playing_at_start":playing,"joined":joined,"click":click,"snap":check_snap,
		"press_us":press_us,"press":press,"held":held,"release_us":release_us,"release":release,
		"released_to_frame_us":released_to_frame_us,"guide":[g[0],g[1]],
		"playhead_before_release":at_release,"playhead_after_release":time_after_release,"transport_and_history":true,
		"release_spans":release_spans,"inspector_check":inspector_check,"settings_widgets_preserved":widgets_preserved}
