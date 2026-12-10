# #895 の見本の絵：文字に多重の縁取り・影・グロー、光る玉、回想のぼかし。報告書用に user://cutscene_filters/demo.png を書き出す。
#   xvfb-run -a -s "-screen 0 1920x1080x24" godot --path . --script res://tests/cutscene_filters_demo.gd
extends SceneTree

const Filters := preload("res://scripts/strategy/cutscene_filters.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var text := await _text_texture("テロップ！", 96, Color("#ff5fa8"))
	var telop := [
		{"type": "border", "properties": {"size": 5, "blur": 0, "color": "#ffffffff"}},
		{"type": "border", "properties": {"size": 5, "blur": 0, "color": "#7a1c6aff"}},
		{"type": "shadow", "properties": {"x": 6, "y": 8, "density": 70, "diffusion": 6, "color": "#000000ff"}},
	]
	var cool := [
		{"type": "monochrome", "properties": {"color": "#7fe7ffff", "strength": 100, "keep_luminance": false}},
		{"type": "border", "properties": {"size": 4, "blur": 0, "color": "#ffffffff"}},
		{"type": "border", "properties": {"size": 6, "blur": 40, "color": "#2a6cffff"}},
		{"type": "glow", "properties": {"strength": 120, "range": 24, "threshold": 30}},
	]
	var orb_src := ImageTexture.create_from_image(_disk(48, Color("#ffe066")))
	var orb := [{"type": "blur", "properties": {"range": 6}}, {"type": "glow", "properties": {"strength": 160, "range": 40, "threshold": 20, "color": "#ffcc33ff"}}]
	var a := await _render(text, telop)
	var b := await _render(text, cool)
	var c := await _render(orb_src, orb)
	var sheet := Image.create(1200, 520, false, Image.FORMAT_RGBA8)
	sheet.fill(Color("#1d2433"))
	_blend(sheet, a, Vector2i(30, 20))
	_blend(sheet, b, Vector2i(30, 260))
	_blend(sheet, c, Vector2i(820, 150))
	var path := "user://cutscene_filters/demo.png"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("user://cutscene_filters"))
	sheet.save_png(path)
	print("demo=", ProjectSettings.globalize_path(path))
	quit()


func _blend(dst: Image, src: Image, at: Vector2i) -> void:
	src.convert(Image.FORMAT_RGBA8)
	dst.blend_rect(src, Rect2i(Vector2i.ZERO, src.get_size()), at)


func _render(source: Texture2D, filters: Array) -> Image:
	var chain := Filters.new()
	root.add_child(chain)
	chain.setup(source, filters)
	for i in 4:
		await process_frame
	var image := chain.output.get_image()
	chain.queue_free()
	return image


func _text_texture(text: String, size: int, color: Color) -> Texture2D:
	var viewport := SubViewport.new()
	viewport.transparent_bg = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	viewport.size = Vector2i(size * text.length() + 40, size + 40)
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	label.position = Vector2(20, 10)
	viewport.add_child(label)
	root.add_child(viewport)
	for i in 3:
		await process_frame
	var image := viewport.get_texture().get_image()
	image.crop(int(label.get_minimum_size().x) + 40, viewport.size.y)
	viewport.queue_free()
	return ImageTexture.create_from_image(image)


func _disk(radius: int, color: Color) -> Image:
	var image := Image.create(radius * 2 + 2, radius * 2 + 2, false, Image.FORMAT_RGBA8)
	var center := Vector2(radius + 1, radius + 1)
	for y in image.get_height():
		for x in image.get_width():
			var a := clampf(radius + 0.5 - Vector2(x + 0.5, y + 0.5).distance_to(center), 0.0, 1.0)
			image.set_pixel(x, y, Color(color.r, color.g, color.b, a))
	return image
