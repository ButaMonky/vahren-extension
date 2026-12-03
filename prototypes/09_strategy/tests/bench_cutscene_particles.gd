# 同じ画面・再生位置で旧描画と新描画を比較し、処理段階ごとの実測を残す。
extends SceneTree

const Canvas := preload("res://scripts/strategy/cutscene_canvas.gd")
const Cuts := preload("res://scripts/strategy/cutscene_sample.gd")
const SIZE := Vector2i(1920, 1080)
const FRAMES := 120
const CHECK_TIMES := [4.25, 5.5, 4.25]

var _normal: Probe
var _legacy: Probe
var _failures := 0


class Probe extends Canvas:
	var legacy := false
	var submit_ms := 0.0
	var draws := 0
	var _reference_texture: GradientTexture2D

	func _draw_foreground() -> void:
		var started := Time.get_ticks_usec()
		if legacy:
			_draw_reference()
		else:
			super._draw_foreground()
		submit_ms = float(Time.get_ticks_usec() - started) / 1000.0
		draws += 1

	# 5ef9547 では毎回粒を求め、見える粒ごとに長方形を一つ描いていた。
	func _draw_reference() -> void:
		if _pose.is_empty():
			return
		var view := _stage_view()
		var stage := Rect2(view.origin, FRAME * view.x.x)
		if not _pose.particles.is_empty():
			if _reference_texture == null:
				_reference_texture = _make_reference_texture()
			var world := view * _camera_pose()
			for frame: Dictionary in _pose.particles:
				_draw_reference_band(frame, world, stage)
		for frame: Dictionary in _pose.effects:
			var color: Color = frame.pose.color
			color.a *= clampf(frame.pose.opacity, 0, 1)
			_foreground.draw_rect(stage, color)

	func _make_reference_texture() -> GradientTexture2D:
		var gradient := Gradient.new()
		gradient.offsets = PackedFloat32Array([0.0, 0.32, 1.0])
		gradient.colors = PackedColorArray([Color.WHITE, Color(1, 1, 1, 0.65), Color(1, 1, 1, 0)])
		var texture := GradientTexture2D.new()
		texture.width = 32
		texture.height = 32
		texture.fill = GradientTexture2D.FILL_RADIAL
		texture.fill_from = Vector2(0.5, 0.5)
		texture.fill_to = Vector2(1.0, 0.5)
		texture.gradient = gradient
		return texture

	func _draw_reference_band(frame: Dictionary, world: Transform2D, stage: Rect2) -> void:
		var tint: Color = frame.pose.color
		var alpha := tint.a
		var diameter := float(frame.pose.size) * world.x.x
		if alpha <= 0.0 or diameter <= 0.0:
			return
		var dimensions := Vector2.ONE * diameter
		var source_scale := _reference_texture.get_width() / diameter
		for particle: Vector3 in Cuts.particle_points(frame):
			if particle.z <= 0.0:
				continue
			var center := world * Vector2(particle.x, particle.y)
			var area := Rect2(center - dimensions * 0.5, dimensions)
			var clipped := stage.intersection(area)
			if not clipped.has_area():
				continue
			tint.a = alpha * particle.z
			if clipped == area:
				_foreground.draw_texture_rect(_reference_texture, area, false, tint)
			else:
				var source := Rect2((clipped.position - area.position) * source_scale, clipped.size * source_scale)
				_foreground.draw_texture_rect_region(_reference_texture, clipped, source, tint)


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var forward: Array[float] = []
	for i in FRAMES:
		forward.append(4.125 + float(i) / 80.0)
	var reverse := forward.duplicate()
	reverse.reverse()
	if "--cpu" in OS.get_cmdline_user_args():
		for count in [0, 1, 10]:
			_cpu(_scene(count), count, forward, reverse)
		if "--collision" in OS.get_cmdline_user_args():
			var collision := _scene(1)
			collision.tracks[1].emitter.colliders = [{"shape":"segment", "a":[0.0, 675.0],
				"b":[1920.0, 675.0], "response":"bounce", "restitution":0.6}]
			_cached_cpu(collision, 1, forward, reverse, "床あり")
		quit(int(_failures != 0))
		return
	if DisplayServer.get_name() == "headless":
		_check(false, "画面の比較にはウィンドウが必要")
		quit(1)
		return
	root.size = SIZE
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	_legacy = Probe.new()
	_legacy.legacy = true
	_normal = Probe.new()
	for canvas: Probe in [_legacy, _normal]:
		canvas.size = Vector2(SIZE)
		root.add_child(canvas)
		canvas.hide()
	await RenderingServer.frame_post_draw
	if not _check(Vector2i(root.get_texture().get_size()) == SIZE, "画面は1920×1080"):
		quit(1)
		return
	if not await _verify_images():
		quit(1)
		return
	var args := OS.get_cmdline_user_args()
	if "--pixels" not in args:
		var rid := root.get_viewport_rid()
		RenderingServer.viewport_set_measure_render_time(rid, true)
		for count in [0, 1, 10]:
			var document := _scene(count)
			_cpu(document, count, forward, reverse)
			await _measure(_legacy, document, count, "従来", "前進", forward)
			await _measure(_normal, document, count, "変更後", "前進", forward)
			await _measure(_normal, document, count, "変更後", "逆向き", reverse)
			await _measure(_legacy, document, count, "従来", "逆向き", reverse)
	print("粒子の画面比較　失敗 %d" % _failures)
	quit(int(_failures != 0))


func _scene(count: int) -> Dictionary:
	var tracks: Array = [{"id":"camera", "kind":"camera", "start":0.0, "end":8.0,
		"keys":{"x":[[0.0, 960.0], [8.0, 985.0]], "zoom":[[0.0, 0.96], [8.0, 1.04]]}}]
	var xs := [940.0, 980.0, 17.0, 1895.0, 420.0, 1500.0, 950.0, -20.0, 1930.0, 1125.0]
	var colors := ["#ff973ddd", "#7d6cf4bd", "#e8efefa7", "#6fdcabba"]
	for i in count:
		var emitter := Cuts.EMITTER_DEFAULT.duplicate()
		emitter.merge({"rate":60, "lifetime":4.0, "speed":float(35 + i * 5), "gravity":64.0,
			"spread":72.0, "angle":float((i * 43) % 360), "seed":213 + i}, true)
		var x: float = xs[i]
		tracks.append({"id":"sparks_%d" % i, "kind":"particle", "start":0.0, "end":8.0,
			"emitter":emitter, "properties":{"x":x, "y":530.0 + float(i % 3) * 18.0,
			"size":28.0 + float(i), "opacity":0.88, "color":colors[i % colors.size()]},
			"keys":{"x":[[0.0, x-14.0, "inout"], [4.75, x+12.0], [5.0, x], [8.0, x]]}})
	return {"duration":8.0, "tracks":tracks}


func _activate(canvas: Probe, document: Dictionary) -> void:
	_normal.visible = canvas == _normal
	_legacy.visible = canvas == _legacy
	canvas.present(document)


func _picture(canvas: Probe, time: float) -> PackedByteArray:
	canvas.seek(time)
	await RenderingServer.frame_post_draw
	return root.get_texture().get_image().get_data()


func _verify_images() -> bool:
	_activate(_legacy, _scene(0))
	await RenderingServer.frame_post_draw
	var blank := await _picture(_legacy, CHECK_TIMES[0])
	for count in [0, 1, 10]:
		var document := _scene(count)
		_activate(_legacy, document)
		await RenderingServer.frame_post_draw
		var expected: Array[PackedByteArray] = []
		for time: float in CHECK_TIMES:
			expected.append(await _picture(_legacy, time))
		_activate(_normal, document)
		await RenderingServer.frame_post_draw
		var matches := true
		for i in CHECK_TIMES.size():
			var image := await _picture(_normal, CHECK_TIMES[i])
			matches = matches and image == expected[i]
		var distinct := expected[0] != blank if count > 0 else expected[0] == blank
		if not _check(matches and distinct and expected[0] == expected[2], "%d帯で旧画面と往復シークの画素が一致" % count):
			return false
	var editable := _scene(1)
	const AT := 5.5
	_activate(_normal, editable)
	await RenderingServer.frame_post_draw
	var before := await _picture(_normal, AT)
	editable.tracks[1].keys.x[1][1] = 1350.0
	var after := await _picture(_normal, AT)
	_activate(_legacy, editable)
	await RenderingServer.frame_post_draw
	var expected_after := await _picture(_legacy, AT)
	if not _check(before != after and after == expected_after, "同じ時刻で発生済みの粒のキーを書き換えても画面が更新される"):
		return false

	# 現在の値も出生時の値も同じで、帯の開始だけをずらす。
	var retimed := _scene(1)
	retimed.tracks[1].erase("keys")
	_activate(_normal, retimed)
	await RenderingServer.frame_post_draw
	before = await _picture(_normal, AT)
	retimed.tracks[1].start = 0.75
	after = await _picture(_normal, AT)
	_activate(_legacy, retimed)
	await RenderingServer.frame_post_draw
	expected_after = await _picture(_legacy, AT)
	return _check(before != after and after == expected_after, "同じ時刻で帯の開始だけを変えても粒の年齢が画面に反映される")


# 画面を持たない計測でも、時刻評価と点の計算、画角への投影を別々に測る。
func _cpu(document: Dictionary, count: int, forward: Array, reverse: Array) -> void:
	for time: float in forward:
		for frame: Dictionary in Cuts.sample(document, time).particles:
			Cuts.particle_points(frame)
	_cpu_direction(document, count, "前進", forward)
	_cpu_direction(document, count, "逆向き", reverse)
	_cached_cpu(document, count, forward, reverse)


func _cpu_direction(document: Dictionary, count: int, direction: String, times: Array) -> void:
	var shot_times := PackedFloat64Array()
	var samples := PackedFloat64Array()
	var projection := PackedFloat64Array()
	var max_live := 0
	var max_visible := 0
	var max_clipped := 0
	for time: float in times:
		var started := Time.get_ticks_usec()
		var pose := Cuts.sample(document, time)
		var points_started := Time.get_ticks_usec()
		var all: Array[PackedVector3Array] = []
		var live := 0
		for track: Dictionary in pose.particles:
			var dots := Cuts.particle_points(track)
			all.append(dots)
			live += dots.size()
		var projection_started := Time.get_ticks_usec()
		var visible := _project(pose, all)
		var finished := Time.get_ticks_usec()
		shot_times.append(float(points_started - started) / 1000.0)
		samples.append(float(projection_started - points_started) / 1000.0)
		projection.append(float(finished - projection_started) / 1000.0)
		max_live = maxi(max_live, live)
		max_visible = maxi(max_visible, visible.x)
		max_clipped = maxi(max_clipped, visible.y)
	_check(max_live == count * 240 and (max_visible > 0 if count > 0 else max_visible == 0)
		and (count != 10 or max_clipped > 0), "%d帯 %sの粒数と画角の端を確認" % [count, direction])
	print("CPU %d帯 %s 粒=%d 表示=%d 端=%d 場面=%s 粒=%s 投影=%s ms" %
		[count, direction, max_live, max_visible, max_clipped, _stats(shot_times), _stats(samples), _stats(projection)])


func _cached_cpu(document: Dictionary, count: int, forward: Array, reverse: Array, scene_label := "床なし") -> void:
	var sampler: Variant = Cuts
	var kind: Variant = sampler.get_script_constant_map().get("ParticleBirths")
	if kind == null or count == 0:
		return
	var caches: Array = []
	var previous: Array = Cuts.sample(document, forward[0]).particles
	# 帯ごとに保持する実装と同じ条件にし、最初に値を照合する。
	var same := true
	for frame: Dictionary in previous:
		var cache: Variant = kind.new()
		cache.update_track(frame.track)
		caches.append(cache)
		same = same and sampler.particle_points(frame, cache) == Cuts.particle_points(frame)
	if not _check(same, "%d帯で発生位置のキャッシュと再計算が一致" % count):
		return
	for time: float in forward:
		var frames: Array = Cuts.sample(document, time).particles
		for i in frames.size():
			sampler.particle_points(frames[i], caches[i])
	for entry: Array in [["前進", forward], ["逆向き", reverse]]:
		var cached := PackedFloat64Array()
		var uncached := PackedFloat64Array()
		for time: float in entry[1]:
			var frames: Array = Cuts.sample(document, time).particles
			var started := Time.get_ticks_usec()
			for i in frames.size():
				sampler.particle_points(frames[i], caches[i])
			var middle := Time.get_ticks_usec()
			for frame: Dictionary in frames:
				Cuts.particle_points(frame)
			cached.append(float(middle - started) / 1000.0)
			uncached.append(float(Time.get_ticks_usec() - middle) / 1000.0)
		print("CPU %d帯 %s %s 粒の再計算=%s 発生位置を保持=%s ms" %
			[count, scene_label, entry[0], _stats(uncached), _stats(cached)])

func _project(pose: Dictionary, all: Array[PackedVector3Array]) -> Vector2i:
	var zoom := clampf(float(pose.camera.zoom), 0.1, 12.0)
	var middle := Vector2(SIZE) * 0.5
	var transform := Transform2D(Vector2.RIGHT * zoom, Vector2.DOWN * zoom,
		middle - Vector2(pose.camera.x, pose.camera.y) * zoom)
	var stage := Rect2(Vector2.ZERO, Vector2(SIZE))
	var visible := Vector2i.ZERO
	for i in all.size():
		var size := Vector2.ONE * float(pose.particles[i].pose.size) * zoom
		for particle: Vector3 in all[i]:
			if particle.z <= 0.0:
				continue
			var center := transform * Vector2(particle.x, particle.y)
			var area := Rect2(center - size * 0.5, size)
			var clipped := stage.intersection(area)
			if clipped.has_area():
				visible.x += 1
				visible.y += int(not stage.encloses(area))
	return visible


func _measure(canvas: Probe, document: Dictionary, count: int, path: String, direction: String, times: Array) -> void:
	_activate(canvas, document)
	for time: float in times:
		canvas.seek(time)
		await RenderingServer.frame_post_draw
	var wall := PackedFloat64Array()
	var submit := PackedFloat64Array()
	var gpu := PackedFloat64Array()
	var rid := root.get_viewport_rid()
	for time: float in times:
		var started := Time.get_ticks_usec()
		var prev_draws := canvas.draws
		canvas.seek(time)
		await RenderingServer.frame_post_draw
		wall.append(float(Time.get_ticks_usec() - started) / 1000.0)
		submit.append(canvas.submit_ms if prev_draws != canvas.draws else 0.0)
		gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(rid))
	print("GUI %d帯 %s %s 描画完了=%s 提出=%s GPU=%s ms" %
		[count, path, direction, _stats(wall), _stats(submit), _stats(gpu)])


func _stats(values: PackedFloat64Array) -> String:
	values.sort()
	var middle := values.size() >> 1
	var median := (values[middle-1] + values[middle]) * 0.5
	return "%.3f/%.3f/%.3f" % [median, values[ceili(values.size() * 0.95) - 1], values[-1]]


func _check(ok: bool, label: String) -> bool:
	if not ok:
		_failures += 1
		print("NG: ", label)
	else:
		print("OK: ", label)
	return ok
