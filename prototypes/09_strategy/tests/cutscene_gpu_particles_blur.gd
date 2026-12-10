# GPU の粒の動きのぶれ（モーションブラー）：同じ粒を少しずつずらした時刻で何回か描いて重ねる。
# 画面ありで動かす：xvfb-run -a -s "-screen 0 1920x1080x24" godot --path . --script res://tests/cutscene_gpu_particles_blur.gd
extends SceneTree

const Gpu := preload("res://scripts/strategy/cutscene_gpu_particles.gd")
const ORIGIN := Vector2(100, 100)
var surface: SubViewport
var passed := 0
var failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	surface = SubViewport.new()
	surface.size = Vector2i(640, 200)
	surface.transparent_bg = true
	surface.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(surface)
	var moving := {"velocity": 600}
	var plain := await _shot(moving, {}, 0.5)
	var off := await _shot(moving, {"samples": 1}, 0.5)
	_check(plain.get_data() == off.get_data(), "回数 1 ならぶれない（今までと同じ絵）")
	var sharp := _extent(plain)
	var blurred := await _shot(moving, {"samples": 8}, 0.5)
	var b := _extent(blurred)
	# 600 px/秒、180 度・30 コマ → 1/60 秒開く → 10 px ぶれる。8 回の描きの端から端は その 7/8（8.75 px）。
	_check(absf((b.y - b.x) - (sharp.y - sharp.x) - 8.75) < 2.0, "180 度・30 コマ：動く向きに 10 px ほど伸びる（%.0f → %.0f px）" % [sharp.y - sharp.x, b.y - b.x])
	_check(absf((b.x + b.y) - (sharp.x + sharp.y)) < 2.0, "開き始め -90 度：ぶれはそのコマを真ん中に前後へ")
	var wide := _extent(await _shot(moving, {"samples": 8, "shutter_angle": 360}, 0.5))
	_check(absf((wide.y - wide.x) - (sharp.y - sharp.x) - 17.5) < 2.5, "360 度：1 コマ分（20 px）伸びる（%.0f px）" % (wide.y - wide.x))
	var ahead := _extent(await _shot(moving, {"samples": 8, "shutter_phase": 0}, 0.5))
	_check(absf((ahead.x + ahead.y) / 2.0 - (sharp.x + sharp.y) / 2.0 - 5.0) < 2.0, "開き始め 0 度：ぶれが先へ寄る（真ん中が 5 px 先）")
	# 止まっている粒は、何回重ねても元の濃さのまま（ふつう・加算とも）。
	var still := {"velocity": 0, "opacity": 70}
	var a1 := (await _shot(still, {}, 0.5)).get_pixelv(ORIGIN)
	var a8 := (await _shot(still, {"samples": 8}, 0.5)).get_pixelv(ORIGIN)
	_check(absf(a1.a - a8.a) < 0.02 and absf(a1.r - a8.r) < 0.02, "止まっている粒は濃さが変わらない（%.3f と %.3f）" % [a1.a, a8.a])
	var add := {"velocity": 0, "opacity": 60, "blend": 100}
	var d1 := (await _shot(add, {}, 0.5)).get_pixelv(ORIGIN)
	var d8 := (await _shot(add, {"samples": 8}, 0.5)).get_pixelv(ORIGIN)
	_check(absf(d1.r - d8.r) < 0.02, "加算の粒も明るさが変わらない（%.3f と %.3f）" % [d1.r, d8.r])
	# 巻き戻し・帯の不透明度・子の粒。
	var node := _spawn(moving, {"samples": 6})
	var first := await _frame(node, 0.5)
	await _frame(node, 0.1)
	_check(first.get_data() == (await _frame(node, 0.5)).get_data(), "巻き戻しても同じ絵")
	node.set_band_opacity(0.0)
	_check(_extent(await _frame(node, 0.5)).x < 0.0, "帯の不透明度は、ずらした描きの全部に効く")
	_check(node._blur.size() == 5, "6 回なら、ずらした描きを 5 つ足す")
	node.free()
	var parent := _spawn({"velocity": 300, "children": {"mode": "end", "count": 2, "life": 0.5}}, {"samples": 4})
	_check(parent._children != null and parent._children._blur.size() == 3, "子の粒も同じ動きのぶれで描く")
	parent.free()
	_check(not Gpu.validate({"motion_blur": {"samples": 0}}).is_empty() and not Gpu.validate({"motion_blur": {"samples": 2.5}}).is_empty()
		and not Gpu.validate({"motion_blur": {"samples": 17}}).is_empty(), "検査：回数は 1〜16 の整数")
	_check(not Gpu.validate({"motion_blur": {"fps": 0}}).is_empty() and not Gpu.validate({"motion_blur": {"angle": 90}}).is_empty(), "検査：fps と知らない項目")
	_check(Gpu.validate({"motion_blur": {"samples": 8, "shutter_angle": 270, "shutter_phase": -135, "fps": 60}}).is_empty(), "検査：正しい動きのぶれ")
	surface.free()
	print("GPU の粒（動きのぶれ）　成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed != 0))


func _spawn(settings: Dictionary, blur: Dictionary) -> Node2D:
	var config := {"behavior": "explode", "count": 1, "direction": "directional", "angle": 90, "spread": 0,
		"velocity": 600, "life": 3.0, "shape": "circle", "size": 20, "color": "#ff0000"}
	config.merge(settings, true)
	if not blur.is_empty():
		config["motion_blur"] = blur
	var node := Gpu.new()
	surface.add_child(node)
	node.position = ORIGIN
	var problem := node.setup(config)
	if not problem.is_empty():
		_check(false, "設定を読み込む：" + problem)
	return node


func _shot(settings: Dictionary, blur: Dictionary, at: float) -> Image:
	var node := _spawn(settings, blur)
	var image := await _frame(node, at)
	node.free()
	return image


func _frame(node: Node2D, at: float) -> Image:
	node.set_time(at)
	await process_frame
	await RenderingServer.frame_post_draw
	return surface.get_texture().get_image()


# 真ん中の行で、色が付いている左端と右端（無ければ -1）。
func _extent(image: Image) -> Vector2:
	var lo := -1.0
	var hi := -1.0
	for x in image.get_width():
		if image.get_pixel(x, int(ORIGIN.y)).a > 0.25:
			if lo < 0.0:
				lo = x
			hi = x + 1
	return Vector2(lo, hi)


func _check(ok: bool, label: String) -> void:
	if ok:
		passed += 1
		print("  ok  ", label)
	else:
		failed += 1
		print("  NG  ", label)
