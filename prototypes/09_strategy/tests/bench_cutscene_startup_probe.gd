extends "res://tests/editor_layered_cutscene_parity.gd"


func _battle(path: String) -> void:
	var bridge := root.get_node("Bridge")
	bridge.battle_request = {"stage": {"map": path, "_attack_team": 0, "_seed": 711,
		"sides": {"0": {"role": "attack", "dir": "west"}, "1": {"role": "defend"}},
		"squads": [{"team": 0, "leader": "soldier", "x": 2, "y": 4, "facing": [1, 0], "troops": []},
			{"team": 1, "leader": "soldier", "x": 20, "y": 14, "facing": [-1, 0], "troops": []}]}}
	change_scene_to_file("res://scenes/main.tscn")
	await scene_changed
	var battle := current_scene
	battle.set_process(false)
	battle.paused = true
	_tick_to(battle, 1.1)
	battle._process(0.0)
	var view = battle.gimmick_view
	_check(not _visible(view), "演出前は戦場を表示する")
	_tick_to(battle, 1.7)
	battle._process(0.0)
	if _check(_matches(view, AT), "試験の場面を通常戦闘から開く"):
		await _probe(view._cutscene)
	_tick_to(battle, 4.0)
	battle._process(0.0)
	_check(not _visible(view), "演出が終わると戦場へ戻る")
	bridge.battle_request = {}
	change_scene_to_file("res://scenes/strategy.tscn")
	await scene_changed


# Do not read back the window during authoring or strategy preview either.
func _audit(_canvas: Control, _label: String) -> void:
	pass


func _make_source(folder: String) -> bool:
	if not super._make_source(folder):
		return false
	var mode := OS.get_environment("VAHREN_PROBE_EFFECTS")
	var omitted: Array[String] = []
	match mode:
		"off": omitted.assign(["region_glow", "region_distortion"])
		"glow": omitted.append("region_distortion")
		"wave": omitted.append("region_glow")
		_: return true
	var doc := Editor.Document.new()
	var path := folder.path_join(SOURCE)
	if not _check(doc.open(path) == OK, "比較用の演出を開く"):
		return false
	var shot: Dictionary = doc.data.events[0].nodes[0].shot
	shot.tracks = shot.tracks.filter(func(track: Dictionary) -> bool:
		return track.kind not in omitted)
	return _check(doc.save(path) == OK, "選んだ効果の帯だけ外した比較用の演出を保存した")


func _probe(canvas: Control) -> void:
	_check(root.size == Vector2i(1920, 1080), "実画面の計測寸法が1920×1080")
	var idle := int(OS.get_environment("VAHREN_PROBE_IDLE"))
	var reads := int(OS.get_environment("VAHREN_PROBE_READS"))
	var glow_stage := OS.get_environment("VAHREN_PROBE_GLOW_STAGE")
	var vsync := DisplayServer.window_get_vsync_mode()
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	for frame in idle:
		await process_frame
		await RenderingServer.frame_post_draw
	var read_ms := 0.0
	for sample in reads:
		await process_frame
		await RenderingServer.frame_post_draw
		var started := Time.get_ticks_usec()
		var image := root.get_texture().get_image()
		read_ms += (Time.get_ticks_usec() - started) / 1000.0
		_check(image.get_size() == Vector2i(1920, 1080), "計測対象の画像寸法が1920×1080")
	var clock := [0]
	var mark_pre := func() -> void: clock[0] = Time.get_ticks_usec()
	RenderingServer.frame_pre_draw.connect(mark_pre)
	for block in 2:
		var cpu: Array[float] = []
		var draw: Array[float] = []
		var gap: Array[float] = []
		var render: Array[float] = []
		var calls: Array[int] = []
		for frame in 60:
			await process_frame
			var started := Time.get_ticks_usec()
			canvas.call("seek", 0.3 + float(frame % 12) * 0.09, false)
			if not glow_stage.is_empty():
				_limit_glow_passes(canvas, int(glow_stage))
			var after_seek := Time.get_ticks_usec()
			await RenderingServer.frame_post_draw
			var ended := Time.get_ticks_usec()
			cpu.append((after_seek - started) / 1000.0)
			draw.append((ended - after_seek) / 1000.0)
			gap.append((int(clock[0]) - after_seek) / 1000.0)
			render.append((ended - int(clock[0])) / 1000.0)
			calls.append(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME))
		var slow: Array[int] = []
		for frame in draw.size():
			if draw[frame] > 16.67:
				slow.append(frame)
		print("glow_stage=%s idle=%d reads=%d read_ms=%.2f block=%d cpu=%s draw=%s pre=%s render=%s draw_slow=%s calls=%d" % [
			glow_stage, idle, reads, read_ms, block, _probe_stats(cpu), _probe_stats(draw), _probe_stats(gap), _probe_stats(render), slow, calls.max()])
	RenderingServer.frame_pre_draw.disconnect(mark_pre)
	DisplayServer.window_set_vsync_mode(vsync)


# Keep the normal source viewport. Enable only the requested stages of the glow.
func _limit_glow_passes(canvas: Control, stage: int) -> void:
	if stage == -1:
		var source: SubViewport = canvas.get("_glow_scene")
		if source != null:
			source.render_target_update_mode = SubViewport.UPDATE_DISABLED
	var glows: Array = canvas.get("_glows")
	for item: Dictionary in glows:
		var count := mini(stage, 3)
		for i in item.passes.size():
			item.passes[i].visible = i < count
		var copies := 0
		for child: Node in item.filter.get_children():
			if child is BackBufferCopy:
				copies += 1
				child.copy_mode = BackBufferCopy.COPY_MODE_VIEWPORT if copies < count else BackBufferCopy.COPY_MODE_DISABLED
		if stage < 4:
			item.copy.copy_mode = BackBufferCopy.COPY_MODE_DISABLED
			item.display.hide()


func _probe_stats(times: Array[float]) -> String:
	times.sort()
	return "%.2f/%.2f/%.2f" % [times[29], times[56], times.back()]
