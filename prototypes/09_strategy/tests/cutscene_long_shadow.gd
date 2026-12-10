# ロングシャドウ（平行・放射、色の移り変わり、先で薄く、遠いほどぼける）。
# 画面ありで動かす：xvfb-run -a -s "-screen 0 1920x1080x24" godot --path . --script res://tests/cutscene_long_shadow.gd
extends SceneTree

const Filters := preload("res://scripts/strategy/cutscene_filters.gd")
const OUT := "user://cutscene_filters"

var _passed := 0
var _failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	# 100×100 の透明な絵の真ん中に 20×20 の白い四角（40〜60）。
	var square := _square()
	var base := {"length": 100, "opacity": 100, "fade": 0}
	var plain := await _apply(square, [_ls(base)])
	var pad := (plain.get_width() - 100) / 2
	var c := Vector2(pad + 50, pad + 50)
	_check(pad >= 100, "影の長さの分だけ余白が付く（%d）" % pad)
	_check(plain.get_pixelv(Vector2i(c)).r > 0.95, "元の絵は影の上に残る（白いまま）")
	var down_right := plain.get_pixelv(Vector2i(c + Vector2(40, 40)))
	var up_left := plain.get_pixelv(Vector2i(c - Vector2(40, 40)))
	_check(down_right.a > 0.9 and down_right.r < 0.1, "135 度：右下へ黒い影が伸びる")
	_check(up_left.a < 0.01, "反対側（左上）には影が無い")
	_check(plain.get_pixelv(Vector2i(c + Vector2(85, 85))).a < 0.01, "長さ 100 より先には伸びない")
	var faded := await _apply(square, [_ls({"length": 100, "opacity": 100, "fade": 100})])
	var near := faded.get_pixelv(Vector2i(c + Vector2(15, 15))).a
	var far := faded.get_pixelv(Vector2i(c + Vector2(55, 55))).a
	_check(near > far + 0.3, "先で薄くなる（近く %.2f、遠く %.2f）" % [near, far])
	var tinted := await _apply(square, [_ls({"length": 100, "opacity": 100, "fade": 0, "color": "#ff0000ff", "color_end": "#0000ffff"})])
	var t_near := tinted.get_pixelv(Vector2i(c + Vector2(13, 13)))
	var t_far := tinted.get_pixelv(Vector2i(c + Vector2(60, 60)))
	_check(t_near.r > t_near.b and t_far.b > t_far.r, "色が赤から青へ移る")
	var up := await _apply(square, [_ls({"length": 100, "opacity": 100, "fade": 0, "angle": 0})])
	_check(up.get_pixelv(Vector2i(c + Vector2(0, -40))).a > 0.9 and up.get_pixelv(Vector2i(c + Vector2(0, 40))).a < 0.01, "0 度：上へ伸びる")
	# 放射：光が四角の真上（中心から 50px 上）にある。影は下へ、広がりながら伸びる。
	var radial := await _apply(square, [_ls({"mode": "radial", "center_x": 50, "center_y": 0, "length": 100, "opacity": 100, "fade": 0})])
	_check(radial.get_pixelv(Vector2i(c + Vector2(0, 40))).a > 0.9 and radial.get_pixelv(Vector2i(c + Vector2(0, -30))).a < 0.01, "放射：光と反対側（下）へ伸びる")
	_check(radial.get_pixelv(Vector2i(c + Vector2(17, 60))).a > 0.9 and plain.get_pixelv(Vector2i(c + Vector2(17, 60))).a < 0.01, "放射：先へ行くほど幅が広がる")
	var soft := await _apply(square, [_ls({"length": 100, "opacity": 100, "fade": 0, "softness": 60, "angle": 180})])
	var sc := Vector2(soft.get_width() / 2, soft.get_height() / 2)  # ぼけの分だけ余白が大きい
	var edge_near := soft.get_pixelv(Vector2i(sc + Vector2(5, 14))).a
	var edge_far := soft.get_pixelv(Vector2i(sc + Vector2(16, 85))).a
	_check(edge_near > 0.8 and edge_far > 0.05 and edge_far < 0.8, "遠いほどふちがぼける（近く %.2f、遠く %.2f）" % [edge_near, edge_far])
	var only := await _apply(square, [_ls({"length": 100, "opacity": 100, "fade": 0, "shadow_only": true})])
	_check(only.get_pixelv(Vector2i(c)).a < 0.01 and only.get_pixelv(Vector2i(c + Vector2(40, 40))).a > 0.9, "影だけ：元の絵は消える")
	var huge := Filters.padding_for([_ls({"length": 3000})])
	_check(huge == Filters.MAX_LONG_PADDING, "余白はロングシャドウでも %d まで" % Filters.MAX_LONG_PADDING)
	_check(Filters.validate([_ls({"mode": "spiral"})]) != "", "検査：知らない向きの種類は弾く")
	_check(Filters.validate([{"type": "long_shadow", "properties": {"fade": 50}, "keys": {"length": [[0.0, 0, "linear"], [1.0, 200, "linear"]]}}]) == "", "検査：長さはキーで伸ばせる")

	# 見本の絵：文字に平行と放射のロングシャドウ。
	var text := await _text("Shadow", 160, Color("#f4f0ff"))
	var sample_a := await _apply(text, [_ls({"angle": 125, "length": 220, "color": "#2a1d70ff", "color_end": "#4b3aa8ff", "opacity": 90, "fade": 100})])
	var sample_b := await _apply(await _text("Long", 160, Color.WHITE), [_ls({"angle": 125, "length": 220, "color": "#000000ff", "opacity": 35, "fade": 100, "softness": 30})])
	var sample_c := await _apply(await _text("RADIAL", 160, Color("#f05a3c")), [_ls({"mode": "radial", "center_x": 50, "center_y": -150, "length": 260, "color": "#2e5f6eff", "opacity": 90, "fade": 100, "softness": 15})])
	_save_sheet([sample_a, sample_b, sample_c], [Color("#4b3aa8"), Color("#eeeeee"), Color("#eeeeee")])
	print("ロングシャドウ　成功 %d、失敗 %d" % [_passed, _failed])
	await process_frame
	quit(0 if _failed == 0 else 1)


func _ls(props: Dictionary) -> Dictionary:
	return {"type": "long_shadow", "properties": props}


func _square() -> ImageTexture:
	var image := Image.create(100, 100, false, Image.FORMAT_RGBA8)
	image.fill(Color(0, 0, 0, 0))
	image.fill_rect(Rect2i(40, 40, 20, 20), Color.WHITE)
	return ImageTexture.create_from_image(image)


func _text(word: String, size: int, color: Color) -> ImageTexture:
	var vp := SubViewport.new()
	vp.size = Vector2i(size * word.length() * 7 / 10 + 40, size + 40)
	vp.transparent_bg = true
	vp.disable_3d = true
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	var label := Label.new()
	label.text = word
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_outline_color", color)
	label.add_theme_constant_override("outline_size", size / 8)
	label.position = Vector2(20, 10)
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
	sheet.save_png(OUT.path_join("long_shadow.png"))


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
