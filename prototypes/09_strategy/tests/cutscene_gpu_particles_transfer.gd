# GPU の粒どうしの重ね方（Transfer Mode）：スクリーンと比較（明）。
# 粒だけの描き先に描いて色を戻すので、重なった所の色を式と比べる。
# 画面ありで動かす：xvfb-run -a -s "-screen 0 1920x1080x24" godot --path . --script res://tests/cutscene_gpu_particles_transfer.gd
extends SceneTree

const Gpu := preload("res://scripts/strategy/cutscene_gpu_particles.gd")
const ORIGIN := Vector2(160, 100)
var surface: SubViewport
var passed := 0
var failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	surface = SubViewport.new()
	surface.size = Vector2i(480, 220)
	surface.transparent_bg = true
	surface.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(surface)
	var c := Color(0.8, 0.4, 0.2)
	var op := 0.6
	# 1 粒だけなら、どの重ね方でも同じ色（掛け合わせ済みの色 = 色 × 濃さ）。
	for mode: String in ["normal", "screen", "lighten"]:
		var one := await _pixel({"count": 1, "transfer": mode, "opacity": op * 100.0})
		_check(_near(one, Color(c.r * op, c.g * op, c.b * op, op), 0.02), "%s：1 粒の色はそのまま（%s）" % [mode, _fmt(one)])
	# 2 粒が重なると：スクリーンは 1 − (1 − 色)²、比較（明）は 1 粒と同じ。
	var screen := await _pixel({"count": 2, "transfer": "screen", "opacity": op * 100.0})
	var s := func(v: float) -> float: return 1.0 - pow(1.0 - v * op, 2.0)
	_check(_near(screen, Color(s.call(c.r), s.call(c.g), s.call(c.b), 1.0 - pow(1.0 - op, 2.0)), 0.02), "スクリーン：重なると 1 − (1 − 色)²（%s）" % _fmt(screen))
	var lighten := await _pixel({"count": 2, "transfer": "lighten", "opacity": op * 100.0})
	# 元の色は「いちばん明るい色」に近い値（8 乗の平均で近づけるので、同じ色が 2 つ重なると 5% ほど明るい）。濃さは重なった分だけ濃い。
	var cover := 1.0 - pow(1.0 - op, 2.0)
	var k := pow(2.0 * op / cover, 1.0 / 8.0)
	_check(_near(lighten, Color(c.r * k * cover, c.g * k * cover, c.b * k * cover, cover), 0.02), "比較（明）：同じ色が重なっても元の色はほぼ同じ（%s）" % _fmt(lighten))
	# 比較（明）：赤と緑が重なると、色ごとに明るい方（黄色）。
	var mixed := await _pixel({"count": 2, "transfer": "lighten", "color_random": 0, "color_mode": "random_gradient",
		"random_gradient": [[0.0, "#ff0000"], [0.499, "#ff0000"], [0.5, "#00ff00"], [1.0, "#00ff00"]], "seed": 4})
	_check(mixed.r > 0.9 and mixed.g > 0.9 and mixed.b < 0.05, "比較（明）：赤と緑の重なりは色ごとに明るい方（%s）" % _fmt(mixed))
	# 位置：別の描き先に描いても、ふつうと同じ所に出る（親の画面が動いていても）。
	surface.canvas_transform = Transform2D(0.0, Vector2(37, -12))
	var a := _center(await _image({"count": 1, "transfer": "normal", "velocity": 150, "angle": 120}, 0.4))
	var b := _center(await _image({"count": 1, "transfer": "screen", "velocity": 150, "angle": 120}, 0.4))
	var l := _center(await _image({"count": 1, "transfer": "lighten", "velocity": 150, "angle": 120}, 0.4))
	_check(a.x >= 0.0 and a.distance_to(b) < 0.6 and a.distance_to(l) < 0.6, "画面が動いていても、ふつうと同じ所に描く（%s・%s・%s）" % [a, b, l])
	surface.canvas_transform = Transform2D.IDENTITY
	# 動きのぶれと一緒でも、止まっている粒の色は変わらない。
	for mode: String in ["screen", "lighten"]:
		var plain := await _pixel({"count": 2, "transfer": mode, "opacity": op * 100.0})
		var blurred := await _pixel({"count": 2, "transfer": mode, "opacity": op * 100.0, "motion_blur": {"samples": 6}})
		_check(_near(plain, blurred, 0.02), "%s：動きのぶれを入れても止まった粒の色は同じ" % mode)
	# 巻き戻し・帯の不透明度。
	var node := _spawn({"count": 30, "direction": "uniform", "velocity": 120, "transfer": "screen"})
	var first := await _frame(node, 0.7)
	await _frame(node, 0.2)
	_check(first.get_data() == (await _frame(node, 0.7)).get_data(), "巻き戻しても同じ絵")
	node.set_band_opacity(0.0)
	_check(_center(await _frame(node, 0.7)).x < 0.0, "帯の不透明度が効く")
	node.free()
	_check(not Gpu.validate({"transfer": "overlay"}).is_empty() and Gpu.validate({"transfer": "lighten"}).is_empty(), "検査：重ね方は normal・screen・lighten")
	surface.free()
	print("GPU の粒（重ね方）　成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed != 0))


func _spawn(settings: Dictionary) -> Node2D:
	var config := {"behavior": "explode", "direction": "directional", "angle": 90, "spread": 0, "velocity": 0,
		"life": 3.0, "shape": "square", "size": 24, "color": "#cc6633"}
	config.merge(settings, true)
	var node := Gpu.new()
	surface.add_child(node)
	node.position = ORIGIN
	var problem := node.setup(config)
	if not problem.is_empty():
		_check(false, "設定を読み込む：" + problem)
	return node


func _image(settings: Dictionary, at := 0.5) -> Image:
	var node := _spawn(settings)
	var image := await _frame(node, at)
	node.free()
	return image


func _pixel(settings: Dictionary) -> Color:
	return (await _image(settings)).get_pixelv(ORIGIN)


func _frame(node: Node2D, at: float) -> Image:
	node.set_time(at)
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw
	return surface.get_texture().get_image()


func _center(image: Image) -> Vector2:
	var sum := Vector2.ZERO
	var n := 0
	for y in image.get_height():
		for x in image.get_width():
			if image.get_pixel(x, y).a > 0.3:
				sum += Vector2(x + 0.5, y + 0.5)
				n += 1
	return sum / n if n > 0 else Vector2(-1, -1)


func _near(a: Color, b: Color, tolerance: float) -> bool:
	return absf(a.r - b.r) < tolerance and absf(a.g - b.g) < tolerance and absf(a.b - b.b) < tolerance and absf(a.a - b.a) < tolerance


func _fmt(c: Color) -> String:
	return "%.2f, %.2f, %.2f, %.2f" % [c.r, c.g, c.b, c.a]


func _check(ok: bool, label: String) -> void:
	if ok:
		passed += 1
		print("  ok  ", label)
	else:
		failed += 1
		print("  NG  ", label)
