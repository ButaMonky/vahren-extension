# #2444 follow-up: a real unmodified press/release on the body of an already selected band.
# Reuse the official Board meter and the pointer delivery from #2448/#1619, not the controller under test.
extends "res://tests/acceptance/author_band_trim_inspector_reuse.gd"

const RECLICK_PNG := "res://data/strategy/assets/harbor_lantern_keeper.png"
const RECLICK_PNG_SHA := "5a7316506728cb89d4e5d8b65c0c5836b48377d8cb25c7a8e557feb3f9f8bc36"


func _run() -> void:
	var arm := OS.get_environment("DOT6_RECLICK_EXPECT")
	if arm not in ["stock", "candidate"] or DisplayServer.get_name() != "headless" \
			or AudioServer.get_driver_name() != "Dummy":
		print("RECLICK_HOLD_SCOPE")
		quit(3)
		return
	root.mode = Window.MODE_WINDOWED
	root.gui_embed_subwindows = true
	root.size = Vector2i(1366, 768)
	root.content_scale_size = root.size
	var fit: Node = root.get_node_or_null("ScreenFit")
	if fit != null and root.size_changed.is_connected(fit.fit):
		root.size_changed.disconnect(fit.fit)
	var probe := MeteredBoard.new()
	_board = probe
	root.add_child(_board)
	_board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_timeline = _board._timeline
	var rows: Array[Dictionary] = []
	var witnessed_old_rebuilds := 0
	for spec: Array in [
		["same-text", false, false, false, false],
		["same-png-playing", true, true, false, false],
		["different-text", false, false, true, false],
		["same-keyed-fallback", false, false, false, true],
	]:
		var measured: Dictionary = await _reclick_case(probe, spec)
		if measured.has("error"):
			print("RECLICK_HOLD_CASE ", JSON.stringify(measured))
			_board.free()
			quit(3)
			return
		var fast := not bool(spec[3]) and not bool(spec[4])
		var reuse := arm == "candidate" and fast
		if int(measured.rebuild) != (0 if reuse else 1) or bool(measured.retained) != reuse:
			print("RECLICK_HOLD_WIDGET ", JSON.stringify(measured))
			_board.free()
			quit(3)
			return
		if arm == "stock" and fast and int(measured.rebuild) == 1:
			witnessed_old_rebuilds += 1
		rows.append(measured)
	_board.free()
	await process_frame
	print("RECLICK_AUTHOR_EVENTS ", JSON.stringify({
		"arm": arm, "cases": rows, "headless": true, "physical_screen": false,
		"same_body_old_rebuilds": witnessed_old_rebuilds,
	}))
	if arm == "stock":
		if witnessed_old_rebuilds != 2:
			quit(3)
			return
		print("EXPECTED_RED_SAME_BODY_REBUILT_INSPECTOR")
		quit(1)
	else:
		quit(0)


func _reclick_fields() -> Dictionary:
	var start := _board.find_child("StoryTrackStart", true, false) as SpinBox
	var end := _board.find_child("StoryTrackEnd", true, false) as SpinBox
	if start == null or end == null:
		return {}
	var sf := start.get_meta("frames_field", null) as SpinBox
	var ef := end.get_meta("frames_field", null) as SpinBox
	if sf == null or ef == null:
		return {}
	return {"ids": [start.get_instance_id(), end.get_instance_id(), sf.get_instance_id(), ef.get_instance_id()],
		"seconds": [start.value, end.value], "frames": [sf.value, ef.value]}


func _reclick_case(probe: MeteredBoard, spec: Array) -> Dictionary:
	var name := String(spec[0])
	var playing := bool(spec[2])
	var different := bool(spec[3])
	var a := _track("reclick_target", 1, 2.0, 4.0)
	var b := _track("reclick_peer", 1, 6.0, 8.0)
	a.properties["align"] = "center"
	b.properties["align"] = "center"
	if bool(spec[1]):
		if FileAccess.get_sha256(RECLICK_PNG) != RECLICK_PNG_SHA:
			return {"case": name, "error": "official PNG"}
		a.kind = "portrait"
		a.source = RECLICK_PNG
		a.properties = {"opacity": 0.8}
	elif TrimCuts.Message.is_dialogue(a) or TrimCuts.Message.is_dialogue(b):
		return {"case": name, "error": "not ordinary text"}
	if bool(spec[4]):
		a.keys = {"x": [[0.25, 100.0]]}
	_board._settings_open = true
	_board.edit_shot({"duration": 12.0, "layer_order": "free", "tracks": [a, b]})
	var split := _board.find_child("StoryTimelineSplit", true, false) as VSplitContainer
	if split == null:
		return {"case": name, "error": "timeline split"}
	split.split_offset = -260
	await process_frame
	await process_frame
	_timeline.set_scale_level(18)
	_timeline.scroll_to_time(0.0)
	_timeline.focus_on_click = true
	_timeline.select_group_on_click = true
	_timeline.select_layer_on_click = true
	_timeline.preview_click = _timeline.PreviewClick.OFF
	_timeline.snap_cursor = false
	_board._select_band(0, false)
	_board.seek(0.60)
	if playing:
		_board._play.pressed.emit()
	await process_frame
	if _board._playing != playing or _board._current().get("id") != a.id:
		return {"case": name, "error": "preselection and playing"}
	var before_fields := _reclick_fields()
	var before: Dictionary = _board.shot.duplicate(true)
	var history: int = _board.get_edit_history().position
	if before_fields.is_empty():
		return {"case": name, "error": "open inspector widgets"}
	var expected_id := String(b.id if different else a.id)
	var point := _point(1, 7.0 if different else 3.0)
	_button(point, true, false)
	if _timeline._band_id != expected_id or _timeline._band_action != _timeline.BandHit.BODY:
		return {"case": name, "error": "ordinary body press", "hit": _timeline._band_id}
	var playhead: float = _board.time
	probe._begin_meter()
	var stamp := Time.get_ticks_usec()
	_button(point, false, false)
	var release_us := Time.get_ticks_usec() - stamp
	probe.meter = false
	var counts := probe.c.duplicate()
	var after_fields := _reclick_fields()
	var result := {"case": name, "release_us": release_us, "rebuild": int(counts.rebuild), "seek": int(counts.seek),
		"render": int(counts.render), "retained": after_fields.get("ids") == before_fields.ids,
		"expected_id": expected_id, "selected_id": _board._current().get("id", ""),
		"was_playing": playing, "remains_playing": _board._playing, "exact_playhead": _board.time == playhead,
		"before_fields": before_fields, "after_fields": after_fields}
	var first := 6.0 if different else 2.0
	var last := 8.0 if different else 4.0
	if not _timeline._band_id.is_empty() or _board.shot != before or _board.get_edit_history().position != history \
			or probe.c.pause != 0 or probe.c.seek != 1 or probe.c.render < 1 or _board._playing != playing \
			or not is_equal_approx(_board.time, playhead) or _board._current().get("id") != expected_id \
			or after_fields.get("seconds") != [first, last] or after_fields.get("frames") != [first * 60.0, last * 60.0]:
		result["error"] = "selection, time, history, shot or field values changed"
	_board.pause()
	return result
