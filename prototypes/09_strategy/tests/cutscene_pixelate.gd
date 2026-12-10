# ドット絵化（升ごとに1色、パレット：自動・プリセット・自分で、ディザ、縁取り）と、共通部品 pixel_palette.gd。
# 画面ありで動かす：xvfb-run -a -s "-screen 0 1920x1080x24" godot --path . --script res://tests/cutscene_pixelate.gd
extends SceneTree

const Filters := preload("res://scripts/strategy/cutscene_filters.gd")
const Palette := preload("res://scripts/strategy/pixel_palette.gd")
const OUT := "user://cutscene_filters"

var _passed := 0
var _failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	var art := _sample_art()
	var art_tex := ImageTexture.create_from_image(art)
	_check(Palette.count_colors(art) > 200, "元の絵はなめらかで色が多い（%d 色）" % Palette.count_colors(art))

	# 共通部品（CPU）。
	var palette := Palette.make_palette(art, 12)
	_check(palette.size() >= 8 and palette.size() <= 12, "自動のパレット：12 色以内（%d 色）" % palette.size())
	_check(Palette.make_palette(art, 12) == palette, "同じ絵なら同じパレット")
	var small := Palette.convert_image(art, {"pixel_size": 4, "palette": palette})
	_check(small.get_size() == art.get_size() / 4, "縮小：4 分の 1 の大きさ（%s）" % small.get_size())
	_check(Palette.count_colors(small) <= 12, "色はパレットの中だけ（%d 色）" % Palette.count_colors(small))
	var lined := Palette.convert_image(art, {"pixel_size": 4, "palette": palette, "outline": Color("#2a1020")})
	var edge := _first_opaque_x(lined, small.get_height() / 2)
	_check(lined.get_pixel(edge, small.get_height() / 2).is_equal_approx(Color("#2a1020")), "縁取り：形のいちばん外の升が縁の色")
	var big := Palette.convert_image(art, {"pixel_size": 4, "palette": palette, "keep_size": true})
	_check(big.get_size() == art.get_size() and big.get_pixel(0 + 40, 40) == big.get_pixel(43, 43), "元の大きさで返すと、4px の四角ごとに同じ色")
	var gb := Palette.palette_from("gameboy")
	var dithered := Palette.convert_image(_gradient(), {"pixel_size": 1, "palette": gb, "dither": 1.0})
	var plain := Palette.convert_image(_gradient(), {"pixel_size": 1, "palette": gb})
	_check(_changes(dithered, 4) > _changes(plain, 4) * 3, "ディザ：となりどうしで色が混ざる（変わり目 %d と %d）" % [_changes(dithered, 4), _changes(plain, 4)])
	var fs := Palette.convert_image(_gradient(), {"pixel_size": 1, "palette": gb, "error_diffusion": true})
	_check(_changes(fs, 4) > _changes(plain, 4) * 3 and Palette.count_colors(fs) <= 4, "誤差を広げるディザも使える")

	# 演出のフィルタ（シェーダー）。
	var filtered := await _apply(art_tex, [_px({"pixel_size": 4, "palette": "auto", "colors": 12})])
	_check(Palette.count_colors(filtered) <= 12, "フィルタ：色は 12 色以内（%d 色）" % Palette.count_colors(filtered))
	_check(filtered.get_pixel(121, 121) == filtered.get_pixel(123, 123) and filtered.get_pixel(121, 121).a > 0.99, "フィルタ：4px の升ごとに1色")
	var pico := await _apply(art_tex, [_px({"pixel_size": 4, "palette": "pico8"})])
	var pico_set := Palette.palette_from("pico8").map(func(c: Color) -> int: return Color(c.r, c.g, c.b, 1.0).to_rgba32())
	_check(_all_in(pico, pico_set), "プリセット：PICO-8 の 16 色だけ")
	var outlined := await _apply(art_tex, [_px({"pixel_size": 4, "palette": "auto", "colors": 12, "outline": "#200a18ff"})])
	var pad := (outlined.get_width() - art.get_width()) / 2
	var y := pad + art.get_height() / 2
	var ox := _first_opaque_x(outlined, y)
	_check(pad >= 4 and outlined.get_pixel(ox, y).is_equal_approx(Color("#200a18")), "フィルタ：縁取り（余白 %d）" % pad)
	var custom := await _apply(art_tex, [_px({"palette": "custom", "custom_colors": ["#ff0000", "#0000ff"]})])
	_check(_all_in(custom, [Color.RED.to_rgba32(), Color.BLUE.to_rgba32()]), "自分で選んだ色（赤と青）だけ")
	# 明るさで選ぶ：灰色のなだらかな帯が、ゲームボーイの4色に暗い順に並ぶ。
	var ramp := Image.create(64, 4, false, Image.FORMAT_RGBA8)
	for x in 64:
		ramp.fill_rect(Rect2i(x, 0, 1, 4), Color(x / 63.0, x / 63.0, x / 63.0))
	var gb_ramp := Palette.convert_image(ramp, {"pixel_size": 1, "palette": gb, "match": "brightness"})
	var rising := true
	for x in range(1, 64):
		if gb_ramp.get_pixel(x, 0).get_luminance() < gb_ramp.get_pixel(x - 1, 0).get_luminance() - 0.001:
			rising = false
	_check(rising and Palette.count_colors(gb_ramp) == 4, "明るさで選ぶ：灰色の帯が4色に暗い順に並ぶ")
	_check(Filters.validate([_px({"custom_colors": ["red?"]})]) != "", "検査：色でない物は弾く")
	_check(Filters.validate([_px({"palette": "nes"})]) != "", "検査：知らないパレットは弾く")

	# 見本：元の絵／自動 12 色／自動 8 色＋縁取り／ゲームボーイ＋ディザ。
	var shots := [art]
	shots.append(await _apply(art_tex, [_px({"pixel_size": 4, "palette": "auto", "colors": 12, "outline": "#2a1020ff"})]))
	shots.append(await _apply(art_tex, [_px({"pixel_size": 6, "palette": "auto", "colors": 8, "outline": "#2a1020ff"})]))
	shots.append(await _apply(art_tex, [_px({"pixel_size": 3, "palette": "gameboy", "dither": 80, "match": "brightness"})]))
	_save_sheet(shots)
	print("ドット絵化　成功 %d、失敗 %d" % [_passed, _failed])
	await process_frame
	quit(0 if _failed == 0 else 1)


func _px(props: Dictionary) -> Dictionary:
	return {"type": "pixelate", "properties": props}


# 試験用の絵：なめらかな影のついた丸い顔のような形（自作、プログラムで描く）。
func _sample_art() -> Image:
	var image := Image.create(240, 240, false, Image.FORMAT_RGBA8)
	image.fill(Color(0, 0, 0, 0))
	var light := Vector2(-0.5, -0.6).normalized()
	for y in 240:
		for x in 240:
			var p := Vector2(x + 0.5, y + 0.5)
			var c := Color(0, 0, 0, 0)
			var d := p.distance_to(Vector2(120, 130))
			if d < 90:
				var n := (p - Vector2(120, 130)) / 90.0
				var shade := 0.55 + 0.45 * clampf(-n.dot(light), -1, 1)
				c = Color(0.98, 0.78, 0.62).lerp(Color(0.75, 0.35, 0.45), 1.0 - shade)
			# 髪（上の帯）
			if d < 92 and p.y < 110 - 10 * sin(p.x / 18.0):
				c = Color(0.95, 0.82, 0.25).lerp(Color(0.7, 0.45, 0.1), clampf((p.y - 40) / 80.0, 0, 1))
			# 目
			for e: Vector2 in [Vector2(90, 140), Vector2(150, 140)]:
				if p.distance_to(e) < 13:
					c = Color(0.15, 0.55, 0.85).lerp(Color(0.05, 0.15, 0.4), clampf((p.y - e.y + 13) / 26.0, 0, 1))
				if p.distance_to(e + Vector2(-4, -5)) < 4:
					c = Color.WHITE
			image.set_pixel(x, y, c)
	return image


func _gradient() -> Image:
	var image := Image.create(64, 16, false, Image.FORMAT_RGBA8)
	for y in 16:
		for x in 64:
			var v := x / 63.0
			image.set_pixel(x, y, Color(0.06 + v * 0.55, 0.22 + v * 0.52, 0.06 + v * 0.0))
	return image


# いちばん多く使われた色の割合（不透明な所の中で）。
func _top_share(image: Image) -> float:
	var counts := {}
	var total := 0
	for y in image.get_height():
		for x in image.get_width():
			var c := image.get_pixel(x, y)
			if c.a > 0.0:
				counts[c.to_rgba32()] = counts.get(c.to_rgba32(), 0) + 1
				total += 1
	return float(counts.values().max()) / maxf(total, 1)


func _changes(image: Image, row: int) -> int:
	var n := 0
	for x in range(1, image.get_width()):
		if image.get_pixel(x, row) != image.get_pixel(x - 1, row):
			n += 1
	return n


func _first_opaque_x(image: Image, y: int) -> int:
	for x in image.get_width():
		if image.get_pixel(x, y).a > 0.5:
			return x
	return -1


func _all_in(image: Image, allowed: Array) -> bool:
	for y in image.get_height():
		for x in image.get_width():
			var c := image.get_pixel(x, y)
			if c.a > 0.0 and not allowed.has(Color(c.r, c.g, c.b, 1.0).to_rgba32()):
				print("    外の色：", c)
				return false
	return true


func _save_sheet(images: Array) -> void:
	var cell := 260
	var sheet := Image.create(cell * images.size(), cell, false, Image.FORMAT_RGBA8)
	sheet.fill(Color("#3a3a44"))
	for i in images.size():
		var image: Image = images[i]
		image.convert(Image.FORMAT_RGBA8)
		sheet.blend_rect(image, Rect2i(Vector2i.ZERO, image.get_size()), Vector2i(i * cell + (cell - image.get_width()) / 2, (cell - image.get_height()) / 2))
	sheet.resize(sheet.get_width() * 2, sheet.get_height() * 2, Image.INTERPOLATE_NEAREST)
	sheet.save_png(OUT.path_join("pixelate.png"))


func _apply(source: Texture2D, filters: Array) -> Image:
	var chain := Filters.new()
	root.add_child(chain)
	chain.setup(source, filters)
	await _frames()
	var image := chain.output.get_image()
	chain.queue_free()
	image.convert(Image.FORMAT_RGBA8)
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
