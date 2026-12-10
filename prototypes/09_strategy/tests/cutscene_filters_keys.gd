# #795：クロマキー・カラーキー・クリッピング・ワイプ・モザイク・振動・色ずれ・反転・シャープ。
# 画面ありで動かす：xvfb-run -a -s "-screen 0 1920x1080x24" godot --path . --script res://tests/cutscene_filters_keys.gd
extends SceneTree

const Filters := preload("res://scripts/strategy/cutscene_filters.gd")
const OUT := "user://cutscene_filters"
const W := 240
const H := 160

var _passed := 0
var _failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	var green := ImageTexture.create_from_image(_green_screen())
	var keyed := await _apply(green, [{"type": "chroma_key", "properties": {"color": "#1fc740ff", "similarity": 12, "softness": 8, "spill": 0}}])
	_check(keyed.get_pixel(10, 10).a < 0.02, "クロマキー：明るい緑の背景が抜ける")
	_check(keyed.get_pixel(W - 10, H - 10).a < 0.02, "クロマキー：影になった暗い緑も抜ける")
	_check(keyed.get_pixel(120, 50).a > 0.98 and keyed.get_pixel(120, 115).a > 0.98, "クロマキー：人物（橙の頭・青い体）は残る")
	var fringe := Vector2i(120 + 31, 50)
	var no_spill := keyed.get_pixelv(fringe)
	var with_spill := (await _apply(green, [{"type": "chroma_key", "properties": {"color": "#1fc740ff", "similarity": 12, "softness": 8, "spill": 100}}])).get_pixelv(fringe)
	_check(with_spill.g < no_spill.g - 0.05, "クロマキー：にじみ取りでふちの緑みが減る（%.2f → %.2f）" % [no_spill.g, with_spill.g])
	var composed := Image.create(W, H, false, Image.FORMAT_RGBA8)
	composed.fill(Color("#3a2b5c"))
	var spill_img := await _apply(green, [{"type": "chroma_key", "properties": {"color": "#1fc740ff", "similarity": 12, "softness": 8, "spill": 80}}])
	spill_img.convert(Image.FORMAT_RGBA8)
	composed.blend_rect(spill_img, Rect2i(0, 0, W, H), Vector2i.ZERO)
	var pair := Image.create(W * 2, H, false, Image.FORMAT_RGBA8)
	var src := green.get_image()
	src.convert(Image.FORMAT_RGBA8)
	pair.blit_rect(src, Rect2i(0, 0, W, H), Vector2i.ZERO)
	pair.blit_rect(composed, Rect2i(0, 0, W, H), Vector2i(W, 0))
	pair.save_png(OUT.path_join("chroma_key.png"))

	var dark := Image.create(W, H, false, Image.FORMAT_RGBA8)
	dark.fill(Color.WHITE)
	dark.fill_rect(Rect2i(0, 0, 60, 60), Color.BLACK)
	var dark_tex := ImageTexture.create_from_image(dark)
	var ck := await _apply(dark_tex, [{"type": "color_key", "properties": {"color": "#000000ff", "similarity": 5}}])
	_check(ck.get_pixel(10, 10).a < 0.02 and ck.get_pixel(100, 100).a > 0.98, "カラーキー：指定の黒だけ抜ける")

	var plain := ImageTexture.create_from_image(_solid(Color(0.8, 0.6, 0.2)))
	var clipped := await _apply(plain, [{"type": "clip", "properties": {"top": 20, "left": 30}}])
	_check(clipped.get_pixel(100, 10).a < 0.01 and clipped.get_pixel(10, 100).a < 0.01 and clipped.get_pixel(100, 100).a > 0.99, "クリッピング：上 20px と左 30px を切る")

	var c := Vector2i(W / 2, H / 2)
	var w0 := await _apply(plain, [_wipe("circle", 0)])
	var w50 := await _apply(plain, [_wipe("circle", 50)])
	var w100 := await _apply(plain, [_wipe("circle", 100)])
	_check(w0.get_pixel(2, 2).a > 0.99 and w100.get_pixelv(c).a < 0.01, "ワイプ：0% で全部見え、100% で全部消える")
	_check(w50.get_pixelv(c).a > 0.99 and w50.get_pixel(2, 2).a < 0.01, "ワイプ（円）：50% で真ん中だけ残る")
	var clock := await _apply(plain, [_wipe("clock", 25)])
	_check(clock.get_pixelv(c + Vector2i(30, -30)).a < 0.01 and clock.get_pixelv(c + Vector2i(-30, 30)).a > 0.99, "ワイプ（時計）：25% で右上が消え、左下は残る")
	var side := await _apply(plain, [_wipe("horizontal", 50)])
	_check(side.get_pixel(30, 80).a < 0.01 and side.get_pixel(210, 80).a > 0.99, "ワイプ（横）：左から消える")
	var blinds := await _apply(plain, [_wipe("blinds", 50)])
	var hidden := 0
	for x in W:
		if blinds.get_pixel(x, 80).a < 0.5:
			hidden += 1
	var blinds_label := "ワイプ（ブラインド）：50%% でおよそ半分が消える（%d/%d）" % [hidden, W]
	_check(hidden > W * 0.35 and hidden < W * 0.65, blinds_label)
	var inverted_wipe := await _apply(plain, [{"type": "wipe", "properties": {"kind": "circle", "progress": 50, "invert": true}}])
	_check(inverted_wipe.get_pixelv(c).a < 0.01 and inverted_wipe.get_pixel(2, 2).a > 0.99, "ワイプ：反転すると外側が残る")
	var frames := Image.create(W * 4, H * 2, false, Image.FORMAT_RGBA8)
	var bg_tex := ImageTexture.create_from_image(_green_screen())
	var kinds := ["circle", "clock", "diagonal", "blinds"]
	for row in 2:
		for i in 4:
			var shot := await _apply(bg_tex, [{"type": "wipe", "properties": {"kind": kinds[i], "progress": [30, 65][row], "feather": 12, "angle": 0}}])
			var tile := Image.create(W, H, false, Image.FORMAT_RGBA8)
			tile.fill(Color("#111111"))
			shot.convert(Image.FORMAT_RGBA8)
			tile.blend_rect(shot, Rect2i(0, 0, W, H), Vector2i.ZERO)
			frames.blit_rect(tile, Rect2i(0, 0, W, H), Vector2i(i * W, row * H))
	frames.save_png(OUT.path_join("wipes.png"))

	var mosaic := await _apply(green, [{"type": "mosaic", "properties": {"size": 16}}])
	_check(mosaic.get_pixel(112, 40) == mosaic.get_pixel(127, 55), "モザイク：16px のます目の中は同じ色")

	var line := Image.create(W, H, false, Image.FORMAT_RGBA8)
	line.fill(Color.BLACK)
	line.fill_rect(Rect2i(118, 0, 4, H), Color.WHITE)
	var line_tex := ImageTexture.create_from_image(line)
	var chain := Filters.new()
	root.add_child(chain)
	chain.setup(line_tex, [{"type": "vibrate", "properties": {"x": 8, "y": 0, "rate": 30, "seed": 1}}])
	chain.update(0.0)
	await _frames()
	var v0 := chain.output.get_image()
	chain.update(0.5)
	await _frames()
	_check(v0.get_data() != chain.output.get_image().get_data() and chain.padding >= 8, "振動：時間でずれ方が変わり、余白はずれの分")
	chain.queue_free()
	var shift_filters := [{"type": "rgb_shift", "properties": {"distance": 3, "angle": 0}}]
	var shifted := await _apply(line_tex, shift_filters)
	var pad := Filters.padding_for(shift_filters)
	var right := shifted.get_pixel(122 + pad, 80)
	var left := shifted.get_pixel(116 + pad, 80)
	_check(right.r > 0.9 and right.b < 0.1 and left.b > 0.9 and left.r < 0.1, "色ずれ：赤は右へ、青は左へずれる")
	var flipped := await _apply(line_tex, [{"type": "invert"}])
	_check(flipped.get_pixel(10, 10).r > 0.99 and flipped.get_pixel(119, 10).r < 0.01, "反転：白と黒が入れ替わる")
	var step_img := Image.create(W, H, false, Image.FORMAT_RGBA8)
	for x in W:
		var v := clampf((x - 110) / 20.0, 0.0, 1.0) * 0.6 + 0.2
		for y in H:
			step_img.set_pixel(x, y, Color(v, v, v))
	var sharp := await _apply(ImageTexture.create_from_image(step_img), [{"type": "sharpen", "properties": {"strength": 100}}])
	_check(sharp.get_pixel(110, 80).r < step_img.get_pixel(110, 80).r - 0.01, "シャープ：境目の暗い側がより暗くなる")

	_check(Filters.validate([{"type": "wipe", "properties": {"kind": "spiral"}}]) != "", "検査：ワイプの種類に無い物は弾く")
	print("抜き・切り替え　成功 %d、失敗 %d（絵：%s）" % [_passed, _failed, ProjectSettings.globalize_path(OUT)])
	await process_frame
	quit(0 if _failed == 0 else 1)


func _wipe(kind: String, progress: float) -> Dictionary:
	return {"type": "wipe", "properties": {"kind": kind, "progress": progress, "angle": 0}}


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


func _solid(color: Color) -> Image:
	var image := Image.create(W, H, false, Image.FORMAT_RGBA8)
	image.fill(color)
	return image


# 自作の緑背景の絵：明るい緑から右下へ影で暗くなる地に、橙の頭と青い体の人物。ふちには緑がにじむ。
func _green_screen() -> Image:
	var image := Image.create(W, H, false, Image.FORMAT_RGBA8)
	for y in H:
		for x in W:
			var shade := 1.0 - 0.5 * (float(x) / W) * (float(y) / H)
			var col := Color(0.12, 0.78, 0.25) * shade
			col.a = 1.0
			var head := Vector2(x, y).distance_to(Vector2(120, 50))
			var body := Rect2(95, 78, 50, 82).has_point(Vector2(x, y))
			if head < 30.0:
				col = Color(0.95, 0.6, 0.3)
			elif head < 32.5:
				col = Color(0.95, 0.6, 0.3).lerp(Color(0.12, 0.78, 0.25), 0.6)
			if body:
				col = Color(0.2, 0.35, 0.85)
			image.set_pixel(x, y, col)
	return image


func _check(ok: bool, label: String) -> bool:
	if ok:
		_passed += 1
		print("  ok  ", label)
	else:
		_failed += 1
		print("  NG  ", label)
	return ok
