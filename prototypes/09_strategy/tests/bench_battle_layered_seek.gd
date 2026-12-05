extends "res://tests/editor_layered_cutscene_parity.gd"


func _measure(canvas: Control, _label: String) -> void:
	if current_scene == null or not "gimmick_view" in current_scene:
		return
	var battle := current_scene
	var background: CanvasItem = battle.view
	var hud: CanvasLayer = battle.hud.get_parent()
	var world_before := background.visible
	var hud_before := hud.visible
	var old_vsync := DisplayServer.window_get_vsync_mode()
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	for sample in [[world_before, hud_before, true], [true, true, true], [false, true, true],
		[false, false, true], [true, true, false], [true, true, true]]:
		background.visible = sample[0]
		hud.visible = sample[1]
		canvas.visible = sample[2]
		var cpu_times: Array[float] = []
		var draw_times: Array[float] = []
		var frame_times: Array[float] = []
		var calls: Array[int] = []
		var last_end := 0
		for frame in 68:
			await process_frame
			var start := Time.get_ticks_usec()
			if canvas.visible:
				canvas.call("seek", 0.3 + float(frame % 12) * 0.09, false)
			var cpu_end := Time.get_ticks_usec()
			await RenderingServer.frame_post_draw
			var end := Time.get_ticks_usec()
			if frame >= 8:
				cpu_times.append((cpu_end - start) / 1000.0)
				draw_times.append((end - cpu_end) / 1000.0)
				frame_times.append((end - last_end) / 1000.0)
				calls.append(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME))
			last_end = end
		print("%s CPU %s draw %s frame %s max calls %d" % [sample, _stats(cpu_times), _stats(draw_times), _stats(frame_times), calls.max()])
	background.visible = world_before
	hud.visible = hud_before
	await _measure_battle_progress(battle)
	canvas.show()
	DisplayServer.window_set_vsync_mode(old_vsync)


# Simulate 120 Hz input to the normal battle update while the effects overlap.
func _measure_battle_progress(battle: Node) -> void:
	var times: Array[float] = []
	var start_tick: int = battle.sim.tick
	battle.paused = false
	for frame in 68:
		await process_frame
		var start := Time.get_ticks_usec()
		battle._process(1.0 / 120.0)
		await RenderingServer.frame_post_draw
		if frame >= 8:
			times.append((Time.get_ticks_usec() - start) / 1000.0)
	battle.paused = true
	_check(battle.sim.tick > start_tick and _visible(battle.gimmick_view), "演出を表示しながら通常戦闘の刻みも進む")
	print("進行あり CPU+draw %s" % _stats(times))


func _stats(times: Array[float]) -> String:
	times.sort()
	return "%.2f/%.2f/%.2f" % [times[29], times[56], times.back()]
