# 物に付けた、透明度や物の範囲を変える効果（AviUtl2）を、再生用と編集下見の Canvas の両方で実際の画素から確かめる。
# フェード・領域拡張・インターレース解除・マスク・ワイプ。物は 0〜2 秒に出ている。
extends SceneTree

const Cuts := preload("res://scripts/strategy/cutscene_sample.gd")
const Canvas := preload("res://scripts/strategy/cutscene_canvas.gd")
const PreviewCanvas := preload("res://scripts/strategy/cutscene_preview_canvas.gd")
const Filters := preload("res://scripts/strategy/cutscene_filter_objects.gd")
const Alpha := preload("res://scripts/strategy/cutscene_object_alpha_effects.gd")

# 100×100 の4色の絵。x=960, y=590（絵の中央）に置くので x 910〜1010、y 540〜640、中心 (960, 590)。
const RED := Color(0.8, 0.2, 0.2)
const GREEN := Color(0.2, 0.8, 0.2)
const BLUE := Color(0.2, 0.2, 0.8)
const WHITE := Color(0.9, 0.9, 0.9)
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
	folder = "user://object-filters-mask-%s" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(folder)
	var image := Image.create_empty(100, 100, false, Image.FORMAT_RGBA8)
	image.fill_rect(Rect2i(0, 0, 50, 50), RED)
	image.fill_rect(Rect2i(50, 0, 50, 50), GREEN)
	image.fill_rect(Rect2i(0, 50, 50, 50), BLUE)
	image.fill_rect(Rect2i(50, 50, 50, 50), WHITE)
	image.save_png(folder.path_join("quarters.png"))
	# 1・3・5…行目が赤、2・4・6…行目が緑の横縞（インターレース解除用）。
	var rows := Image.create_empty(100, 100, false, Image.FORMAT_RGBA8)
	for y in 100:
		rows.fill_rect(Rect2i(0, y, 100, 1), RED if y % 2 == 0 else GREEN)
	rows.save_png(folder.path_join("rows.png"))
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


# 透明度の効果の式（AviUtl2 に付いているスクリプトと同じ考え方）。
func _formulas() -> void:
	_check(is_equal_approx(Alpha.fade(0.5, 0.5, 0.25, 2.0), 0.5), "フェードのイン途中")
	_check(is_equal_approx(Alpha.fade(0.5, 0.5, 1.9, 2.0), 0.2), "フェードのアウト途中")
	_check(is_equal_approx(Alpha.fade(0.0, 0.0, 0.0, 2.0), 1.0), "フェード 0 秒ならかけない")
	_check(is_equal_approx(Alpha.fade(0.5, 0.0, 1.99, 2.0), 1.0), "アウト 0 秒なら終わりは消えない")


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
	picture = "quarters.png"
	# フェード：イン 0.5 秒の途中（0.25 秒）で半分の濃さ、アウトの途中（1.9 秒）で 0.2。
	got = await _look(_effect("フェード", {"effect_57_01": 0.5, "effect_57_02": 0.5}), [TL], 0.25)
	_check(_near(got[0], _mix(RED, 0.5), 5), "%s フェード（イン途中） %s" % [label, got[0].to_html(false)])
	got = await _look(_effect("フェード", {"effect_57_01": 0.5, "effect_57_02": 0.5}), [TL], 1.9)
	_check(_near(got[0], _mix(RED, 0.2), 5), "%s フェード（アウト途中） %s" % [label, got[0].to_html(false)])
	got = await _look(_effect("フェード", {"effect_57_01": 0.5, "effect_57_02": 0.5}), [TL], 1.0)
	_check(_same(got[0], RED), "%s フェード（間はそのまま）" % label)
	# 領域拡張：上20・左40 広げると、範囲は元の中心のまま 140×120 になり、絵は右へ20・下へ10 ずれる。
	got = await _look(_effect("領域拡張", {"effect_90_01": 20.0, "effect_90_03": 40.0}),
		[Vector2(935, 555), Vector2(925, 548), Vector2(1020, 645), Vector2(895, 535)])
	_check(_same(got[0], RED) and _empty(got[1]) and _same(got[2], WHITE) and _empty(got[3]),
		"%s 領域拡張（絵がずれる） %s %s" % [label, got[0].to_html(false), got[2].to_html(false)])
	got = await _look(_effect("領域拡張", {"effect_90_01": 20.0, "effect_90_03": 40.0}, {"塗りつぶし": true}),
		[Vector2(895, 535), Vector2(1025, 535), Vector2(895, 645)])
	_check(_same(got[0], RED) and _same(got[1], GREEN) and _same(got[2], BLUE),
		"%s 領域拡張（塗りつぶし） %s" % [label, got[0].to_html(false)])
	got = await _look(_effect("領域拡張"), [TL, BR, Vector2(905, 565)])
	_check(_same(got[0], RED) and _same(got[1], WHITE) and _empty(got[2]), "%s 領域拡張（0 なら変わらない）" % label)
	# 領域拡張の後の範囲を、次の効果（ここではマスクの「元のサイズに合わせる」）が使う。
	got = await _look([_effect("領域拡張", {"effect_90_03": 100.0}),
		_effect("マスク", {}, {"マスクの種類": "四角形", "元のサイズに合わせる": true})], [Vector2(1005, 565)])
	_check(_same(got[0], RED), "%s 領域拡張の後の範囲 %s" % [label, got[0].to_html(false)])
	# インターレース解除：奇数は 1・3・5…行目（赤）、偶数は 2・4・6…行目（緑）を残して間を埋める。二重化は赤が2行ずつ。
	picture = "rows.png"
	var stripes := [Vector2(930, 560.5), Vector2(950, 561.5), Vector2(990, 600.5), Vector2(990, 601.5)]
	got = await _look(_effect("インターレース解除"), stripes)
	_check(got.all(func(c: Color) -> bool: return _same(c, RED)), "%s インターレース解除（奇数） %s" % [label, got[1].to_html(false)])
	got = await _look(_effect("インターレース解除", {}, {"解除方法": "偶数"}), stripes)
	_check(got.all(func(c: Color) -> bool: return _same(c, GREEN)), "%s インターレース解除（偶数） %s" % [label, got[0].to_html(false)])
	got = await _look(_effect("インターレース解除", {}, {"解除方法": "二重化"}), stripes)
	_check(got.all(func(c: Color) -> bool: return _same(c, RED)), "%s インターレース解除（二重化）" % label)
	picture = "quarters.png"
	# マスク：円・サイズ 50 を中心に置く。外は消え、反転なら中が消える。
	got = await _look(_effect("マスク", {"filter_10_05": 50.0}), [NEAR_CENTER, TL])
	_check(_same(got[0], RED) and _empty(got[1]), "%s マスク（円） %s" % [label, got[1].to_html(false)])
	got = await _look(_effect("マスク", {"filter_10_05": 50.0}, {"マスクの反転": true}), [NEAR_CENTER, TL])
	_check(_empty(got[0]) and _same(got[1], RED), "%s マスクの反転" % label)
	got = await _look(_effect("マスク", {"filter_10_01": -25.0, "filter_10_02": -25.0, "filter_10_05": 40.0}), [TL, BR])
	_check(_same(got[0], RED) and _empty(got[1]), "%s マスクの位置" % label)
	got = await _look(_effect("マスク", {"filter_10_05": 60.0, "filter_10_06": 50.0}, {"マスクの種類": "四角形"}),
		[Vector2(950, 565), Vector2(930, 590)])
	_check(_same(got[0], RED) and _empty(got[1]), "%s マスクの縦横比（横が半分）" % label)
	got = await _look(_effect("マスク", {"filter_10_04": 45.0, "filter_10_05": 60.0}, {"マスクの種類": "四角形"}),
		[Vector2(960, 552), Vector2(932, 562)])
	_check(_same(got[0], GREEN) and _empty(got[1]), "%s マスクの回転 %s %s" % [label, got[0].to_html(false), got[1].to_html(false)])
	got = await _look(_effect("マスク", {}, {"マスクの種類": "四角形", "元のサイズに合わせる": true}), [TL, BR, Vector2(912, 542)])
	_check(_same(got[0], RED) and _same(got[1], WHITE) and _same(got[2], RED), "%s マスク（元のサイズに合わせる）" % label)
	got = await _look(_effect("マスク", {"filter_10_05": 0.0}), [TL, BR])
	_check(_empty(got[0]) and _empty(got[1]), "%s マスク（サイズ 0 で全部消える）" % label)
	got = await _look(_effect("マスク", {"filter_10_05": 0.0}, {"マスクの反転": true}), [TL])
	_check(_same(got[0], RED), "%s マスク（サイズ 0 の反転はそのまま）" % label)
	got = await _look(_effect("マスク", {"filter_10_05": 50.0, "filter_10_07": 10.0}), [Vector2(960, 565), NEAR_CENTER])
	_check(_near(got[0], _mix(GREEN, 0.5), 40) and not _same(got[0], GREEN) and not _empty(got[0]) and _same(got[1], RED),
		"%s マスクのぼかし %s" % [label, got[0].to_html(false)])
	# ワイプ（円）：イン 0.5 秒の 0.2 秒目は進み 0.4。中心から円が広がる。反転なら外側から現れる。
	var wipe := {"effect_58_01": 0.5, "effect_58_02": 0.5, "effect_58_03": 0.0}
	got = await _look(_effect("ワイプ", wipe), [NEAR_CENTER, TL, CORNER], 0.2)
	_check(_same(got[0], RED) and _empty(got[1]) and _empty(got[2]), "%s ワイプ（円・イン）" % label)
	got = await _look(_effect("ワイプ", wipe, {"反転(イン)": true}), [NEAR_CENTER, TL, CORNER], 0.2)
	_check(_empty(got[0]) and _empty(got[1]) and _same(got[2], RED), "%s ワイプ（円・反転）" % label)
	got = await _look(_effect("ワイプ", wipe), [NEAR_CENTER, TL], 1.9)
	_check(_same(got[0], RED) and _empty(got[1]), "%s ワイプ（円・アウト）" % label)
	got = await _look(_effect("ワイプ", wipe), [CORNER, BR], 1.0)
	_check(_same(got[0], RED) and _same(got[1], WHITE), "%s ワイプ（間はそのまま）" % label)
	got = await _look(_effect("ワイプ", wipe, {"ワイプの種類": "ワイプ(縦)"}), [TL, BL], 0.25)
	_check(_same(got[0], RED) and _empty(got[1]), "%s ワイプ（縦）" % label)
	got = await _look(_effect("ワイプ", wipe, {"ワイプの種類": "ワイプ(横)"}), [TL, TR], 0.25)
	_check(_same(got[0], RED) and _empty(got[1]), "%s ワイプ（横）" % label)
	got = await _look(_effect("ワイプ", wipe, {"ワイプの種類": "ワイプ(時計)"}), [TR, BR, BL, TL], 0.25)
	_check(_same(got[0], GREEN) and _same(got[1], WHITE) and _empty(got[2]) and _empty(got[3]), "%s ワイプ（時計）" % label)
	got = await _look(_effect("ワイプ", wipe, {"ワイプの種類": "ワイプ(四角)"}), [NEAR_CENTER, TL], 0.2)
	_check(_same(got[0], RED) and _empty(got[1]), "%s ワイプ（四角）" % label)
	for kind in ["ワイプ(星型)", "ワイプ(ハート)"]:
		got = await _look(_effect("ワイプ", wipe, {"ワイプの種類": kind}), [CORNER, BR], 0.499)
		_check(_same(got[0], RED) and _same(got[1], WHITE), "%s %s（終わりには覆いきる） %s" % [label, kind, got[0].to_html(false)])
		got = await _look(_effect("ワイプ", wipe, {"ワイプの種類": kind}), [CORNER, NEAR_CENTER], 0.1)
		_check(_empty(got[0]) and _same(got[1], RED), "%s %s（中心から広がる）" % [label, kind])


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
