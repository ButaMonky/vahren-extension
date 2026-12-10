# ぷっくり（平面の形をふくらませたように見せる陰とつや）。
# 画面ありで動かす：xvfb-run -a -s "-screen 0 1920x1080x24" godot --path . --script res://tests/cutscene_puffy.gd
extends SceneTree

const Filters := preload("res://scripts/strategy/cutscene_filters.gd")
const OUT := "user://cutscene_filters"

var _passed := 0
var _failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	var disc := _disc(Color(0.9, 0.5, 0.7))
	var puffy := await _apply(disc, [_pf({"size": 20})])
	var pad := (puffy.get_width() - 200) / 2
	var c := Vector2(pad + 100, pad + 100)
	var upper_left := puffy.get_pixelv(Vector2i(c + Vector2(-50, -50)))
	var lower_right := puffy.get_pixelv(Vector2i(c + Vector2(50, 50)))
	_check(upper_left.get_luminance() > lower_right.get_luminance() + 0.2, "光は左上から：左上のふちが明るく、右下のふちが暗い（%.2f / %.2f）" % [upper_left.get_luminance(), lower_right.get_luminance()])
	var middle := puffy.get_pixelv(Vector2i(c))
	_check(absf(middle.r - 0.9 * (0.45 + 0.75 * 0.7071)) < 0.15 and middle.r > middle.g, "真ん中は平らで元の色に近い（%s）" % middle)
	_check(puffy.get_pixelv(Vector2i(c + Vector2(80, 0))).a < 0.01 and puffy.get_pixelv(Vector2i(c + Vector2(68, 0))).a > 0.99, "形は変わらない（外は透明のまま）")
	var brightest := 0.0
	var spot := Vector2.ZERO
	for y in range(-70, 71, 2):
		for x in range(-70, 71, 2):
			var p := puffy.get_pixelv(Vector2i(c + Vector2(x, y)))
			if p.a > 0.99 and p.get_luminance() > brightest:
				brightest = p.get_luminance()
				spot = Vector2(x, y)
	_check(brightest > 0.9 and spot.x < 0 and spot.y < 0, "つやは左上のふち寄りに出る（%s、%.2f）" % [spot, brightest])
	var from_right := await _apply(disc, [_pf({"size": 20, "light_angle": 90})])
	_check(from_right.get_pixelv(Vector2i(c + Vector2(68, 0))).get_luminance() > from_right.get_pixelv(Vector2i(c + Vector2(-68, 0))).get_luminance() + 0.2, "光の向きを右にすると右が明るい")
	var tinted := await _apply(disc, [_pf({"size": 20, "shade_color": "#ff0060ff", "highlight_strength": 0})])
	var dark_side := tinted.get_pixelv(Vector2i(c + Vector2(45, 45)))
	_check(dark_side.r > dark_side.g * 2.0, "陰の色を選ぶと陰がその色寄りになる（%s）" % dark_side)
	var flat := await _apply(disc, [_pf({"size": 20, "depth": 0, "highlight_strength": 0, "rim": 0})])
	_check(absf(flat.get_pixelv(Vector2i(c + Vector2(-55, -55))).r - flat.get_pixelv(Vector2i(c + Vector2(55, 55))).r) < 0.02, "ふくらみ 0 なら陰は付かない")
	_check(Filters.validate([_pf({"light_height": 120})]) != "", "検査：光の高さは 0〜90 度")

	# 見本：文字（太い所と細い所）に、つやつやのぷっくり。
	var a := await _apply(await _text("Balloon", 200, Color("#b9a6f0")), [_pf({"size": 32, "depth": 100, "shade_color": "#5a3fa0ff", "shininess": 60, "sharpness": 40, "rim": 60}),
		{"type": "shadow", "properties": {"x": 6, "y": 10, "density": 35, "diffusion": 12}}])
	var b := await _apply(await _text("Puffy", 220, Color("#f28cbc")), [_pf({"size": 36, "depth": 110, "shade_color": "#c0306aff", "shininess": 80, "sharpness": 70, "highlight_strength": 100, "rim": 70}),
		{"type": "shadow", "properties": {"x": 8, "y": 12, "density": 30, "diffusion": 16}}])
	_save_sheet([a, b], [Color("#eef6ff"), Color("#7fe6dd")])
	print("ぷっくり　成功 %d、失敗 %d" % [_passed, _failed])
	await process_frame
	quit(0 if _failed == 0 else 1)


func _pf(props: Dictionary) -> Dictionary:
	return {"type": "puffy", "properties": props}


func _disc(color: Color) -> ImageTexture:
	var image := Image.create(200, 200, false, Image.FORMAT_RGBA8)
	image.fill(Color(0, 0, 0, 0))
	for y in 200:
		for x in 200:
			if Vector2(x + 0.5, y + 0.5).distance_to(Vector2(100, 100)) < 75:
				image.set_pixel(x, y, color)
	return ImageTexture.create_from_image(image)


func _text(word: String, size: int, color: Color) -> ImageTexture:
	var vp := SubViewport.new()
	vp.size = Vector2i(size * word.length() * 7 / 10 + 80, size + 80)
	vp.transparent_bg = true
	vp.disable_3d = true
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	var label := Label.new()
	label.text = word
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_outline_color", color)
	label.add_theme_constant_override("outline_size", size / 6)
	label.position = Vector2(40, 30)
	vp.add_child(label)
	root.add_child(vp)
	await _frames()
	var image := vp.get_texture().get_image()
	vp.queue_free()
	return ImageTexture.create_from_image(image)


func _save_sheet(images: Array, backs: Array) -> void:
	var w := 0
	var h := 0
	for image: Image in images:
		w = maxi(w, image.get_width())
		h += image.get_height()
	var sheet := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var y := 0
	for i in images.size():
		var image: Image = images[i]
		sheet.fill_rect(Rect2i(0, y, w, image.get_height()), backs[i])
		image.convert(Image.FORMAT_RGBA8)
		sheet.blend_rect(image, Rect2i(Vector2i.ZERO, image.get_size()), Vector2i((w - image.get_width()) / 2, y))
		y += image.get_height()
	sheet.save_png(OUT.path_join("puffy.png"))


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


func _check(ok: bool, label: String) -> bool:
	if ok:
		_passed += 1
		print("  ok  ", label)
	else:
		_failed += 1
		print("  NG  ", label)
	return ok
