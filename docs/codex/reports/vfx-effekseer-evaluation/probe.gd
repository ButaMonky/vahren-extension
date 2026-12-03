# 製品を起動せず、火・煙・閃光の読込と描画を確認する。
extends SceneTree

const LABELS := ["fire", "smoke", "flash"]
const POINTS := [Vector2(155, 188), Vector2(320, 188), Vector2(483, 188)]
const SIZE := Vector2i(640, 360)
const PATH := "res://effects/%s.efkefc"

var emitters: Array[Node2D] = []
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if not ClassDB.class_exists("EffekseerEmitter2D"):
		_check("アドオンの2D放出源を読み込める", false)
		quit(1)
		return
	if "measure" in OS.get_cmdline_user_args():
		await _measure()
		quit(int(failures > 0))
		return
	root.size = SIZE
	for i in LABELS.size():
		var resource := load(PATH % LABELS[i])
		_check(LABELS[i] + "・エフェクトを読む", resource != null)
		if resource == null:
			quit(1)
			return
		var emitter := ClassDB.instantiate("EffekseerEmitter2D") as Node2D
		emitter.set("effect", resource)
		emitter.set("autofree", false)
		emitter.position = POINTS[i]
		root.add_child(emitter)
		emitters.append(emitter)
	var camera := Camera2D.new()
	camera.position = Vector2(SIZE) * 0.5
	root.add_child(camera)
	camera.make_current()
	await _frames(5)
	var background := _image()
	for emitter: Node2D in emitters:
		emitter.call("play")
	await _frames(8)
	var active := _image()
	var digest := HashingContext.new()
	digest.start(HashingContext.HASH_SHA256)
	digest.update(active.get_data())
	print("active SHA256: ", digest.finish().hex_encode())
	for i in LABELS.size():
		var delta := _changes(background, active, POINTS[i], 44)
		var center := active.get_pixelv(Vector2i(POINTS[i]))
		print("pixels ", LABELS[i], " ", delta, " center=", center)
		_check(LABELS[i] + "・背景から画素が変わる", delta > 3)
		_check(LABELS[i] + "・元の画像の色で描画", _expected_color(i, center))
	for emitter: Node2D in emitters:
		emitter.set("paused", true)
	await _frames(2)
	var parked := _image()
	await _frames(10)
	_check("一時停止中は同じ絵", parked.get_data() == _image().get_data())
	var before_view := root.get_canvas_transform()
	camera.offset = Vector2(70, 0)
	camera.force_update_scroll()
	await _frames(2)
	var after_view := root.get_canvas_transform()
	var panned := _image()
	var shift := after_view.origin - before_view.origin
	var total := 0
	var changed := 0
	for y in range(150, 226):
		for x in range(445, 521):
			var point := Vector2i(x, y)
			var expected := parked.get_pixelv(point)
			if expected == background.get_pixelv(point):
				continue
			total += 1
			if panned.get_pixelv(point + Vector2i(shift)) != expected:
				changed += 1
	print("camera shift=", shift, " compared=", total, " changed=", changed)
	_check("2Dカメラの移動に放出源が追従する",
		absf(shift.x) >= 69.0 and total > 500 and changed < total * 0.1)
	camera.offset = Vector2.ZERO
	for emitter: Node2D in emitters:
		emitter.set("paused", false)
	await _frames(30)
	_check("再開すると粒子が時間で変わる", parked.get_data() != _image().get_data())
	_report_seek_api()
	var long_sample := await _replay_fire(45)
	var short_sample := await _replay_fire(12)
	var fresh := await _replay_fire(12)
	_check("長い時刻から停止・再生し直すと短い時刻の絵になる",
		long_sample.get_data() != short_sample.get_data() and short_sample.get_data() == fresh.get_data())
	print("Result: failures=", failures)
	quit(int(failures > 0))


# 逆向きのネイティブシークと区別し、先頭から既知のコマ数だけ再生する。
func _replay_fire(frames: int) -> Image:
	for emitter: Node2D in emitters:
		emitter.call("stop")
	await _frames(2)
	emitters[0].call("play")
	await _frames(frames)
	return _image()


func _report_seek_api() -> void:
	var methods := PackedStringArray()
	for method in ClassDB.class_get_method_list("EffekseerEmitter2D", true):
		if "seek" in method.name or "frame" in method.name or "seed" in method.name:
			methods.append(method.name)
	print("Seek/frame/seed methods: ", methods)


func _measure() -> void:
	root.size = Vector2i(1920, 1080)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	var rid := root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(rid, true)
	await _frames(30)
	await _measure_frames("empty", rid, 120)
	for i in LABELS.size():
		var emitter := ClassDB.instantiate("EffekseerEmitter2D") as Node2D
		emitter.set("effect", load(PATH % LABELS[i]))
		emitter.set("autofree", false)
		emitter.set("speed", 0.15)
		emitter.position = POINTS[i] * 3.0
		root.add_child(emitter)
		emitters.append(emitter)
	for i in emitters.size():
		emitters[i].set("speed", 0.2 if LABELS[i] == "flash" else 1.0)
		emitters[i].call("play")
	await create_timer(0.4).timeout
	for emitter: Node2D in emitters:
		emitter.set("speed", 0.12)
	var system := Engine.get_singleton("EffekseerSystem")
	print("active instances at start: ", system.call("get_total_instance_count"))
	await _measure_frames("three", rid, 120)
	print("active instances at end: ", system.call("get_total_instance_count"))


func _measure_frames(label: String, rid: RID, count: int) -> void:
	var wall: Array[float] = []
	var cpu: Array[float] = []
	var gpu: Array[float] = []
	var prev := Time.get_ticks_usec()
	for i in count:
		await RenderingServer.frame_post_draw
		var now := Time.get_ticks_usec()
		wall.append((now - prev) / 1000.0)
		cpu.append(RenderingServer.viewport_get_measured_render_time_cpu(rid))
		gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(rid))
		prev = now
	print("measure ", label, " ", root.size, " frames=", count)
	for record in [["wall", wall], ["viewport_cpu", cpu], ["viewport_gpu", gpu]]:
		var samples: Array = record[1]
		samples.sort()
		print(record[0], " p50=", samples[count / 2], " p95=", samples[ceilf(count * 0.95) - 1], " max=", samples.back())


func _frames(count: int) -> void:
	for i in count:
		await process_frame
		await RenderingServer.frame_post_draw


func _image() -> Image:
	return root.get_texture().get_image()


func _changes(base: Image, actual: Image, center: Vector2, radius: int) -> int:
	var count := 0
	for y in range(int(center.y) - radius, int(center.y) + radius):
		for x in range(int(center.x) - radius, int(center.x) + radius):
			if base.get_pixel(x, y) != actual.get_pixel(x, y):
				count += 1
	return count



func _expected_color(index: int, value: Color) -> bool:
	match index:
		0: return value.r > value.g + 0.08 and value.g > value.b + 0.02
		1: return value.b > value.g and value.g > value.r + 0.02
		2: return value.r > value.g and value.g > value.b + 0.2
	return false

func _check(label: String, passed: bool) -> void:
	print("OK " if passed else "NG ", label)
	if not passed:
		failures += 1
