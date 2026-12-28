# 物の絵の重ねがけのエフェクト（object_image_effects.gd）：初期値はイベントの画面と同じ・色調補正・単色化・反転・モザイク・ぼかし・発光・縁取り・影・足元のずれ・読み込み。
extends SceneTree

const FX := preload("res://scripts/object_image_effects.gd")
const Fields := preload("res://scripts/strategy/cutscene_filter_fields.gd")
const Library := preload("res://scripts/library.gd")

var passed := 0
var failed := 0


func _initialize() -> void:
	var img := Image.create_empty(16, 24, false, Image.FORMAT_RGBA8)
	img.fill_rect(Rect2i(4, 4, 8, 16), Color(0.8, 0.2, 0.2, 1.0))
	_check(FX.defaults("色調補正").get("filter_00_01") == float(Fields.NUMBERS.filter_00_01[4]), "初期値はイベントの画面のフィルタと同じ")
	var list := FX.effects_of({"image_effects": [FX.make("色調補正"), {"filter_name": "マスク"}, {"filter_name": "単色化", "properties": {"filter_03_01": 999}}]})
	_check(list.size() == 2 and float(list[1].properties.filter_03_01) == 100.0, "扱わない種類は外し、範囲の外は上限に収める")
	var same: Array = FX.apply(img, [FX.make("色調補正")])
	_check(_close(same[0].get_pixel(8, 8), img.get_pixel(8, 8)) and same[1] == Vector2i.ZERO, "初期値の色調補正は絵を変えない")
	var bright := FX.make("色調補正")
	bright.properties.filter_00_01 = 50.0
	_check((FX.apply(img, [bright])[0] as Image).get_pixel(8, 8).r < 0.5, "明るさ 50 で暗くなる")
	var mono: Array = FX.apply(img, [FX.make("単色化")])
	var m: Color = mono[0].get_pixel(8, 8)
	_check(absf(m.r - m.g) < 0.01 and absf(m.g - m.b) < 0.01, "単色化で灰色になる（白・輝度を保つ）")
	var inv := FX.make("反転")
	inv.filter_options["輝度反転"] = true
	_check((FX.apply(img, [inv])[0] as Image).get_pixel(8, 8).g > 0.7, "輝度反転")
	_check((FX.apply(img, [FX.make("反転")])[0] as Image).get_pixel(8, 8).is_equal_approx(img.get_pixel(8, 8)), "何も選ばない反転は変えない")
	var blur: Array = FX.apply(img, [FX.make("ぼかし")])
	_check(blur[1] == Vector2i(5, 5) and (blur[0] as Image).get_width() == 26 and (blur[0] as Image).get_pixel(5 + 3, 5 + 10).a > 0.0, "ぼかしは絵を広げ、端の外にもにじむ（足元を 5 ずらす）")
	var border: Array = FX.apply(img, [FX.make("縁取り")])
	var bi: Image = border[0]
	var off: Vector2i = border[1]
	_check(off.x > 0 and bi.get_pixel(off.x + 2, off.y + 10).a > 0.0 and bi.get_pixel(off.x + 8, off.y + 10).r > 0.7 and bi.get_pixel(off.x + 8, off.y + 10).g < 0.3, "縁取りは外に縁を付け、中の色は残す")
	var sh := FX.make("ドロップシャドウ")
	sh.properties.effect_25_01 = 4.0
	sh.properties.effect_25_02 = 4.0
	sh.properties.effect_25_04 = 0.0
	var shadow: Array = FX.apply(img, [sh])
	_check(shadow[1] == Vector2i.ZERO and (shadow[0] as Image).get_size() == Vector2i(20, 28) and (shadow[0] as Image).get_pixel(13, 21).a > 0.2, "右下の影は絵を右下へ広げ、足元はずらさない")
	var glow: Array = FX.apply(img, [FX.make("発光")])
	_check((glow[1] as Vector2i).x > 0, "発光は光を広げる")
	var mosaic := FX.make("モザイク")
	mosaic.properties.filter_31_01 = 8.0
	var mi: Image = FX.apply(img, [mosaic])[0]
	_check(mi.get_pixel(0, 0).is_equal_approx(mi.get_pixel(7, 7)), "モザイクは 8 px の四角を同じ色に")
	var off_one := FX.make("単色化")
	off_one.enabled = false
	_check((FX.apply(img, [off_one])[0] as Image).get_pixel(8, 8).is_equal_approx(img.get_pixel(8, 8)), "切ったエフェクトはかけない")
	# 定義へ：足元と状態の絵もずれる
	var def := {"foot": [8, 22], "_img": img, "states": {"broken": {"_img": img.duplicate(), "foot": [8, 20]}}, "image_effects": [FX.make("ぼかし")]}
	FX.apply_def(def)
	_check(def.foot == [13.0, 27.0] and def.states.broken.foot == [13.0, 25.0] and (def._img as Image).get_width() == 26, "定義の絵・状態の絵にかけ、足元の点をずらす")
	var plain := {"foot": [8, 22], "_img": img}
	FX.apply_def(plain)
	_check(plain.foot == [8, 22] and plain._img == img, "エフェクトの無い物はそのまま")
	# 素材台帳の読み込み：エフェクトの無い素材の絵と足元は変わらない
	var defs: Dictionary = Library.load_objects()
	_check(not defs.is_empty() and defs.values().all(func(d): return not d.has("image_effects")), "今の素材にはエフェクトが無い（読み込みは今まで通り）")
	var t0 := Time.get_ticks_msec()
	var big := Image.create_empty(160, 160, false, Image.FORMAT_RGBA8)
	big.fill_rect(Rect2i(20, 20, 120, 120), Color(0.3, 0.6, 0.4))
	FX.apply(big, [FX.make("色調補正"), FX.make("縁取り"), FX.make("ドロップシャドウ")])
	var ms := Time.get_ticks_msec() - t0
	print("160×160 に3つ：%d ms" % ms)
	_check(ms < 3000, "大きめの絵でも読み込みで待たせない（%d ms）" % ms)
	print("物の絵のエフェクト：成功 %d、失敗 %d" % [passed, failed])
	quit(1 if failed > 0 else 0)


func _close(a: Color, b: Color) -> bool:
	return absf(a.r - b.r) < 0.02 and absf(a.g - b.g) < 0.02 and absf(a.b - b.b) < 0.02 and absf(a.a - b.a) < 0.02


func _check(ok: bool, label: String) -> void:
	if ok: passed += 1
	else: failed += 1
	print(("OK " if ok else "NG ") + label)
