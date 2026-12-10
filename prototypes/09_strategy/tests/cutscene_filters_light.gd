# #901：生成する光（放射の筋・光芒・レンズフレア）と見本のデータ。
# 画面ありで動かす：xvfb-run -a -s "-screen 0 1920x1080x24" godot --path . --script res://tests/cutscene_filters_light.gd
extends SceneTree

const Filters := preload("res://scripts/strategy/cutscene_filters.gd")
const SAMPLES := ["warp_tunnel", "radial_background", "light_burst", "lens_flare_warm", "lens_flare_blue", "anime_flare"]
const OUT := "user://cutscene_filters"

var _passed := 0
var _failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	var size := Vector2i(256, 256)
	var black := {"type": "fill", "properties": {"color": "#000000ff"}}

	var streaks := {"type": "radial_streaks", "properties": {"count": 90, "inner": 30, "length_min": 40, "length_max": 90, "intensity": 150, "seed": 1}}
	var s1 := await _make([black, streaks], size)
	_check(_lum(s1.get_pixel(128, 128)) < 0.02, "放射の筋：中心の抜きは暗いまま")
	_check(_bright_count(s1, 0.2) > 200, "放射の筋：まわりに明るい筋がある")
	var other_seed := streaks.duplicate(true)
	other_seed.properties.seed = 2
	_check(not _same(s1, await _make([black, other_seed], size)), "放射の筋：種を変えると筋の並びが変わる")
	var flowing := streaks.duplicate(true)
	flowing.properties.speed = 1.0
	var chain := Filters.new()
	root.add_child(chain)
	chain.setup(null, [black, flowing], size)
	await _frames()
	var f0 := chain.output.get_image()
	chain.update(0.4)
	await _frames()
	_check(not _same(f0, chain.output.get_image()), "放射の筋：速さを付けると時間で外へ流れる")
	chain.queue_free()
	var only := streaks.duplicate(true)
	only.properties.light_only = true
	var lo := await _make([only], size)
	_check(lo.get_pixel(128, 128).a < 0.02 and _bright_count(lo, 0.2) > 200, "放射の筋：光だけにすると筋の外は透明")

	var rays := {"type": "light_rays", "properties": {"rays": 4, "length": 90, "width": 3, "jitter": 0, "rotation": 0, "core": 4, "seed": 1}}
	var r1 := await _make([black, rays], size)
	_check(_lum(r1.get_pixel(128 + 60, 128)) > _lum(r1.get_pixel(128 + 42, 128 + 42)) + 0.1, "光芒：筋の向き（右）が筋の間（斜め）より明るい")
	_check(_lum(r1.get_pixel(128, 128)) > 0.9, "光芒：芯が光る")

	var flare := {"type": "lens_flare", "properties": {"center_x": 25, "center_y": 25, "ghosts": 6, "halo_radius": 40, "halo_width": 8, "sparkles": 0, "seed": 1}}
	var fl := await _make([black, flare], size)
	_check(_lum(fl.get_pixel(64, 64)) > 0.9, "レンズフレア：光の位置が明るい")
	var halo := fl.get_pixel(64 + int(0.40 * 128), 64)
	_check(maxf(halo.r, maxf(halo.g, halo.b)) - minf(halo.r, minf(halo.g, halo.b)) > 0.05, "レンズフレア：虹の輪に色がある")
	var lit_far := 0
	for i in range(10, 60):
		var t := float(i) / 40.0
		var p := Vector2(64, 64) + Vector2(64, 64) * t
		if p.x < 256 and p.y < 256 and _lum(fl.get_pixelv(Vector2i(p))) > 0.04:
			lit_far += 1
	_check(lit_far > 3, "レンズフレア：光から画面の中心を通る線の上にゴーストが並ぶ")
	var sparkly := flare.duplicate(true)
	sparkly.properties.sparkles = 20
	_check(not _same(fl, await _make([black, sparkly], size)), "レンズフレア：キラキラを足すと絵が変わる")

	for name: String in SAMPLES:
		var recipe: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/cutscene_textures/%s.json" % name))
		var problem := Filters.validate(recipe.filters)
		_check(problem.is_empty(), "見本 %s のデータが検査を通る %s" % [name, problem])
		var image := await _make(recipe.filters, Vector2i(int(recipe.size[0]), int(recipe.size[1])))
		image.save_png(OUT.path_join(name + ".png"))
		_check(_bright_count(image, 0.3) > 50, "見本 %s に光が描かれる" % name)

	_check(Filters.validate([{"type": "lens_flare", "properties": {"ghosts": 40}}]) != "", "検査：ゴーストは12個まで")

	print("生成する光　成功 %d、失敗 %d（絵：%s）" % [_passed, _failed, ProjectSettings.globalize_path(OUT)])
	await process_frame
	quit(0 if _failed == 0 else 1)


func _make(filters: Array, canvas: Vector2i) -> Image:
	var c := Filters.new()
	root.add_child(c)
	c.setup(null, filters, canvas)
	await _frames()
	var image := c.output.get_image()
	c.queue_free()
	return image


func _frames() -> void:
	for i in 4:
		await process_frame


func _lum(c: Color) -> float:
	return (c.r * 0.299 + c.g * 0.587 + c.b * 0.114) * c.a


func _bright_count(image: Image, level: float) -> int:
	var n := 0
	for y in range(0, image.get_height(), 4):
		for x in range(0, image.get_width(), 4):
			if _lum(image.get_pixel(x, y)) > level:
				n += 1
	return n


func _same(a: Image, b: Image) -> bool:
	return a.get_data() == b.get_data()


func _check(ok: bool, label: String) -> bool:
	if ok:
		_passed += 1
		print("  ok  ", label)
	else:
		_failed += 1
		print("  NG  ", label)
	return ok
