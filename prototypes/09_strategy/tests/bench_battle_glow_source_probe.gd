# 通常戦闘の発光元画面を、静止・元画面のみ・子画面込み・通常再生で切り分ける。
extends "res://tests/bench_cutscene_startup_probe.gd"

const MODES := ["normal", "hold", "source", "children"]
const SAMPLE_COUNT := 60
const LIMIT := 16.67


func _probe(canvas: Control) -> void:
	var mode := OS.get_environment("VAHREN_SOURCE_MODE")
	if mode.is_empty(): mode = "normal"
	if not _check(mode in MODES, "計測方法を選択") or not _check(root.size == Vector2i(1920, 1080),
			"通常戦闘の計測寸法が1920×1080"):
		return
	if not _check(DisplayServer.get_name() != "headless", "実際に描画する画面で計測"):
		return
	var previous := DisplayServer.window_get_vsync_mode()
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var stamp := [0]
	var pre_draw := func() -> void: stamp[0] = Time.get_ticks_usec()
	RenderingServer.frame_pre_draw.connect(pre_draw)
	for block in 2:
		await _measure_source(canvas, mode, block, stamp)
	RenderingServer.frame_pre_draw.disconnect(pre_draw)
	DisplayServer.window_set_vsync_mode(previous)
	await _verify_static_pixels(canvas)
	await _verify_scheduling(canvas)


func _measure_source(canvas: Control, mode: String, block: int, stamp: Array) -> void:
	var cpu: Array[float] = []
	var starts: Array[float] = []
	var render: Array[float] = []
	var costs: Array[float] = []
	var calls: Array[int] = []
	for frame in SAMPLE_COUNT:
		await process_frame
		var start := Time.get_ticks_usec()
		var at := 0.3 + float(frame % 12) * 0.09 if mode == "normal" else AT
		canvas.seek(at, false)
		var source: SubViewport = canvas._glow_scene
		if source != null and mode in ["source", "children"]:
			source.render_target_update_mode = SubViewport.UPDATE_ONCE
			if mode == "children":
				for child: SubViewport in _child_surfaces(source):
					child.render_target_update_mode = SubViewport.UPDATE_ONCE
		var sought := Time.get_ticks_usec()
		await RenderingServer.frame_post_draw
		var done := Time.get_ticks_usec()
		cpu.append((sought - start) / 1000.0)
		starts.append((int(stamp[0]) - sought) / 1000.0)
		render.append((done - int(stamp[0])) / 1000.0)
		costs.append((done - sought) / 1000.0)
		calls.append(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME))
	var slow := costs.filter(func(time: float) -> bool: return time > LIMIT).size()
	print("source_mode=%s block=%d cpu=%s pre=%s render=%s draw=%s slow=%d calls=%d" % [
		mode, block, _probe_stats(cpu), _probe_stats(starts), _probe_stats(render), _probe_stats(costs),
		slow, calls.max()])


func _child_surfaces(source: SubViewport) -> Array[Node]:
	return source.find_children("*", "SubViewport", true, false)


# 描画完了後でもUPDATE_ONCEのNode側の値は残る。計測外で消して、次のseekが何を予約するかだけを調べる。
func _verify_scheduling(canvas: Control) -> void:
	var source: SubViewport = canvas._glow_scene
	if source == null: return
	var children := _child_surfaces(source)
	var filter: SubViewport = canvas._glows[0].filter
	source.render_target_update_mode = SubViewport.UPDATE_DISABLED
	filter.render_target_update_mode = SubViewport.UPDATE_DISABLED
	for child: SubViewport in children:
		child.render_target_update_mode = SubViewport.UPDATE_DISABLED
	canvas.seek(AT, false)
	_check(source.render_target_update_mode == SubViewport.UPDATE_DISABLED and filter.render_target_update_mode == SubViewport.UPDATE_DISABLED,
		"同じ時刻をもう一度指定しても元画面と発光の描画を予約しない")
	canvas.seek(AT + 0.09, false)
	_check(source.render_target_update_mode == SubViewport.UPDATE_ONCE and filter.render_target_update_mode == SubViewport.UPDATE_ONCE,
		"動きのある時刻への移動で元画面と発光の描画を予約する")
	var redraws := children.filter(func(child: SubViewport) -> bool:
		return child.render_target_update_mode != SubViewport.UPDATE_DISABLED).size()
	print("reservation parent=1 children=%d filter=1" % redraws)
	_check(children.size() == 1 and redraws == 0, "動かない子の合成は同じ画面を維持する")
	await RenderingServer.frame_post_draw


func _verify_static_pixels(canvas: Control) -> void:
	canvas.seek(AT, false)
	await process_frame
	await RenderingServer.frame_post_draw
	var held := root.get_texture().get_image().get_data()
	var source: SubViewport = canvas._glow_scene
	if not _check(source != null, "発光の元画面がある"): return
	source.render_target_update_mode = SubViewport.UPDATE_ONCE
	for child: SubViewport in _child_surfaces(source):
		child.render_target_update_mode = SubViewport.UPDATE_ONCE
	await process_frame
	await RenderingServer.frame_post_draw
	_check(held == root.get_texture().get_image().get_data(), "同じ時刻の元画面と子画面を描き直しても全画素は一致")
