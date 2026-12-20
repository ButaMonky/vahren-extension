# #1209: clicking Play uses the real frame clock as the stop crosses the visible edge.
extends "res://tests/editor_cutscene_follow_playhead.gd"

func run() -> void:
	if DisplayServer.get_name() == "headless":
		printerr("Run with a renderer (48 or 60 FPS), not --headless.")
		quit(77)
		return
	root.size = Vector2i(1280, 720)
	for on: bool in [true, false]:
		await _wait_case(on)
	print("wait-entry follow: ", passed, " passed, ", failed, " failed")
	quit(int(failed > 0))

func _wait_case(on: bool) -> void:
	var board := Board.new()
	root.add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var shot := {"duration":20.0, "layer_order":"free",
		"tracks":[{"id":"text", "kind":"text", "start":0.0, "end":20.0,
			"properties":{"text":"Wait at the visible edge"}}]}
	board.edit_shot(shot)
	await process_frame
	await process_frame
	var timeline: Control = board._timeline
	_zoom_deep(timeline)
	var edge: float = timeline._visible_duration()
	var stop := edge + 0.014
	shot.markers = [{"time":stop, "name":"wait outside the range", "kind":"stop", "preview_wait":4.0}]
	board.edit_shot(shot)
	await process_frame
	await process_frame
	_zoom_deep(timeline)
	var row = board._preview_row
	var follow := board.find_child("StoryFollowPlayhead", true, false) as CheckBox
	follow.button_pressed = on
	var original := board.shot.duplicate(true)
	var history := board.get_edit_history().duplicate(true)
	var rate := Engine.max_fps
	row.scrub.value = stop - 0.0155 if rate >= 60 else stop - 0.018
	var old_view: float = timeline._view_start
	check(visible_at(timeline, board.time) and timeline.pixel(stop) > timeline.size.x,
			"the starting slider point is visible; the upcoming stop is physically outside")
	row.play.pressed.emit()
	var deadline := Time.get_ticks_msec() + 3000
	while not board._preview_clock.waiting and Time.get_ticks_msec() < deadline:
		await process_frame
	var hold: float = board.time
	var x: float = timeline.pixel(hold)
	var at_wait: float = timeline._view_start
	await RenderingServer.frame_post_draw
	print("wait-entry ", rate, " fps follow=", on, " at=", hold, " x=", x,
		" right=", timeline.size.x, " scroll=", at_wait)
	check(board._preview_clock.waiting and absf(hold-stop) < 0.001,
		"real playback enters the authored click wait")
	check((x >= timeline.LABELS and x < timeline.size.x and at_wait > old_view) if on
		else (x > timeline.size.x and is_equal_approx(at_wait, old_view)),
		"follow only pulls the offscreen waiting line into view when enabled")
	await create_timer(0.15).timeout
	check(board._preview_clock.waiting and is_equal_approx(timeline._view_start, at_wait),
		"waiting frame does not continuously scroll")
	_wheel(timeline, MOUSE_BUTTON_WHEEL_DOWN, false)
	var manual: float = timeline._view_start
	check(not is_equal_approx(manual, at_wait), "normal manual wheel changes the visible interval during wait")
	await create_timer(0.25).timeout
	check(board._preview_clock.waiting and is_equal_approx(board.time, hold)
		and is_equal_approx(timeline._view_start, manual), "manual viewport motion held during wait")
	row.play.pressed.emit()
	await create_timer(0.17).timeout
	check(board.time > hold and is_equal_approx(timeline._view_start, manual),
		"normal continue advances playback and respects manual scroll")
	check(board.shot == original and board.get_edit_history() == history,
		"follow and the playback controls never edit the shot or undo history")
	board.free()
	await process_frame

func _zoom_deep(timeline: Control) -> void:
	for _i: int in 30:
		if timeline._visible_duration() < 0.70:
			break
		_wheel(timeline, MOUSE_BUTTON_WHEEL_UP, true)

func _wheel(timeline: Control, button: MouseButton, zoom: bool) -> void:
	var wheel := InputEventMouseButton.new()
	wheel.button_index = button
	wheel.ctrl_pressed = zoom
	wheel.pressed = true
	wheel.position = Vector2(timeline.LABELS + 2, timeline.HEADER + 10)
	timeline._gui_input(wheel)
