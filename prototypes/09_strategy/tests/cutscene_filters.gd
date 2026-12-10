# #895：演出のフィルタ効果の部品。画面ありで動かす（子画面を描くため）：
#   xvfb-run -a -s "-screen 0 1920x1080x24" godot --path . --script res://tests/cutscene_filters.gd
# 自作の白い円にフィルタをかけ、画素の値で確かめる。絵は user://cutscene_filters/ に書き出す。
extends SceneTree

const Filters := preload("res://scripts/strategy/cutscene_filters.gd")
const SIZE := 120
const CENTER := Vector2(60, 60)
const RADIUS := 30.0

var _passed := 0
var _failed := 0
var _source: ImageTexture
var _out_dir := "user://cutscene_filters"


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(_out_dir))
	_source = ImageTexture.create_from_image(_disk(Color.WHITE))

	var plain := await _render("plain", [])
	_check(_near(_at(plain, [], CENTER), Color.WHITE), "フィルタ無しは元の絵のまま")
	_check(_at(plain, [], CENTER + Vector2(RADIUS + 4, 0)).a < 0.01, "フィルタ無しは円の外が透明")

	var blur := [{"type": "blur", "properties": {"range": 10}}]
	var blurred := await _render("blur", blur)
	var edge := _at(blurred, blur, CENTER + Vector2(RADIUS + 4, 0))
	_check(edge.a > 0.05 and edge.a < 0.9, "ぼかし：円の外に薄くにじむ（%.2f）" % edge.a)
	_check(_near(_at(blurred, blur, CENTER), Color.WHITE, 0.03), "ぼかし：真ん中は白のまま、ふちが黒ずまない")
	_check(_at(blurred, blur, CENTER + Vector2(RADIUS + 4, 0)).r > 0.95, "ぼかし：にじんだ所も白（黒い縁が出ない）")

	var dark := [{"type": "color_correct", "properties": {"brightness": 0}}]
	var darkened := await _render("color_correct", dark)
	var c := _at(darkened, dark, CENTER)
	_check(c.r < 0.02 and c.a > 0.98, "色調補正：明るさ 0 で黒く、形は残る")
	var shifted := [{"type": "color_correct", "properties": {"saturation": 0}}]
	var red_img := ImageTexture.create_from_image(_disk(Color.RED))
	var gray := await _render("saturation", shifted, red_img)
	var g := _at(gray, shifted, CENTER)
	_check(absf(g.r - g.g) < 0.02 and absf(g.g - g.b) < 0.02, "色調補正：彩度 0 で灰色")

	var mono := [{"type": "monochrome", "properties": {"color": "#ff0000ff", "keep_luminance": false}}]
	var monod := await _render("monochrome", mono)
	var m := _at(monod, mono, CENTER)
	_check(m.r > 0.98 and m.g < 0.02 and m.b < 0.02, "単色化：白が指定の赤になる")

	var glow := [{"type": "glow", "properties": {"strength": 100, "range": 20, "threshold": 50}}]
	var glowing := await _render("glow", glow)
	var halo := _at(glowing, glow, CENTER + Vector2(RADIUS + 6, 0))
	_check(halo.a > 0.05, "グロー：明るい円のまわりに光が広がる（%.2f）" % halo.a)
	var dim := [{"type": "glow", "properties": {"strength": 100, "range": 20, "threshold": 50}}]
	var dark_img := ImageTexture.create_from_image(_disk(Color(0.2, 0.2, 0.2)))
	var not_glowing := await _render("glow_dark", dim, dark_img)
	_check(_at(not_glowing, dim, CENTER + Vector2(RADIUS + 6, 0)).a < 0.02, "グロー：しきい値より暗い絵は光らない")

	var border := [{"type": "border", "properties": {"size": 4, "blur": 0, "color": "#000000ff"}}]
	var bordered := await _render("border", border)
	var ring := _at(bordered, border, CENTER + Vector2(RADIUS + 2, 0))
	_check(ring.a > 0.9 and ring.r < 0.1, "縁取り：円の外 2px が黒い縁")
	_check(_at(bordered, border, CENTER + Vector2(RADIUS + 8, 0)).a < 0.05, "縁取り：サイズより外は透明")
	_check(_near(_at(bordered, border, CENTER), Color.WHITE), "縁取り：中は元の白のまま")

	# テロップの多重縁取り：白 → 赤 → 青 の順に外へ重なる。
	var triple := [
		{"type": "border", "properties": {"size": 3, "blur": 0, "color": "#ffff00ff"}},
		{"type": "border", "properties": {"size": 3, "blur": 0, "color": "#ff0000ff"}},
		{"type": "border", "properties": {"size": 3, "blur": 0, "color": "#0000ffff"}},
	]
	var layered := await _render("border_triple", triple)
	var inner := _at(layered, triple, CENTER + Vector2(RADIUS + 1.5, 0))
	var middle := _at(layered, triple, CENTER + Vector2(RADIUS + 4.5, 0))
	var outer := _at(layered, triple, CENTER + Vector2(RADIUS + 7.5, 0))
	_check(inner.r > 0.9 and inner.g > 0.9 and inner.b < 0.1, "多重縁取り：いちばん内側は黄")
	_check(middle.r > 0.9 and middle.g < 0.1, "多重縁取り：まん中は赤")
	_check(outer.b > 0.9 and outer.r < 0.1, "多重縁取り：いちばん外は青")

	var shadow := [{"type": "shadow", "properties": {"x": 20, "y": 0, "density": 100, "diffusion": 0}}]
	var shadowed := await _render("shadow", shadow)
	var cast := _at(shadowed, shadow, CENTER + Vector2(RADIUS + 10, 0))
	_check(cast.a > 0.9 and cast.r < 0.1, "シャドー：右へ 20px ずれた黒い影")
	_check(_near(_at(shadowed, shadow, CENTER), Color.WHITE), "シャドー：影は絵の下に敷かれる")
	var only := [{"type": "shadow", "properties": {"x": 20, "y": 0, "density": 100, "diffusion": 0, "shadow_only": true}}]
	var only_img := await _render("shadow_only", only)
	_check(_at(only_img, only, CENTER).r < 0.1, "シャドー：影のみにすると元の絵は消える")

	var off := [{"type": "border", "enabled": false, "properties": {"size": 6}}]
	var off_img := await _render("disabled", off)
	_check(_at(off_img, off, CENTER + Vector2(RADIUS + 3, 0)).a < 0.01, "有効でないフィルタはかからない")

	# 順番：縁取り→グローでは縁も光の元になるが、黒い縁は光らないので、グロー→縁取りと絵が変わる。
	var order_a := [{"type": "glow", "properties": {"strength": 100, "range": 12, "threshold": 50}},
		{"type": "border", "properties": {"size": 3, "blur": 0, "color": "#000000ff"}}]
	var order_b := [order_a[1], order_a[0]]
	var img_a := await _render("order_glow_border", order_a)
	var img_b := await _render("order_border_glow", order_b)
	var difference := 0.0
	for x in range(int(CENTER.x), SIZE + 20):
		var probe := Vector2(x, CENTER.y)
		var a := _at(img_a, order_a, probe)
		var b := _at(img_b, order_b, probe)
		difference = maxf(difference, maxf(absf(a.r - b.r), absf(a.a - b.a)))
	_check(difference > 0.1, "順番を入れ替えると結果が変わる（いちばん大きい差 %.2f）" % difference)

	# キー：帯の中の時刻で値が変わる。
	var keyed := [{"type": "blur", "properties": {"range": 0}, "keys": {"range": [[0.0, 0, "linear"], [1.0, 20, "linear"]]}}]
	var chain := Filters.new()
	root.add_child(chain)
	chain.setup(_source, keyed)
	chain.update(0.0)
	await _frames()
	var at_start := chain.output.get_image()
	chain.update(1.0)
	await _frames()
	var at_end := chain.output.get_image()
	var probe_px := Vector2i(CENTER + Vector2(RADIUS + 5, 0)) + Vector2i(chain.padding, chain.padding)
	_check(at_start.get_pixelv(probe_px).a < 0.01 and at_end.get_pixelv(probe_px).a > 0.05, "キーでぼかしの範囲が時間とともに変わる")
	_check(chain.padding >= 30, "余白はキーのいちばん大きい値に合わせる（%d）" % chain.padding)
	chain.queue_free()

	_check(Filters.validate([]) == "", "検査：空の一覧は通る")
	_check(Filters.validate([{"type": "magic"}]) != "", "検査：知らない種類は弾く")
	_check(Filters.validate([{"type": "blur", "properties": {"range": 9999}}]) != "", "検査：範囲の外は弾く")
	_check(Filters.validate([{"type": "blur", "properties": {"color": "#fff"}}]) != "", "検査：その種類に無い項目は弾く")
	var many := []
	for i in 17:
		many.append({"type": "blur"})
	_check(Filters.validate(many) != "", "検査：17個は多すぎる")

	print("演出のフィルタ効果　成功 %d、失敗 %d（絵：%s）" % [_passed, _failed, ProjectSettings.globalize_path(_out_dir)])
	quit(0 if _failed == 0 else 1)


func _render(label: String, filters: Array, source: Texture2D = null) -> Image:
	var chain := Filters.new()
	root.add_child(chain)
	chain.setup(source if source != null else _source, filters)
	await _frames()
	var image := chain.output.get_image()
	image.save_png(_out_dir.path_join(label + ".png"))
	chain.queue_free()
	return image


func _frames() -> void:
	for i in 4:
		await process_frame


# 元の絵の座標 p の色。余白の分だけずらして読む。
func _at(image: Image, filters: Array, p: Vector2) -> Color:
	var pad := Filters.padding_for(filters)
	return image.get_pixelv(Vector2i(p.round()) + Vector2i(pad, pad))


func _disk(color: Color) -> Image:
	var image := Image.create(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	for y in SIZE:
		for x in SIZE:
			var d := Vector2(x + 0.5, y + 0.5).distance_to(CENTER)
			var a := clampf(RADIUS + 0.5 - d, 0.0, 1.0)
			image.set_pixel(x, y, Color(color.r, color.g, color.b, a))
	return image


func _near(a: Color, b: Color, tolerance := 0.02) -> bool:
	return absf(a.r - b.r) <= tolerance and absf(a.g - b.g) <= tolerance and absf(a.b - b.b) <= tolerance and absf(a.a - b.a) <= tolerance


func _check(ok: bool, label: String) -> bool:
	if ok:
		_passed += 1
		print("  ok  ", label)
	else:
		_failed += 1
		print("  NG  ", label)
	return ok
