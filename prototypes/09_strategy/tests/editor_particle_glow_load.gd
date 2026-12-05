# 同じ見せ場で粒の数と寿命を変え、三つの再生先で表示と負荷を比べる。
extends "res://tests/editor_particle_glow_seek.gd"

const CLUSTERS := 6
const LOAD_REGION := Rect2(1050, 260, 660, 430)
const SAMPLES := 72

var _dense := false
var _workload_reference := -1


func _run() -> void:
	_dense = OS.get_environment("VAHREN_PARTICLE_LOAD") == "dense"
	if _headed():
		root.mode = Window.MODE_WINDOWED
		root.borderless = true
		root.position = DisplayServer.screen_get_position()
		root.size = Vector2i(1920, 1080)
		await process_frame
		_check(root.size == Vector2i(1920, 1080), "実画面の計測寸法が1920×1080")
	await super._run()


func _particle_glow_shot() -> Dictionary:
	var shot := super._particle_glow_shot()
	for i in CLUSTERS:
		var origin := Vector2(1170 + float(i % 3) * 125.0, 410 + floorf(float(i) / 3.0) * 105.0)
		var sparks := _particle("load_%d" % i, origin, Color("#ffcc80"))
		sparks.end = 1.6
		sparks.properties.size = 26.0
		sparks.emitter.bursts = [[0, 192 if _dense else 8]]
		sparks.emitter.lifetime = 1.45 if _dense else 0.9
		sparks.emitter.speed = 96.0
		sparks.emitter.angle = 0.0
		sparks.emitter.spread = 180.0
		sparks.emitter.gravity = 40.0
		sparks.emitter.seed = 721 + i
		shot.tracks.append(sparks)
	var light: Dictionary = shot.tracks[1].duplicate(true)
	light.id = "load_glow"
	light.region = {"x": LOAD_REGION.position.x, "y": LOAD_REGION.position.y,
		"width": LOAD_REGION.size.x, "height": LOAD_REGION.size.y}
	shot.tracks.append(light)
	return shot


func _copies(canvas: Control) -> Array[int]:
	# 有効な発光だけが詰めて並ぶ。最後は負荷用なので除く。
	var result := super._copies(canvas)
	var last_active := result.rfind(BackBufferCopy.COPY_MODE_RECT)
	if last_active != -1:
		result.remove_at(last_active)
	return result


func _rewind_glow(canvas: Control, seek: Callable, label: String) -> Color:
	var result := await super._rewind_glow(canvas, seek, label)
	seek.call(ON)
	var initial := _living(canvas)
	_check(initial == CLUSTERS * (192 if _dense else 8), label + "：負荷用の粒が指定数だけ生きている")
	var initial_pixels := -1
	if _headed():
		initial_pixels = await _lit_pixels(canvas)
		_check(initial_pixels > 12, label + "：負荷用の粒が実画面で光る")
		if _workload_reference < 0:
			_workload_reference = initial_pixels
		else:
			_check(absi(initial_pixels - _workload_reference) <= 4, label + "：編集の下見と同じ範囲が光る")
	seek.call(DEAD)
	_check(_living(canvas) == (initial if _dense else 0), label + "：寿命の違いが再生位置に反映される")
	if _headed():
		var later_pixels := await _lit_pixels(canvas)
		_check(later_pixels > 12 if _dense else later_pixels == 0, label + "：寿命に合わせて実画面の光も消える")
	seek.call(ON)
	_check(_living(canvas) == initial, label + "：逆方向に移動すると同じ粒数に戻る")
	if _headed():
		_check(await _lit_pixels(canvas) == initial_pixels, label + "：巻き戻すと負荷用の光も同じ画素数に戻る")
		await _measure_load(seek, label)
	return result


func _living(canvas: Control) -> int:
	var count := 0
	for particle: Dictionary in canvas._pose.particles:
		if String(particle.id).begins_with("load_"):
			count += Cuts.particle_points(particle).size()
	return count


func _lit_pixels(canvas: Control) -> int:
	var image := await _pixels()
	var count := 0
	for y in range(280, 670, 10):
		for x in range(1070, 1690, 10):
			if _at(image, _stage_at(canvas, Vector2(x, y))).r > 0.35:
				count += 1
	return count


func _measure_load(seek: Callable, label: String) -> void:
	var mode := DisplayServer.window_get_vsync_mode()
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var times: Array[float] = []
	for frame in SAMPLES + 12:
		await process_frame
		var start := Time.get_ticks_usec()
		var step := frame % 24
		seek.call(0.25 + float(step if step < 12 else 23 - step) / 25.0)
		await RenderingServer.frame_post_draw
		if frame >= 12:
			times.append((Time.get_ticks_usec() - start) / 1000.0)
	DisplayServer.window_set_vsync_mode(mode)
	times.sort()
	print("%s %s %d frames p50 %.2f ms p95 %.2f ms max %.2f ms" % [
		label, "dense" if _dense else "light", SAMPLES, times[35], times[68], times.back()])
