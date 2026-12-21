# 物に付けた、模様や画像で絵を変える効果（AviUtl2）を、再生用と編集下見の Canvas の両方で実際の画素から確かめる。
# ノイズ・揺らぎ・ディスプレイスメントマップ・万華鏡・画像合成。物は 0〜2 秒に出ている。
extends SceneTree

const Cuts := preload("res://scripts/strategy/cutscene_sample.gd")
const Canvas := preload("res://scripts/strategy/cutscene_canvas.gd")
const PreviewCanvas := preload("res://scripts/strategy/cutscene_preview_canvas.gd")
const Filters := preload("res://scripts/strategy/cutscene_filter_objects.gd")
const Chain := preload("res://scripts/strategy/cutscene_object_filter_chain.gd")

# 100×100 の4色の絵。x=960, y=590（絵の中央）に置くので x 910〜1010、y 540〜640、中心 (960, 590)。
const RED := Color(0.8, 0.2, 0.2)
const GREEN := Color(0.2, 0.8, 0.2)
const BLUE := Color(0.2, 0.2, 0.8)
const WHITE := Color(0.9, 0.9, 0.9)
const YELLOW := Color(1.0, 0.9, 0.1)
const TL := Vector2(935, 565)
const TR := Vector2(985, 565)
const BL := Vector2(935, 615)
const BR := Vector2(985, 615)
const NEAR_CENTER := Vector2(950, 580)
const CORNER := Vector2(912, 542)
const FAR := Vector2(1300, 900)
const TOLERANCE := 3

var passed := 0
var failed := 0
var folder := ""
var canvas: Control
var background := Color.BLACK
var picture := "quarters.png"


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(1920, 1080)
	folder = "user://object-filters-texture-%s" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(folder)
	var image := Image.create_empty(100, 100, false, Image.FORMAT_RGBA8)
	image.fill_rect(Rect2i(0, 0, 50, 50), RED)
	image.fill_rect(Rect2i(50, 0, 50, 50), GREEN)
	image.fill_rect(Rect2i(0, 50, 50, 50), BLUE)
	image.fill_rect(Rect2i(50, 50, 50, 50), WHITE)
	image.save_png(folder.path_join("quarters.png"))
	# 画像合成で重ねる 20×20 の黄色と黒の絵。
	var yellow := Image.create_empty(20, 20, false, Image.FORMAT_RGBA8)
	yellow.fill(YELLOW)
	yellow.save_png(folder.path_join("yellow.png"))
	var black := Image.create_empty(20, 20, false, Image.FORMAT_RGBA8)
	black.fill(Color.BLACK)
	black.save_png(folder.path_join("black.png"))
	_formulas()
	for script: Script in [Canvas, PreviewCanvas]:
		var label := "再生" if script == Canvas else "下見"
		canvas = script.new()
		root.add_child(canvas)
		canvas.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_show(_shot([]))
		background = (await _read([FAR]))[0]
		await _cases(label)
		canvas.queue_free()
		await process_frame
	_finish()


# 万華鏡の大きさ（AviUtl2 に付いているスクリプトと同じ）。
func _formulas() -> void:
	var item := _effect("万華鏡")
	var layout := Chain._kaleido_layout(item, Rect2(-50, -50, 100, 100))
	# 長さ 100・6角・繰り返し 2：高さ ceil(3×100×cos30°)×2 = 520、幅は 4 の倍数でないので ceil(300)×2 = 600。
	_check(layout.out_size == Vector2(600, 520), "万華鏡の大きさ %s" % layout.out_size)
	_check(Chain._kaleido_layout(_effect("万華鏡", {"effect_40_05": 7.0}), Rect2(-50, -50, 100, 100)).sides == 6, "万華鏡の角数は偶数に切り下げ")
	_check(Chain._kaleido_layout(_effect("万華鏡", {"effect_40_05": 2.0}), Rect2(-50, -50, 100, 100)).sides == 4, "万華鏡の角数は 4 以上")
	var square := Chain._kaleido_layout(_effect("万華鏡", {"effect_40_05": 8.0}), Rect2(-50, -50, 100, 100))
	_check(square.out_size.x == square.out_size.y, "万華鏡 8 角は正方形 %s" % square.out_size)
	_check(Chain._kaleido_layout(_effect("万華鏡", {"effect_40_07": 300.0}), Rect2(-50, -50, 100, 100)).leg == 50.0, "万華鏡の固定サイズ")


func _effect(title: String, properties := {}, options := {}) -> Dictionary:
	var item := {"kind": Filters.EFFECT, "enabled": true}
	Filters.initialize(item, title)
	item.properties.merge(properties, true)
	item.filter_options.merge(options, true)
	return item


func _shot(effects: Array, properties := {}) -> Dictionary:
	var props := {"x": 960.0, "y": 590.0, "scale": 1.0}
	props.merge(properties, true)
	var track := {"id": "picture", "kind": "portrait", "start": 0.0, "end": 2.0,
		"source": folder.path_join(picture), "properties": props}
	if not effects.is_empty():
		track.attached_effects = effects
	return {"duration": 2.0, "tracks": [track]}


func _look(effect: Variant, points: Array, at := 0.5) -> Array:
	_show(_shot(effect if effect is Array else [effect]), at)
	return await _read(points)


func _empty(c: Color) -> bool:
	return _near(c, background, 2)


func _same(a: Color, b: Color) -> bool:
	return _near(a, b)


func _mix(c: Color, amount: float) -> Color:
	return c * amount + background * (1.0 - amount)


func _cases(label: String) -> void:
	var got: Array
	var plain: Array = await _look([], [TL, TR, BL, BR])
	# ノイズ：強さ 0 なら何もしない。強さ 200 以上・しきい値 100 なら透明度に 0 を掛けて消える。
	got = await _look(_effect("ノイズ", {"filter_30_01": 0.0}), [TL, BR])
	_check(_same(got[0], RED) and _same(got[1], WHITE), "%s ノイズ（強さ 0）" % label)
	got = await _look(_effect("ノイズ", {"filter_30_01": 200.0}), [TL, BR])
	_check(_empty(got[0]) and _empty(got[1]), "%s ノイズ（強さ 200 で消える）" % label)
	got = await _look(_effect("ノイズ", {"filter_30_08": 100.0}), [TL, BR])
	_check(_empty(got[0]) and _empty(got[1]), "%s ノイズ（しきい値 100 で消える）" % label)
	# 強さ 100：ところどころ薄くなり、元より濃くはならない。
	var grid := []
	for y in range(545, 640, 9):
		for x in range(915, 1010, 9):
			grid.append(Vector2(x, y))
	var bare: Array = await _look([], grid)
	got = await _look(_effect("ノイズ", {"filter_30_05": 5.0, "filter_30_06": 5.0}), grid)
	var dimmer := 0
	var brighter := 0
	for i in grid.size():
		if got[i].get_luminance() < bare[i].get_luminance() - 0.03:
			dimmer += 1
		if got[i].get_luminance() > bare[i].get_luminance() + 0.03:
			brighter += 1
	_check(dimmer > grid.size() / 5 and brighter == 0, "%s ノイズ（ところどころ薄くなる） %d/%d %d" % [label, dimmer, grid.size(), brighter])
	var later: Array = await _look(_effect("ノイズ", {"filter_30_05": 5.0, "filter_30_06": 5.0, "filter_30_02": 200.0}), grid, 1.0)
	_check(later != got, "%s ノイズ（速度で模様が動く）" % label)
	var seeded: Array = await _look(_effect("ノイズ", {"filter_30_05": 5.0, "filter_30_06": 5.0, "filter_30_09": 3.0}), grid)
	_check(seeded != got, "%s ノイズ（シードで模様が変わる）" % label)
	# RGB毎に乗算：色ごとに違う模様なので、元の色の比が変わる所がある。
	got = await _look(_effect("ノイズ", {"filter_30_05": 5.0, "filter_30_06": 5.0}, {"合成モード": "RGB毎に乗算"}), grid)
	var tinted := 0
	for i in grid.size():
		var a: Color = got[i]
		var b: Color = bare[i]
		if absf(a.r / maxf(a.g, 0.01) - b.r / maxf(b.g, 0.01)) > 0.3:
			tinted += 1
	_check(tinted > 0, "%s ノイズ（RGB毎に乗算） %d" % [label, tinted])
	# ノイズ(仮想バッファ)：同じ模様を、項目の番号（effect_78_〜）で読む。既定の合成は RGB毎に乗算。
	got = await _look(_effect("ノイズ(仮想バッファ)", {"effect_78_01": 0.0}), [TL, BR])
	_check(_same(got[0], RED) and _same(got[1], WHITE), "%s ノイズ(仮想バッファ)（強さ 0）" % label)
	got = await _look(_effect("ノイズ(仮想バッファ)", {"effect_78_01": 200.0}), [TL, BR])
	_check(_near(got[0], Color.BLACK, 2) and _near(got[1], Color.BLACK, 2), "%s ノイズ(仮想バッファ)（強さ 200 で色が 0 になる） %s" % [label, got])
	var buffered: Array = await _look(_effect("ノイズ(仮想バッファ)", {"effect_78_05": 5.0, "effect_78_06": 5.0}), grid)
	var plain_rgb: Array = await _look(_effect("ノイズ", {"filter_30_05": 5.0, "filter_30_06": 5.0}, {"合成モード": "RGB毎に乗算"}), grid)
	_check(buffered == plain_rgb, "%s ノイズ(仮想バッファ)は RGB毎に乗算のノイズと同じ模様" % label)
	var reseeded: Array = await _look(_effect("ノイズ(仮想バッファ)", {"effect_78_05": 5.0, "effect_78_06": 5.0, "effect_78_09": 3.0}), grid)
	_check(reseeded != buffered, "%s ノイズ(仮想バッファ)（シードで模様が変わる）" % label)
	# 揺らぎ：強さ 0 なら何もしない。強さ 8 なら境目から 8 画素より離れた所は変わらず、境目の近くは揺れる。
	got = await _look(_effect("揺らぎ", {"effect_42_01": 0.0}), [TL, BR])
	_check(_same(got[0], RED) and _same(got[1], WHITE), "%s 揺らぎ（強さ 0）" % label)
	var seam := []
	for y in range(546, 636, 3):
		seam.append(Vector2(958, y))
	bare = await _look([], seam + [TL, BR])
	got = await _look(_effect("揺らぎ"), seam + [TL, BR, FAR, Vector2(905, 565)])
	var moved := 0
	for i in seam.size():
		if not _same(got[i], bare[i]):
			moved += 1
	_check(moved > 0 and _same(got[seam.size()], RED) and _same(got[seam.size() + 1], WHITE)
		and _empty(got[seam.size() + 2]) and _empty(got[seam.size() + 3]),
		"%s 揺らぎ（境目が揺れる） %d/%d" % [label, moved, seam.size()])
	# ディスプレイスメントマップ（円・サイズ 200 で物を覆う）：変形X 20 なら絵が右へ 20 ずれ、左端は透明（境界色なら端の色）。
	var shift := {"filter_24_08": 20.0}
	got = await _look(_effect("ディスプレイスメントマップ", shift), [Vector2(965, 565), Vector2(915, 565), BR])
	_check(_same(got[0], RED) and _empty(got[1]) and _same(got[2], WHITE),
		"%s ディスプレイスメントマップ（移動） %s %s" % [label, got[0].to_html(false), got[1].to_html(false)])
	got = await _look(_effect("ディスプレイスメントマップ", shift, {"画像の領域外を境界色とする": true}),
		[Vector2(915, 565), Vector2(905, 565), FAR])
	_check(_same(got[0], RED) and _empty(got[1]) and _empty(got[2]), "%s ディスプレイスメントマップ（境界色）" % label)
	got = await _look(_effect("ディスプレイスメントマップ", {"filter_24_08": 20.0, "filter_24_05": 0.0}), [Vector2(965, 565)])
	_check(_same(got[0], GREEN), "%s ディスプレイスメントマップ（サイズ 0 なら何もしない）" % label)
	got = await _look(_effect("ディスプレイスメントマップ", {"filter_24_08": 20.0, "filter_24_05": 0.0}, {"マップの反転": true}),
		[Vector2(965, 565)])
	_check(_same(got[0], RED), "%s ディスプレイスメントマップ（サイズ 0 の反転は全部ずれる）" % label)
	got = await _look(_effect("ディスプレイスメントマップ", {"filter_24_08": 20.0}, {"マップの反転": true}), [Vector2(965, 565)])
	_check(_same(got[0], GREEN), "%s ディスプレイスメントマップ（反転で円の中は動かない）" % label)
	# 拡大変形 100：図形の中心（右へ 20）から 2 倍に広げるので、中心の左 25 の所に右側の緑が来る。
	got = await _look(_effect("ディスプレイスメントマップ", {"filter_24_01": 20.0, "filter_24_10": 100.0}, {"変形方法": "拡大変形"}),
		[Vector2(955, 565), CORNER])
	_check(_same(got[0], GREEN) and not _empty(got[1]), "%s ディスプレイスメントマップ（拡大） %s" % [label, got[0].to_html(false)])
	# 回転変形 180：中心のまわりに半回転するので、左上に右下の白が来る。
	got = await _look(_effect("ディスプレイスメントマップ", {"filter_24_12": 180.0}, {"変形方法": "回転変形"}), [TL, BR])
	_check(_same(got[0], WHITE) and _same(got[1], RED), "%s ディスプレイスメントマップ（回転）" % label)
	# 万華鏡：長さ 0 なら全部消える。
	got = await _look(_effect("万華鏡", {"effect_40_03": 0.0}), [TL, BR])
	_check(_empty(got[0]) and _empty(got[1]), "%s 万華鏡（長さ 0）" % label)
	var ring := []
	# 区切りの線（30°・90°・150°…）で鏡に映した所どうしは同じ色。なので 120° ごとの回転でも同じ。
	for k in 3:
		for a: float in [0.3 + TAU * k / 3.0, PI / 3.0 - 0.3 + TAU * k / 3.0]:
			ring.append(Vector2(960, 590) + Vector2(sin(a), -cos(a)) * 30.0)
	got = await _look(_effect("万華鏡"), ring)
	var even := true
	for c: Color in got:
		even = even and _near(c, got[0], 6) and not _empty(c)
	_check(even, "%s 万華鏡（鏡に映した対称） %s" % [label, str(got.map(func(c: Color) -> String: return c.to_html(false)))])
	# 元の絵の三角形は中心から下向きなので、中心のすぐ近くは下半分（青と白）の色になる。
	got = await _look(_effect("万華鏡"), [Vector2(960, 590) + Vector2(sin(PI + 0.3), -cos(PI + 0.3)) * 20.0])
	_check(_near(got[0], BLUE, 6) or _near(got[0], WHITE, 6), "%s 万華鏡（下の三角形を使う） %s" % [label, got[0].to_html(false)])
	got = await _look(_effect("万華鏡", {}, {"円形マスク": true}), [Vector2(1240, 840), ring[0]])
	_check(_empty(got[0]) and not _empty(got[1]), "%s 万華鏡（円形マスク）" % label)
	# 画像合成：黄色 20×20 を中央に置く。ループしなければ外は元のまま、ループすれば全体が黄色。
	var paste := {"画像": folder.path_join("yellow.png"), "ループ画像": false}
	got = await _look(_effect("画像合成", {}, paste), [Vector2(955, 585), TL, FAR])
	_check(_same(got[0], YELLOW) and _same(got[1], RED) and _empty(got[2]), "%s 画像合成（中央） %s" % [label, got[0].to_html(false)])
	got = await _look(_effect("画像合成", {}, {"画像": folder.path_join("yellow.png")}), [TL, BR, FAR])
	_check(_same(got[0], YELLOW) and _same(got[1], YELLOW) and _empty(got[2]), "%s 画像合成（ループ画像）" % label)
	got = await _look(_effect("画像合成", {}, paste.merged({"配置": "左寄せ[上]"})), [Vector2(915, 545), Vector2(935, 545)])
	_check(_same(got[0], YELLOW) and _same(got[1], RED), "%s 画像合成（左上に寄せる）" % label)
	got = await _look(_effect("画像合成", {"filter_26_01": -30.0, "filter_26_04": 200.0}, paste), [Vector2(925, 572), Vector2(905, 590), BR])
	_check(_same(got[0], YELLOW) and _empty(got[1]) and _same(got[2], WHITE), "%s 画像合成（位置と拡大率）" % label)
	got = await _look(_effect("画像合成", {}, {"画像": folder.path_join("black.png"), "合成モード": "輝度をアルファ値として乗算"}), [TL, BR])
	_check(_empty(got[0]) and _empty(got[1]), "%s 画像合成（輝度をアルファ値として乗算）" % label)
	got = await _look(_effect("画像合成", {}, {"画像": folder.path_join("yellow.png"), "合成モード": "後方から合成"}), [TL])
	_check(_same(got[0], RED), "%s 画像合成（後方から合成）" % label)
	got = await _look(_effect("画像合成", {}, {"画像": folder.path_join("yellow.png"), "合成モード": "前方から合成"}), [TL])
	_check(_same(got[0], YELLOW), "%s 画像合成（前方から合成）" % label)
	got = await _look(_effect("画像合成", {"filter_26_04": 0.0}, {"画像": folder.path_join("yellow.png")}), [TL])
	_check(_same(got[0], RED), "%s 画像合成（拡大率 0 は何もしない）" % label)
	got = await _look(_effect("画像合成"), [TL])
	_check(_same(got[0], RED), "%s 画像合成（画像なし）" % label)
	_check(plain[0] == RED or _same(plain[0], RED), "%s 効果なしの絵" % label)


func _show(shot: Dictionary, at := 0.5) -> void:
	var problem := Cuts.validate(shot)
	_check(problem.is_empty(), "作品の検証: " + problem)
	canvas.present(shot)
	canvas.seek(at)


func _read(points: Array) -> Array:
	for i in 3:
		await process_frame
		await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	var transform: Transform2D = canvas.get_global_transform_with_canvas() * canvas._stage_view()
	var result := []
	for point: Vector2 in points:
		result.append(image.get_pixelv(Vector2i((transform * point).round())))
	return result


func _near(got: Color, expected: Color, tolerance := TOLERANCE) -> bool:
	return absi(got.r8 - expected.r8) <= tolerance and absi(got.g8 - expected.g8) <= tolerance \
		and absi(got.b8 - expected.b8) <= tolerance


func _check(ok: bool, label: String) -> bool:
	if ok:
		passed += 1
	else:
		failed += 1
		print("失敗: ", label)
	return ok


func _finish() -> void:
	print("成功 %d 失敗 %d" % [passed, failed])
	quit(1 if failed > 0 else 0)
