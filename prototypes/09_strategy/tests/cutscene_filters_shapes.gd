# #905：図形（トリムパス・リピーター）・模様の塗り・ざらざらの陰影と見本のデータ。
# 画面ありで動かす：xvfb-run -a -s "-screen 0 1920x1080x24" godot --path . --script res://tests/cutscene_filters_shapes.gd
extends SceneTree

const Filters := preload("res://scripts/strategy/cutscene_filters.gd")
const SAMPLES := ["burst_shapes", "sector_transition", "memphis_pattern", "flat_grain"]
const OUT := "user://cutscene_filters"
const S := Vector2i(200, 200)
const C := Vector2(100, 100)

var _passed := 0
var _failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	var circle := await _make([_shape({"kind": "circle", "size": 40})])
	_check(_a(circle, C) > 0.99 and _a(circle, C + Vector2(38, 0)) > 0.99 and _a(circle, C + Vector2(42, 0)) < 0.01, "円：半径 40 の内側だけ塗る")
	var ring := await _make([_shape({"kind": "ring", "size": 40, "thickness": 10})])
	_check(_a(ring, C) < 0.01 and _a(ring, C + Vector2(0, -40)) > 0.99 and _a(ring, C + Vector2(0, -47)) < 0.01, "輪：真ん中は空き、半径 40 に太さ 10 の輪")
	var sector := await _make([_shape({"kind": "sector", "size": 50, "thickness": 0, "start_angle": 0, "end_angle": 90})])
	_check(_a(sector, C + Vector2(20, -20)) > 0.99 and _a(sector, C + Vector2(-20, 20)) < 0.01, "扇：0〜90 度（上から右）だけ塗る")
	var square := await _make([_shape({"kind": "rect", "size": 40})])
	var rounded := await _make([_shape({"kind": "rect", "size": 40, "corner": 15})])
	_check(_a(square, C + Vector2(38, 38)) > 0.99 and _a(rounded, C + Vector2(38, 38)) < 0.01, "四角：角の丸めで角が欠ける")
	var star := await _make([_shape({"kind": "star", "size": 50, "sides": 5, "inner_ratio": 40})])
	_check(_a(star, C + Vector2(0, -45)) > 0.99 and _a(star, C + Vector2(0, 45)) < 0.01, "星：上の頂点は塗り、下（頂点の間）は空く")
	var outline := await _make([_shape({"kind": "circle", "size": 40, "stroke": true, "line_width": 4})])
	_check(_a(outline, C) < 0.01 and _a(outline, C + Vector2(40, 0)) > 0.99, "線だけ：中は空き、輪郭だけ")
	var trimmed := await _make([_shape({"kind": "ring", "size": 40, "thickness": 8, "trim_start": 0, "trim_end": 50})])
	_check(_a(trimmed, C + Vector2(40, 0)) > 0.99 and _a(trimmed, C + Vector2(-40, 0)) < 0.01, "トリムパス：0〜50% で右半分だけ描く")
	var line := await _make([_shape({"kind": "line", "size": 60, "line_width": 6})])
	_check(_a(line, C + Vector2(0, -50)) > 0.99 and _a(line, C + Vector2(0, 10)) < 0.01, "線：中心から上へ長さ 60")
	var repeated := await _make([_shape({"kind": "circle", "size": 8, "center_y": 20, "copies": 4, "copy_rotation": 90})])
	var dots := 0
	for p: Vector2 in [Vector2(100, 40), Vector2(160, 100), Vector2(100, 160), Vector2(40, 100)]:
		if _a(repeated, p) > 0.99:
			dots += 1
	_check(dots == 4 and _a(repeated, C) < 0.01, "リピーター：中心のまわりに 90 度ずつ4つ並ぶ")
	var shrink := await _make([_shape({"kind": "circle", "size": 20, "center_x": 20, "copies": 3, "copy_offset_x": 60, "copy_scale": 50})])
	_check(_a(shrink, Vector2(40 + 18, 100)) > 0.99 and _a(shrink, Vector2(100 + 18, 100)) < 0.01 and _a(shrink, Vector2(100 + 8, 100)) > 0.99, "リピーター：ずらしながら小さくなる")

	var stripes := await _make([{"type": "fill", "properties": {"color": "#ffffffff"}}, {"type": "pattern", "properties": {"pattern": "stripes", "spacing": 20, "width": 50, "angle": 0}}])
	var dark := 0
	var light := 0
	for x in range(0, 200, 5):
		if stripes.get_pixel(x, 50).r < 0.1:
			dark += 1
		elif stripes.get_pixel(x, 50).r > 0.9:
			light += 1
	_check(dark > 10 and light > 10, "模様：縦の縞（白と黒がくり返す）")
	var inside := await _make([_shape({"kind": "circle", "size": 40}), {"type": "pattern", "properties": {"pattern": "dots", "spacing": 10, "width": 80}}])
	_check(_a(inside, Vector2(5, 5)) < 0.01, "模様：形の中だけ塗る（外は透明のまま）")
	var gray_dark := Image.create(64, 64, false, Image.FORMAT_RGBA8)
	gray_dark.fill(Color(0.1, 0.1, 0.1))
	var gray_light := Image.create(64, 64, false, Image.FORMAT_RGBA8)
	gray_light.fill(Color(0.95, 0.95, 0.95))
	var halftone := {"type": "pattern", "properties": {"pattern": "halftone", "spacing": 8, "angle": 0, "color": "#ff0000ff"}}
	var ht_dark := await _apply(ImageTexture.create_from_image(gray_dark), [halftone])
	var ht_light := await _apply(ImageTexture.create_from_image(gray_light), [halftone])
	_check(_red_share(ht_dark) > _red_share(ht_light) + 0.3, "ハーフトーン：暗い所ほど点が大きい（%.2f と %.2f）" % [_red_share(ht_dark), _red_share(ht_light)])

	var shaded := await _make([_shape({"kind": "circle", "size": 60, "color": "#e0a040ff"}),
		{"type": "grain_shade", "properties": {"angle": 90, "depth": 30, "strength": 90, "grain": 1, "seed": 1}}])
	_check(_dark_count(shaded, 140, 160) > _dark_count(shaded, 40, 60) + 20, "ざらざらの陰影：影の向き（右）のふちに暗い粒が多い")
	var under := await _make([_shape({"kind": "circle", "size": 40, "color": "#ff0000ff"}), {"type": "fill", "properties": {"color": "#0000ffff", "behind": true}}])
	var mid := under.get_pixelv(Vector2i(C))
	var corner := under.get_pixel(5, 5)
	_check(mid.r > 0.99 and mid.b < 0.01 and corner.b > 0.99 and corner.a > 0.99, "塗りを下に敷く：形はそのまま、まわりが塗られる")

	for name: String in SAMPLES:
		var recipe: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/cutscene_textures/%s.json" % name))
		var problem := Filters.validate(recipe.filters)
		_check(problem.is_empty(), "見本 %s のデータが検査を通る %s" % [name, problem])
		var chain := Filters.new()
		root.add_child(chain)
		chain.setup(null, recipe.filters, Vector2i(int(recipe.size[0]), int(recipe.size[1])))
		chain.update(0.2)
		await _frames()
		var early := chain.output.get_image()
		early.save_png(OUT.path_join(name + ".png"))
		chain.update(0.8)
		await _frames()
		var late := chain.output.get_image()
		if name in ["burst_shapes", "sector_transition"]:
			_check(early.get_data() != late.get_data(), "見本 %s は時間で動く" % name)
		chain.queue_free()
	_check(Filters.validate([{"type": "shape", "properties": {"kind": "heart"}}]) != "", "検査：図形の種類の選択肢に無い物は弾く")
	_check(Filters.validate([{"type": "shape", "properties": {"copies": 100}}]) != "", "検査：複製は64個まで")

	print("図形と模様　成功 %d、失敗 %d（絵：%s）" % [_passed, _failed, ProjectSettings.globalize_path(OUT)])
	await process_frame
	quit(0 if _failed == 0 else 1)


func _shape(props: Dictionary) -> Dictionary:
	return {"type": "shape", "properties": props}


func _make(filters: Array) -> Image:
	var chain := Filters.new()
	root.add_child(chain)
	chain.setup(null, filters, S)
	await _frames()
	var image := chain.output.get_image()
	chain.queue_free()
	return image


func _apply(source: Texture2D, filters: Array) -> Image:
	var chain := Filters.new()
	root.add_child(chain)
	chain.setup(source, filters)
	await _frames()
	var image := chain.output.get_image()
	chain.queue_free()
	return image


func _frames() -> void:
	for i in 4:
		await process_frame


func _a(image: Image, p: Vector2) -> float:
	return image.get_pixelv(Vector2i(p)).a


func _red_share(image: Image) -> float:
	var n := 0
	for y in image.get_height():
		for x in image.get_width():
			var c := image.get_pixel(x, y)
			if c.r > 0.5 and c.g < 0.3:
				n += 1
	return float(n) / float(image.get_width() * image.get_height())


func _dark_count(image: Image, x0: int, x1: int) -> int:
	var n := 0
	for y in range(70, 130):
		for x in range(x0, x1):
			var c := image.get_pixel(x, y)
			if c.a > 0.5 and c.r < 0.3:
				n += 1
	return n


func _check(ok: bool, label: String) -> bool:
	if ok:
		_passed += 1
		print("  ok  ", label)
	else:
		_failed += 1
		print("  NG  ", label)
	return ok
