# #898：手順で作るテクスチャ（生成・ゆがみ・極座標・放射ブラー・レベル補正・マット）と、衝撃波テクスチャの見本。
# 画面ありで動かす：xvfb-run -a -s "-screen 0 1920x1080x24" godot --path . --script res://tests/cutscene_filters_texture.gd
extends SceneTree

const Filters := preload("res://scripts/strategy/cutscene_filters.gd")
const SHOCKWAVE := "res://data/cutscene_textures/shockwave_ring.json"
const OUT := "user://cutscene_filters"

var _passed := 0
var _failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	var c := Vector2i(64, 64)

	var red := await _make([{"type": "fill", "properties": {"color": "#ff0000ff"}}], c)
	_check(_near(red.get_pixel(10, 10), Color.RED), "塗り：画面が指定の色になる")

	var wiped := await _make([_fill(), {"type": "linear_wipe", "properties": {"completion": 50, "angle": 0}}], c)
	_check(wiped.get_pixel(32, 8).a < 0.01 and wiped.get_pixel(32, 56).a > 0.99, "リニアワイプ：上から半分消える")
	var band := await _make(_band(), c)
	_check(band.get_pixel(32, 32).a > 0.99 and band.get_pixel(32, 10).a < 0.01 and band.get_pixel(32, 54).a < 0.01, "リニアワイプ2回で真ん中に白い帯")

	var noise_filters := [{"type": "noise", "properties": {"size": 8, "contrast": 200, "seed": 1}}]
	var n1 := await _make(noise_filters, c)
	var n2 := await _make(noise_filters, c)
	var n3 := await _make([{"type": "noise", "properties": {"size": 8, "contrast": 200, "seed": 2}}], c)
	var lo := 1.0
	var hi := 0.0
	for y in range(0, 64, 4):
		for x in range(0, 64, 4):
			lo = minf(lo, n1.get_pixel(x, y).r)
			hi = maxf(hi, n1.get_pixel(x, y).r)
	_check(lo < 0.3 and hi > 0.7 and n1.get_pixel(5, 5).a > 0.99, "フラクタルノイズ：明暗の模様で、不透明（%.2f〜%.2f）" % [lo, hi])
	_check(_same(n1, n2), "フラクタルノイズ：同じ種なら同じ模様")
	_check(not _same(n1, n3), "フラクタルノイズ：種を変えると模様が変わる")
	var moving := Filters.new()
	root.add_child(moving)
	moving.setup(null, [{"type": "noise", "properties": {"size": 8, "speed": 1.0}}], c)
	await _frames()
	var t0 := moving.output.get_image()
	moving.update(0.7)
	await _frames()
	_check(not _same(t0, moving.output.get_image()), "フラクタルノイズ：速さを付けると時間で模様が流れる")
	moving.queue_free()

	var wavy := await _make(_band() + [{"type": "wave_warp", "properties": {"wave": "sine", "height": 8, "width": 32, "angle": 90}}], c)
	_check(_band_center(wavy, 8) != _band_center(wavy, 16), "波形ワープ：帯が波打つ（x=8 と 16 で帯の高さが違う）")
	var rough := await _make(_band() + [{"type": "turbulent_displace", "properties": {"amount": 6, "size": 6, "seed": 1}}], c)
	var edges := {}
	for x in range(0, 64, 2):
		edges[_top_edge(rough, x)] = true
	_check(edges.size() >= 3, "タービュレントディスプレイス：帯のふちが不規則になる（%d 通りの高さ）" % edges.size())

	var ring := await _make(_band() + [{"type": "polar", "properties": {"mode": "rect_to_polar"}}], Vector2i(128, 128))
	_check(ring.get_pixel(64, 64).a < 0.01, "極座標：真ん中は空く")
	var on_ring := true
	for p: Vector2i in [Vector2i(64, 32), Vector2i(96, 64), Vector2i(64, 96), Vector2i(32, 64)]:
		on_ring = on_ring and ring.get_pixelv(p).a > 0.9
	_check(on_ring, "極座標：帯が丸まって輪になる（上下左右の半径 32 に白）")
	_check(ring.get_pixel(2, 2).a < 0.01, "極座標：角の外側は透明")

	var streak := await _make(_band() + [{"type": "directional_blur", "properties": {"angle": 0, "length": 20}}], c)
	var above := streak.get_pixel(32, 22).a
	_check(above > 0.05 and above < 0.95, "方向ブラー：縦にぼけて帯の上がにじむ（%.2f）" % above)

	var dot := [{"type": "fill", "properties": {"color": "#000000ff"}}, {"type": "matte", "properties": {"mode": "luma", "filters": []}}]
	var spot_src := Image.create(64, 64, false, Image.FORMAT_RGBA8)
	for y in range(44, 50):
		for x in range(44, 50):
			spot_src.set_pixel(x, y, Color.WHITE)
	var zoom := await _make_from(ImageTexture.create_from_image(spot_src), [{"type": "radial_blur", "properties": {"amount": 60}}])
	var pad := Filters.padding_for([{"type": "radial_blur"}])
	_check(zoom.get_pixel(54 + pad, 54 + pad).a > 0.02, "放射ブラー：点が中心から外へ引き伸ばされる")
	_check(zoom.get_pixel(38 + pad, 38 + pad).a < 0.01, "放射ブラー：中心の側へは伸びない")

	var gray_src := Image.create(16, 16, false, Image.FORMAT_RGBA8)
	gray_src.fill(Color(0.4, 0.4, 0.4))
	var gray_tex := ImageTexture.create_from_image(gray_src)
	var leveled := await _make_from(gray_tex, [{"type": "levels", "properties": {"input_white": 128}}])
	_check(absf(leveled.get_pixel(8, 8).r - 0.8) < 0.03, "レベル補正：入力の白を 128 にすると 0.4 が 0.8 に（%.2f）" % leveled.get_pixel(8, 8).r)
	var keyed := await _make_from(gray_tex, [{"type": "luma_key", "properties": {"level": 60, "softness": 5}}])
	_check(keyed.get_pixel(8, 8).a < 0.01, "ルミナンスキー：しきい値より暗い所は透明")
	var mid_src := Image.create(16, 16, false, Image.FORMAT_RGBA8)
	mid_src.fill(Color(0.5, 0.5, 0.5))
	var tinted := await _make_from(ImageTexture.create_from_image(mid_src), [{"type": "colorize", "properties": {"mid": "#ff8000ff"}}])
	var tc := tinted.get_pixel(8, 8)
	_check(tc.r > 0.95 and absf(tc.g - 0.5) < 0.05 and tc.b < 0.05, "着色：中くらいの明るさが中の色に")

	var matted := await _make([_fill(), {"type": "matte", "properties": {"mode": "luma", "filters": [_fill(), {"type": "linear_wipe", "properties": {"completion": 50, "angle": 90}}]}}], c)
	_check(matted.get_pixel(10, 32).a > 0.99 and matted.get_pixel(54, 32).a < 0.01, "マット：別の手順の明るさで切り抜く（右半分が消える）")
	var inverted := await _make([_fill(), {"type": "matte", "properties": {"mode": "luma", "invert": true, "filters": [_fill(), {"type": "linear_wipe", "properties": {"completion": 50, "angle": 90}}]}}], c)
	_check(inverted.get_pixel(10, 32).a < 0.01 and inverted.get_pixel(54, 32).a > 0.99, "マット：反転すると逆側が残る")

	_check(Filters.validate([{"type": "wave_warp", "properties": {"wave": "zigzag"}}]) != "", "検査：波の形の選択肢に無い物は弾く")
	_check(Filters.validate([{"type": "matte", "properties": {"filters": [{"type": "magic"}]}}]).begins_with("マットの中"), "検査：マットの中の手順も調べる")

	# 衝撃波テクスチャ（作者の手順どおり、データ1つで）。
	var recipe: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(SHOCKWAVE))
	_check(Filters.validate(recipe.filters) == "", "衝撃波テクスチャのデータが検査を通る")
	var size := Vector2i(int(recipe.size[0]), int(recipe.size[1]))
	var shock := await _make(recipe.filters, size)
	shock.save_png(OUT.path_join("shockwave_ring.png"))
	var center := Vector2(size) * 0.5
	_check(shock.get_pixelv(Vector2i(center)).a < 0.02, "衝撃波：真ん中は空いている")
	_check(shock.get_pixel(4, 4).a < 0.02, "衝撃波：角は透明")
	var lit := 0
	var gold := 0
	var total := 0
	for i in 360:
		var a := deg_to_rad(float(i))
		for r in range(120, 200, 4):
			var p := Vector2i(center + Vector2(sin(a), -cos(a)) * r)
			var col := shock.get_pixelv(p)
			total += 1
			if col.a > 0.3:
				lit += 1
				if col.r > col.b + 0.2:
					gold += 1
	var ratio := float(lit) / float(total)
	_check(ratio > 0.05 and ratio < 0.7, "衝撃波：輪のあたりに光の筋があり、削れて隙間もある（%.0f%%）" % (ratio * 100.0))
	_check(lit > 0 and float(gold) / float(lit) > 0.8, "衝撃波：金色に着色されている")
	var on_black := Image.create(size.x, size.y, false, Image.FORMAT_RGBA8)
	on_black.fill(Color.BLACK)
	shock.convert(Image.FORMAT_RGBA8)
	on_black.blend_rect(shock, Rect2i(Vector2i.ZERO, size), Vector2i.ZERO)
	on_black.save_png(OUT.path_join("shockwave_on_black.png"))

	print("手順で作るテクスチャ　成功 %d、失敗 %d（絵：%s）" % [_passed, _failed, ProjectSettings.globalize_path(OUT)])
	await process_frame
	quit(0 if _failed == 0 else 1)


func _fill() -> Dictionary:
	return {"type": "fill", "properties": {"color": "#ffffffff"}}


func _band() -> Array:
	return [_fill(), {"type": "linear_wipe", "properties": {"completion": 40, "angle": 0}},
		{"type": "linear_wipe", "properties": {"completion": 40, "angle": 180}}]


func _make(filters: Array, canvas: Vector2i) -> Image:
	var chain := Filters.new()
	root.add_child(chain)
	chain.setup(null, filters, canvas)
	await _frames()
	var image := chain.output.get_image()
	chain.queue_free()
	return image


func _make_from(source: Texture2D, filters: Array) -> Image:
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


func _band_center(image: Image, x: int) -> float:
	var sum := 0.0
	var weight := 0.0
	for y in image.get_height():
		var a := image.get_pixel(x, y).a
		sum += y * a
		weight += a
	return snappedf(sum / maxf(weight, 0.001), 0.5)


func _top_edge(image: Image, x: int) -> int:
	for y in image.get_height():
		if image.get_pixel(x, y).a > 0.5:
			return y
	return -1


func _same(a: Image, b: Image) -> bool:
	return a.get_data() == b.get_data()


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
