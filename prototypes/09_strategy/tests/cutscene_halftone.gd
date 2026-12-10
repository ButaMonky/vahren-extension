# ハーフトーン（丸・四角・ひし形・輪・線、明るさ・透明度・グラデーション、元の色、つながる点、動く升目）。
# 画面ありで動かす：xvfb-run -a -s "-screen 0 1920x1080x24" godot --path . --script res://tests/cutscene_halftone.gd
extends SceneTree

const Filters := preload("res://scripts/strategy/cutscene_filters.gd")
const OUT := "user://cutscene_filters"
const S := Vector2i(200, 200)

var _passed := 0
var _failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	var white := {"type": "fill", "properties": {"color": "#ffffffff"}}
	# 上から下へのグラデーション、升 20px。升の中心は (10,10) (30,10) …。
	var grad := await _make([white, _ht({"source": "linear", "spacing": 20})])
	_check(_a(grad, Vector2(110, 190)) > 0.99 and _a(grad, Vector2(115, 10)) < 0.01 and _a(grad, Vector2(110, 10)) > 0.5, "グラデーション：下ほど大きな点、上は小さな点")
	_check(_a(grad, Vector2(110, 110)) > 0.99 and _a(grad, Vector2(100, 110)) < 0.01, "途中の升は升より小さい点（升の中心は塗る、ふちは空く）")
	var bottom := _a(grad, Vector2(101, 190))
	_check(bottom > 0.99, "下の端では点が升いっぱい")
	var square := await _make([white, _ht({"source": "linear", "spacing": 20, "shape": "square", "max_size": 90})])
	var circle := await _make([white, _ht({"source": "linear", "spacing": 20, "shape": "circle", "max_size": 90})])
	_check(_a(square, Vector2(118, 182)) > 0.5 and _a(circle, Vector2(118, 182)) < 0.5, "四角：升の角まで塗る（丸は角が空く）")
	var lines := await _make([white, _ht({"source": "linear", "spacing": 20, "shape": "line"})])
	_check(_a(lines, Vector2(3, 150)) > 0.99 and _a(lines, Vector2(197, 150)) > 0.99 and _a(lines, Vector2(100, 141)) < 0.01, "線：横に通った線、下ほど太い")
	var ring := await _make([white, _ht({"source": "linear", "spacing": 40, "shape": "ring", "max_size": 100})])
	_check(_a(ring, Vector2(100, 180)) < 0.01 and _a(ring, Vector2(100 + 18, 180)) > 0.5, "輪：真ん中は空き、まわりだけ塗る")
	var merged := await _make([white, _ht({"source": "linear", "spacing": 20, "max_size": 220})])
	_check(_a(merged, Vector2(100, 180)) > 0.99, "大きさの上限を 100% より上げると点どうしがつながる")
	var staggered := await _make([white, _ht({"source": "linear", "spacing": 20, "stagger": 100, "max_size": 50})])
	# 升目は絵の真ん中（100,100）が基準。y=170 の段は奇数段なので半分ずれる。
	_check(_a(staggered, Vector2(100, 170)) > 0.99 and _a(staggered, Vector2(110, 170)) < 0.01 and _a(staggered, Vector2(110, 190)) > 0.99 and _a(staggered, Vector2(100, 190)) < 0.01, "段ずらし：1段おきに升が半分ずれる")
	# 明るさ：左半分が黒、右半分が白の絵。明るい所ほど大きい点。
	var half := _halves(Color.BLACK, Color.WHITE)
	var luma := await _apply(half, [_ht({"spacing": 20})])
	_check(_a(luma, Vector2(150, 110)) > 0.99 and _a(luma, Vector2(50, 110)) < 0.01, "明るさ：白い側に点、黒い側に点は無い")
	var inverted := await _apply(half, [_ht({"spacing": 20, "invert": true})])
	_check(_a(inverted, Vector2(50, 110)) > 0.99 and _a(inverted, Vector2(150, 110)) < 0.01, "反転：暗い側に点")
	var red := _halves(Color(1, 0.1, 0.1), Color(0.1, 0.3, 1))
	var own := await _apply(red, [_ht({"spacing": 20, "source": "alpha", "color": ""})])
	var lp := own.get_pixelv(Vector2i(50, 110))
	var rp := own.get_pixelv(Vector2i(150, 110))
	_check(lp.r > 0.9 and lp.b < 0.2 and rp.b > 0.9 and rp.r < 0.2, "色を空にすると升の元の色（左は赤、右は青）")
	var backed := await _make([white, _ht({"source": "linear", "spacing": 20, "back_color": "#ffe0a0ff"})])
	var bg := backed.get_pixelv(Vector2i(101, 10))
	_check(bg.a > 0.99 and bg.r > 0.9 and bg.b < 0.7, "後ろの色で点の間を塗る")
	var outside := await _apply(_dot(), [_ht({"spacing": 10, "source": "linear"})])
	_check(_a(outside, Vector2(5, 195)) < 0.01, "形の外（透明な所）には点を置かない")
	var chain := Filters.new()
	root.add_child(chain)
	chain.setup(null, [white, _ht({"source": "linear", "spacing": 20, "speed_x": 10})], S)
	await _frames()
	var before := chain.output.get_image()
	chain.update(1.0)
	await _frames()
	var after := chain.output.get_image()
	chain.queue_free()
	_check(_a(before, Vector2(110, 110)) > 0.99 and _a(after, Vector2(110, 110)) < 0.5 and _a(after, Vector2(120, 110)) > 0.99, "速さで升目が流れる（1秒で 10px）")
	_check(Filters.validate([_ht({"shape": "heart"})]) != "", "検査：知らない形は弾く")
	_check(Filters.validate([_ht({"spacing": 1})]) != "", "検査：升は 2px から")

	# 見本：グラデーションに丸・四角・線と、文字のハーフトーン。
	var panels := []
	for setting: Array in [["circle", "#f2405aff", "#f9c3c8ff", 0, 230], ["square", "#e8891aff", "#fdf3cdff", 8, 110], ["line", "#4cc41cff", "#dcffd3ff", 0, 100]]:
		panels.append(await _make([white, _ht({"source": "linear", "from_y": 100, "to_y": 0, "spacing": 44, "shape": setting[0], "color": setting[1],
			"back_color": setting[2], "angle": setting[3], "stagger": 100 if setting[0] == "circle" else 0, "max_size": setting[4]})], Vector2i(400, 700)))
	var word := await _text("HALFTONE", 220)
	panels.append(await _apply(word, [{"type": "blur", "properties": {"range": 8}}, _ht({"source": "alpha", "spacing": 12, "shape": "ring", "color": "#30e090ff", "back_color": "#000000ff", "ring_width": 45})]))
	_save_sheet(panels)
	print("ハーフトーン　成功 %d、失敗 %d" % [_passed, _failed])
	await process_frame
	quit(0 if _failed == 0 else 1)


func _ht(props: Dictionary) -> Dictionary:
	return {"type": "halftone", "properties": props}


func _halves(left: Color, right: Color) -> ImageTexture:
	var image := Image.create(200, 200, false, Image.FORMAT_RGBA8)
	image.fill_rect(Rect2i(0, 0, 100, 200), left)
	image.fill_rect(Rect2i(100, 0, 100, 200), right)
	return ImageTexture.create_from_image(image)


func _dot() -> ImageTexture:
	var image := Image.create(200, 200, false, Image.FORMAT_RGBA8)
	image.fill(Color(0, 0, 0, 0))
	image.fill_rect(Rect2i(60, 60, 80, 80), Color.WHITE)
	return ImageTexture.create_from_image(image)


func _text(word: String, size: int) -> ImageTexture:
	var vp := SubViewport.new()
	vp.size = Vector2i(size * word.length() * 7 / 10 + 80, size + 80)
	vp.transparent_bg = true
	vp.disable_3d = true
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	var label := Label.new()
	label.text = word
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_outline_color", Color.WHITE)
	label.add_theme_constant_override("outline_size", size / 8)
	label.position = Vector2(40, 30)
	vp.add_child(label)
	root.add_child(vp)
	await _frames()
	var image := vp.get_texture().get_image()
	vp.queue_free()
	return ImageTexture.create_from_image(image)


func _save_sheet(images: Array) -> void:
	var w := 0
	var h := 0
	for i in 3:
		w += images[i].get_width() + 10
		h = maxi(h, images[i].get_height())
	var word: Image = images[3]
	var sheet := Image.create(maxi(w, word.get_width()), h + word.get_height() + 10, false, Image.FORMAT_RGBA8)
	sheet.fill(Color.WHITE)
	var x := 0
	for i in 3:
		var image: Image = images[i]
		image.convert(Image.FORMAT_RGBA8)
		sheet.blend_rect(image, Rect2i(Vector2i.ZERO, image.get_size()), Vector2i(x, 0))
		x += image.get_width() + 10
	word.convert(Image.FORMAT_RGBA8)
	sheet.blend_rect(word, Rect2i(Vector2i.ZERO, word.get_size()), Vector2i(0, h + 10))
	sheet.save_png(OUT.path_join("halftone.png"))


func _make(filters: Array, size := S) -> Image:
	var chain := Filters.new()
	root.add_child(chain)
	chain.setup(null, filters, size)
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


func _check(ok: bool, label: String) -> bool:
	if ok:
		_passed += 1
		print("  ok  ", label)
	else:
		_failed += 1
		print("  NG  ", label)
	return ok
