# 物に付けたフィルタ効果（AviUtl2）を、再生用の Canvas と編集下見の Canvas の両方で実際の画素から確かめる。
# 色調補正の6つの値・色空間・飽和する、ドロップシャドウの位置・濃さ・拡散・影色・別オブジェクト・物の拡大と回転。
extends SceneTree

const Cuts := preload("res://scripts/strategy/cutscene_sample.gd")
const Canvas := preload("res://scripts/strategy/cutscene_canvas.gd")
const PreviewCanvas := preload("res://scripts/strategy/cutscene_preview_canvas.gd")
const Filters := preload("res://scripts/strategy/cutscene_filter_objects.gd")
const Chain := preload("res://scripts/strategy/cutscene_object_filter_chain.gd")

const BASE := Color(0.8, 0.4, 0.2)
const INSIDE := Vector2(960, 590)
const SHADOW := Vector2(1030, 660)
const FAR := Vector2(1300, 900)
const TOLERANCE := 3

var passed := 0
var failed := 0
var folder := ""
var canvas: Control


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(1920, 1080)
	folder = "user://object-filters-%s" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(folder)
	var image := Image.create_empty(100, 100, false, Image.FORMAT_RGBA8)
	image.fill(BASE)
	image.save_png(folder.path_join("base.png"))
	for script: Script in [Canvas, PreviewCanvas]:
		var label := "再生" if script == Canvas else "下見"
		canvas = script.new()
		root.add_child(canvas)
		canvas.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		await _color_cases(label)
		await _shadow_cases(label)
		await _figure_case(label)
		await _outline_case(label)
		canvas.queue_free()
		await process_frame
	_finish()


func _effect(title: String, properties := {}, options := {}) -> Dictionary:
	var item := {"kind": Filters.EFFECT, "enabled": true}
	Filters.initialize(item, title)
	item.properties.merge(properties, true)
	item.filter_options.merge(options, true)
	return item


func _shot(effects: Array, properties := {}) -> Dictionary:
	var props := {"x": 960.0, "y": 640.0, "scale": 1.0}
	props.merge(properties, true)
	var track := {"id": "picture", "kind": "portrait", "start": 0.0, "end": 2.0,
		"source": folder.path_join("base.png"), "properties": props}
	if not effects.is_empty():
		track.attached_effects = effects
	return {"duration": 2.0, "tracks": [track]}


func _show(shot: Dictionary) -> void:
	var problem := Cuts.validate(shot)
	_check(problem.is_empty(), "作品の検証: " + problem)
	canvas.present(shot)
	canvas.seek(0.5)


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


# AviUtl2 本体と同じ式（YUV）を CPU で計算した期待値。
# 色相・輝度・彩度 → 明るさ（足し算）とコントラスト（0.5 中心）→ 0 未満を 0 → ガンマ → 飽和するなら 1 で止める。
static func _expected_yuv(c: Color, values: Array, clamp_steps := true) -> Color:
	var p: Array[float] = []
	for x: Variant in values:
		p.append(float(x))
	var v := Vector3(c.r, c.g, c.b)
	if p[3] != 0.0 or p[4] != 100.0 or p[5] != 100.0:
		var y := v.dot(Vector3(0.299, 0.587, 0.114))
		var cb := v.dot(Vector3(-0.169, -0.331, 0.5))
		var cr := v.dot(Vector3(0.5, -0.419, -0.081))
		var size := Vector2(cb, cr).length()
		var angle := atan2(cr, cb) if size > 0.0 else 0.0
		y *= p[4] / 100.0
		size = minf(size * p[5] / 100.0, maxf(y, 0.0))
		angle += deg_to_rad(p[3])
		cb = size * cos(angle)
		cr = size * sin(angle)
		v = Vector3(y + 1.402 * cr, y - 0.344 * cb - 0.714 * cr, y + 1.772 * cb)
	var k := p[1] / 100.0
	v = v * k + Vector3.ONE * ((p[0] / 100.0 - 1.5) * k + 0.5)
	var e := pow(2.0, -p[2] / 100.0)
	v = Vector3(pow(maxf(v.x, 0.0), e), pow(maxf(v.y, 0.0), e), pow(maxf(v.z, 0.0), e))
	if clamp_steps:
		v = v.min(Vector3.ONE)
	return Color(clampf(v.x, 0, 1), clampf(v.y, 0, 1), clampf(v.z, 0, 1))


func _color_cases(label: String) -> void:
	_show(_shot([]))
	var plain: Array = await _read([INSIDE, FAR])
	_check(_near(plain[0], BASE), "%s 効果なしは元の色 %s" % [label, plain[0].to_html()])
	var cases := [
		["輝度150", [100.0, 100.0, 0.0, 0.0, 150.0, 100.0]],
		["輝度40", [100.0, 100.0, 0.0, 0.0, 40.0, 100.0]],
		["彩度0", [100.0, 100.0, 0.0, 0.0, 100.0, 0.0]],
		["彩度180", [100.0, 100.0, 0.0, 0.0, 100.0, 180.0]],
		["明るさ60", [60.0, 100.0, 0.0, 0.0, 100.0, 100.0]],
		["コントラスト150", [100.0, 150.0, 0.0, 0.0, 100.0, 100.0]],
		["ガンマ50", [100.0, 100.0, 50.0, 0.0, 100.0, 100.0]],
		["色相120", [100.0, 100.0, 0.0, 120.0, 100.0, 100.0]],
		["全部", [120.0, 80.0, -30.0, -45.0, 110.0, 70.0]],
	]
	for entry: Array in cases:
		var values: Array = entry[1]
		var props := {}
		for k in 6:
			props["filter_00_0%d" % (k + 1)] = values[k]
		_show(_shot([_effect("色調補正", props)]))
		var got: Array = await _read([INSIDE, FAR])
		var expected := _expected_yuv(BASE, values)
		_check(_near(got[0], expected), "%s 色調補正 %s 実測=%s 期待=%s" % [label, entry[0], got[0].to_html(), expected.to_html()])
		_check(_near(got[1], plain[1], 1), "%s 色調補正 %s 物の外は変えない" % [label, entry[0]])
	# 飽和するを外しても、明るさとコントラストは途中で止めずに 1 度に計算する（止めるのは最後だけ）。
	var over := [200.0, 50.0, 0.0, 0.0, 100.0, 100.0]
	_show(_shot([_effect("色調補正", {"filter_00_01": 200.0, "filter_00_02": 50.0}, {"飽和する": false})]))
	var loose: Array = await _read([INSIDE])
	_check(_near(loose[0], _expected_yuv(BASE, over, false)) and _near(loose[0], Color(1.0, 0.95, 0.85)),
		"%s 明るさとコントラストは途中で止めない %s" % [label, loose[0].to_html()])
	# OKLAB：彩度0で灰色、輝度で明るくなる。
	_show(_shot([_effect("色調補正", {"filter_00_06": 0.0}, {"色空間": "OKLAB"})]))
	var lab_gray: Color = (await _read([INSIDE]))[0]
	_check(absi(lab_gray.r8 - lab_gray.g8) <= 2 and absi(lab_gray.g8 - lab_gray.b8) <= 2, "%s OKLAB 彩度0は灰色 %s" % [label, lab_gray.to_html()])
	_show(_shot([_effect("色調補正", {"filter_00_05": 130.0}, {"色空間": "OKLAB"})]))
	var lab_bright: Color = (await _read([INSIDE]))[0]
	_check(lab_bright.get_luminance() > BASE.get_luminance() + 0.1, "%s OKLAB 輝度130で明るくなる %s" % [label, lab_bright.to_html()])
	# 無効にした効果は描かない。
	var off := _effect("色調補正", {"filter_00_06": 0.0})
	off.enabled = false
	_show(_shot([off]))
	_check(_near((await _read([INSIDE]))[0], BASE), "%s 無効の効果は描かない" % label)
	# 無効の効果や、まだ描けない効果が並んでいても、有効な色調補正はかかる。複数の色調補正は上から順に重なる。
	var gray := _effect("色調補正", {"filter_00_06": 0.0})
	var mirror := _effect("反転")
	_show(_shot([off, mirror, gray]))
	_check(_near((await _read([INSIDE]))[0], _expected_yuv(BASE, [100.0, 100.0, 0.0, 0.0, 100.0, 0.0])),
		"%s 他の効果と並んでも色調補正がかかる" % label)
	# 明るさは足し算なので、90 を 2 回で 0.2 暗くなる。
	_show(_shot([_effect("色調補正", {"filter_00_01": 90.0}), _effect("色調補正", {"filter_00_01": 90.0})]))
	_check(_near((await _read([INSIDE]))[0], Color(0.6, 0.2, 0.0)), "%s 2つの色調補正が重なる" % label)


func _shadow_cases(label: String) -> void:
	var red := {"影色": "ff0000"}
	_show(_shot([]))
	var plain: Array = await _read([SHADOW, FAR, Vector2(1100, 700), Vector2(890, 620)])
	var background: Color = plain[1]
	_check(_near(plain[0], background, 1), "%s 影の場所は効果なしだと背景" % label)
	_show(_shot([_effect("ドロップシャドウ", {"effect_25_01": 40.0, "effect_25_02": 40.0, "effect_25_03": 100.0, "effect_25_04": 0.0}, red)]))
	var hard: Array = await _read([SHADOW, INSIDE, FAR, Vector2(1049, 630)])
	_check(_near(hard[0], Color.RED), "%s ドロップシャドウの影が右下に出る %s" % [label, hard[0].to_html()])
	_check(_near(hard[1], BASE), "%s 物は影の上に元の色のまま" % label)
	_check(_near(hard[2], background, 1), "%s 影の外は背景" % label)
	_check(hard[3].r > 0.9, "%s 拡散0は縁まで濃い %s" % [label, hard[3].to_html()])
	_show(_shot([_effect("ドロップシャドウ", {"effect_25_01": 40.0, "effect_25_02": 40.0, "effect_25_03": 50.0, "effect_25_04": 0.0}, red)]))
	var half: Color = (await _read([SHADOW]))[0]
	_check(_near(half, background.lerp(Color.RED, 0.5), 4), "%s 濃さ50で半分 %s" % [label, half.to_html()])
	_show(_shot([_effect("ドロップシャドウ", {"effect_25_01": 40.0, "effect_25_02": 40.0, "effect_25_03": 100.0, "effect_25_04": 20.0}, red)]))
	var soft: Array = await _read([Vector2(1049, 630), Vector2(1030, 640)])
	_check(soft[0].r > background.r + 0.15 and soft[0].r < 0.85, "%s 拡散20で縁がぼける %s" % [label, soft[0].to_html()])
	_check(soft[1].r > 0.85, "%s 拡散20でも内側は濃い %s" % [label, soft[1].to_html()])
	# 物の拡大・回転に合わせて、影のずれも一緒に変わる（AviUtl2 では物の画素で指定する）。
	_show(_shot([_effect("ドロップシャドウ", {"effect_25_01": 40.0, "effect_25_02": 40.0, "effect_25_03": 100.0, "effect_25_04": 0.0}, red)], {"scale": 2.0}))
	_check(_near((await _read([Vector2(1100, 700)]))[0], Color.RED), "%s 拡大2倍で影のずれも2倍" % label)
	_show(_shot([_effect("ドロップシャドウ", {"effect_25_01": 40.0, "effect_25_02": 40.0, "effect_25_03": 100.0, "effect_25_04": 0.0}, red)], {"rotation": 180.0}))
	_check(_near((await _read([Vector2(890, 620)]))[0], Color.RED), "%s 回転180度で影は左上" % label)
	# 帯の不透明度は物と影をまとめて一回だけ掛ける。
	_show(_shot([_effect("ドロップシャドウ", {"effect_25_01": 40.0, "effect_25_02": 40.0, "effect_25_03": 100.0, "effect_25_04": 0.0}, red)], {"opacity": 0.5}))
	var faded: Array = await _read([SHADOW, INSIDE])
	_check(_near(faded[0], background.lerp(Color.RED, 0.5), 4), "%s 不透明度0.5の影 %s" % [label, faded[0].to_html()])
	_check(_near(faded[1], background.lerp(BASE, 0.5), 4), "%s 不透明度0.5の物 %s" % [label, faded[1].to_html()])
	# 後の効果（彩度0）は、別オブジェクトの影にはかからない。
	var gray := _effect("色調補正", {"filter_00_06": 0.0})
	var cast := {"effect_25_01": 40.0, "effect_25_02": 40.0, "effect_25_03": 100.0, "effect_25_04": 0.0}
	_show(_shot([_effect("ドロップシャドウ", cast, red), gray]))
	var joined: Array = await _read([SHADOW, INSIDE])
	_check(_near(joined[0], _expected_yuv(Color.RED, [100.0, 100.0, 0.0, 0.0, 100.0, 0.0])), "%s 同じ物の影は後の彩度0で灰色 %s" % [label, joined[0].to_html()])
	_show(_shot([_effect("ドロップシャドウ", cast, {"影色": "ff0000", "影を別オブジェクトで描画": true}), gray]))
	var apart: Array = await _read([SHADOW, INSIDE])
	_check(_near(apart[0], Color.RED), "%s 別オブジェクトの影は赤のまま %s" % [label, apart[0].to_html()])
	_check(_near(apart[1], _expected_yuv(BASE, [100.0, 100.0, 0.0, 0.0, 100.0, 0.0])), "%s 物は灰色" % label)
	# 効果を外すと元に戻る（同じ Canvas の作り直しで子画面が残らない）。
	_show(_shot([]))
	var back: Array = await _read([SHADOW, INSIDE])
	_check(_near(back[0], background, 1) and _near(back[1], BASE), "%s 効果を外すと元に戻る" % label)


func _figure_case(label: String) -> void:
	var track := {"id": "box", "kind": Cuts.FRAME_CLIP, "start": 0.0, "end": 2.0,
		"figure": {"type": "四角形", "rounded": false},
		"properties": {"x": 960.0, "y": 540.0, "scale": 1.0, "figure_size": 100.0, "color": "#cc6633ff", "opacity": 1.0},
		"attached_effects": [_effect("色調補正", {"filter_00_05": 150.0, "filter_00_06": 50.0}),
			_effect("ドロップシャドウ", {"effect_25_01": 80.0, "effect_25_02": 0.0, "effect_25_03": 100.0, "effect_25_04": 0.0}, {"影色": "0000ff"})]}
	var shot := {"duration": 2.0, "tracks": [track]}
	_show(shot)
	var got: Array = await _read([Vector2(960, 540), Vector2(1040, 540)])
	var expected := _expected_yuv(Color("#cc6633"), [100.0, 100.0, 0.0, 0.0, 150.0, 50.0])
	_check(_near(got[0], expected), "%s 図形の色調補正（輝度・彩度）実測=%s 期待=%s" % [label, got[0].to_html(), expected.to_html()])
	_check(_near(got[1], Color.BLUE), "%s 図形のドロップシャドウ %s" % [label, got[1].to_html()])


# 画像の縁取りと一緒でも色調補正と影がかかり、縁取りを付け外ししても子画面が壊れない。
func _outline_case(label: String) -> void:
	var stroke := {"figure_outline_size": 6.0, "figure_outline_color": "#00ff00ff"}
	var effects := [_effect("色調補正", {"filter_00_06": 0.0}),
		_effect("ドロップシャドウ", {"effect_25_01": 0.0, "effect_25_02": 80.0, "effect_25_03": 100.0, "effect_25_04": 0.0}, {"影色": "0000ff"})]
	var gray := _expected_yuv(BASE, [100.0, 100.0, 0.0, 0.0, 100.0, 0.0])
	var edge := Vector2(1013, 590)
	var below := Vector2(960, 700)
	_show(_shot(effects, stroke))
	var both: Array = await _read([INSIDE, below, edge])
	_check(_near(both[0], gray) and _near(both[1], Color.BLUE), "%s 縁取りと一緒の効果 %s %s" % [label, both[0].to_html(), both[1].to_html()])
	# 縁取りは効果より先に付くので、彩度0で灰色になる。
	_check(absf(both[2].r - both[2].g) < 0.05 and both[2].g > 0.3, "%s 縁取りにも効果がかかる %s" % [label, both[2].to_html()])
	_show(_shot(effects))
	var again: Array = await _read([INSIDE, below, edge])
	_check(_near(again[0], gray) and _near(again[1], Color.BLUE), "%s 縁取りを外しても効果は残る" % label)
	_check(again[2].g < 0.3, "%s 縁取りは消える %s" % [label, again[2].to_html()])
	_show(_shot(effects, stroke))
	await _read([])
	_show(_shot([], stroke))
	var bare: Array = await _read([INSIDE, edge, below])
	_check(_near(bare[0], BASE) and bare[1].g > 0.6 and bare[1].r < 0.3, "%s 効果を外すと縁取りだけ残る %s %s" % [label, bare[0].to_html(), bare[1].to_html()])
	_check(not _near(bare[2], Color.BLUE), "%s 効果を外すと影も消える" % label)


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
