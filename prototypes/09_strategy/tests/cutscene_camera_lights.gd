# カメラ制御の光源（AviUtl2 の 平行光源・スポット光源・点光源・環境光・ライトブルーム・材質設定(カメラ制御)）を確かめる。
# 光源を集めた値、1点の明るさの倍率、再生用と編集下見の Canvas で実際に描いた画素を見る。
extends SceneTree

const Cuts := preload("res://scripts/strategy/cutscene_sample.gd")
const Canvas := preload("res://scripts/strategy/cutscene_canvas.gd")
const PreviewCanvas := preload("res://scripts/strategy/cutscene_preview_canvas.gd")
const Filters := preload("res://scripts/strategy/cutscene_filter_objects.gd")
const Lights := preload("res://scripts/strategy/cutscene_camera_lights.gd")

# 800×400 の灰色の絵。x=960, y=740（足元）に置くので x 560〜1360、y 340〜740、中心は (960, 540)。
const GRAY := 0.6
const CENTER := Vector2(960, 540)
const EDGE := Vector2(600, 540)
const OUTSIDE := Vector2(540, 540)
const TOLERANCE := 4

var passed := 0
var failed := 0
var folder := ""
var canvas: Control


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(1920, 1080)
	folder = "user://camera-lights-%s" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(folder)
	var image := Image.create_empty(800, 400, false, Image.FORMAT_RGBA8)
	image.fill(Color(GRAY, GRAY, GRAY))
	image.save_png(folder.path_join("gray.png"))
	var block := Image.create_empty(100, 100, false, Image.FORMAT_RGBA8)
	block.fill(Color.WHITE)
	block.save_png(folder.path_join("white.png"))
	_values()
	for script: Script in [Canvas, PreviewCanvas]:
		var label := "再生" if script == Canvas else "下見"
		canvas = script.new()
		root.add_child(canvas)
		canvas.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		await _pixels(label)
		canvas.queue_free()
		await process_frame
	_finish()


func _effect(title: String, properties := {}, options := {}) -> Dictionary:
	var item := {"kind": Filters.EFFECT, "enabled": true}
	Filters.initialize(item, title)
	item.properties.merge(properties, true)
	item.filter_options.merge(options, true)
	return item


func _shot(lights: Array, picture_effects: Array = [], picture_properties := {}) -> Dictionary:
	var camera := {"id": "camera1", "kind": Cuts.CAMERA_CONTROL, "layer": 1, "start": 0.0, "end": 2.0, "properties": {},
		"attached_effects": lights}
	var properties := {"x": 960.0, "y": 740.0, "scale": 1.0}
	properties.merge(picture_properties, true)
	var picture := {"id": "picture", "kind": "portrait", "layer": 2, "start": 0.0, "end": 2.0,
		"source": folder.path_join("gray.png"), "properties": properties, "attached_effects": picture_effects}
	return {"duration": 2.0, "layer_order": "free", "tracks": [camera, picture]}


# 影の確かめ：大きな灰色の絵（Z=0、段 3）の手前に白い四角（Z=-300、段 2）を置く。
func _shadow_shot(lights: Array) -> Dictionary:
	var shot := _shot(lights)
	shot.tracks[1].layer = 3
	shot.tracks.append({"id": "block", "kind": "portrait", "layer": 2, "start": 0.0, "end": 2.0,
		"source": folder.path_join("white.png"), "properties": {"x": 960.0, "y": 590.0, "z": -300.0, "scale": 1.0}})
	shot.tracks.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a.layer) < int(b.layer))
	return shot


func _item(lights: Array, picture_effects: Array = [], picture_properties := {}) -> Dictionary:
	var shot := _shot(lights, picture_effects, picture_properties)
	_check(Cuts.validate(shot).is_empty(), "作品の検証")
	var pose: Dictionary = Cuts.sample(shot, 0.5, false).portraits[0].pose
	for item: Dictionary in pose.get("object_effects", []):
		if item.get("filter_name") == Lights.PASS_TITLE:
			return item
	return {}


func _about(got: float, expected: float, label: String, tolerance := 0.01) -> void:
	_check(absf(got - expected) <= tolerance, "%s：%s（期待 %s）" % [label, got, expected])


func _values() -> void:
	# 光源が無ければ光を当てる段は足さない（今までどおり）。
	_check(_item([]).is_empty(), "光源が無ければ段を足さない")
	_check(_item([_effect("ライトブルーム(カメラ制御)")]).is_empty(), "ライトブルームだけでは段を足さない")
	# 平行光源だけ：環境光 50 が自動で付き、正面からの光 50 と合わせて元の明るさ。
	var item := _item([_effect("平行光源(カメラ制御)")])
	_check(not item.is_empty(), "光源があれば段を足す")
	_about(Lights.shade(item, CENTER).x, 1.0, "既定の平行光源で元の明るさ")
	_about(Lights.shade(_item([_effect("平行光源(カメラ制御)", {"effect_79_04": 100.0})]), CENTER).x, 1.5, "明るさ 100 で 1.5 倍")
	# 横から当てる（経度 90）と、正面を向いた面には当たらない。
	_about(Lights.shade(_item([_effect("平行光源(カメラ制御)", {"effect_79_02": 90.0})]), CENTER).x, 0.5, "真横からの光は当たらない")
	# 物を Y軸で 60 度回すと、正面からの光の当たり方が cos 60 になる。
	_about(Lights.shade(_item([_effect("平行光源(カメラ制御)")], [], {"rotation_y": 60.0}), CENTER).x, 0.75, "回した面は暗い")
	# 環境光だけ：その明るさだけになる。色も付く。
	_about(Lights.shade(_item([_effect("環境光(カメラ制御)")]), CENTER).x, 0.5, "環境光 50 だけで半分")
	var red := Lights.shade(_item([_effect("環境光(カメラ制御)", {"effect_82_01": 100.0}, {"色": "ff0000"})]), CENTER)
	_check(is_equal_approx(red.x, 1.0) and is_zero_approx(red.y) and is_zero_approx(red.z), "赤い環境光は赤だけ %s" % red)
	# スポット光源：目標点のまわり（範囲 15 度）だけ明るい。
	var spot := _item([_effect("スポット光源(カメラ制御)")])
	_about(Lights.shade(spot, CENTER).x, 1.0, "スポットの中は明るい")
	_about(Lights.shade(spot, EDGE).x, 0.5, "スポットの外は環境光だけ")
	# 点光源：減衰を上げると遠い所ほど暗い。
	var near_light := _item([_effect("点光源(カメラ制御)", {"effect_81_03": -200.0, "effect_81_06": 100.0})])
	_check(Lights.shade(near_light, CENTER).x > Lights.shade(near_light, EDGE).x + 0.05, "減衰で遠くが暗い")
	# 材質設定：光沢度を物の段に渡す。無ければ照り返しなし。
	_about(float(item.shine), -1.0, "材質設定が無ければ照り返しなし")
	_about(float(_item([_effect("平行光源(カメラ制御)")], [_effect("材質設定(カメラ制御)")]).shine), 0.7, "光沢度 70")
	# 光源は 10 個まで。
	var many := []
	for i in 12:
		many.append(_effect("点光源(カメラ制御)"))
	_check((_item(many).lighting.lights as Array).size() == Lights.MAX_LIGHTS, "光源は 10 個まで")
	# 無効の光源は数えない。
	var off := _effect("平行光源(カメラ制御)")
	off.enabled = false
	_check(_item([off]).is_empty(), "無効の光源は掛からない")


func _pixels(label: String) -> void:
	_show(_shot([]))
	var got: Array = await _read([CENTER, OUTSIDE])
	_level(got[0], GRAY, "%s：光源なしは元のまま" % label)
	var background: Color = got[1]
	_show(_shot([_effect("平行光源(カメラ制御)")]))
	got = await _read([CENTER, EDGE])
	_level(got[0], GRAY, "%s：既定の平行光源は元の明るさ（中）" % label)
	_level(got[1], GRAY, "%s：既定の平行光源は元の明るさ（端）" % label)
	_show(_shot([_effect("平行光源(カメラ制御)", {"effect_79_04": 100.0})]))
	got = await _read([CENTER])
	_level(got[0], GRAY * 1.5, "%s：明るさ 100 で明るい" % label)
	_show(_shot([_effect("環境光(カメラ制御)")]))
	got = await _read([CENTER])
	_level(got[0], GRAY * 0.5, "%s：環境光 50 だけで暗い" % label)
	_show(_shot([_effect("環境光(カメラ制御)", {"effect_82_01": 100.0}, {"色": "ff0000"})]))
	got = await _read([CENTER])
	_check(absi(got[0].r8 - roundi(GRAY * 255.0)) <= TOLERANCE and got[0].g8 <= TOLERANCE and got[0].b8 <= TOLERANCE,
		"%s：赤い環境光で赤だけ残る %s" % [label, got[0]])
	_show(_shot([_effect("スポット光源(カメラ制御)")]))
	got = await _read([CENTER, EDGE])
	_level(got[0], GRAY, "%s：スポットの中は明るい" % label)
	_level(got[1], GRAY * 0.5, "%s：スポットの外は暗い" % label)
	_show(_shot([_effect("平行光源(カメラ制御)")], [], {"rotation_y": 60.0}))
	got = await _read([CENTER])
	_level(got[0], GRAY * 0.75, "%s：回した面は暗い" % label)
	# 材質設定：カメラの所の点光源の照り返しで、真ん中が明るくなる。
	var lamp := _effect("点光源(カメラ制御)")
	_show(_shot([lamp], [_effect("材質設定(カメラ制御)")]))
	got = await _read([CENTER, EDGE])
	_check(got[0].r8 > roundi(GRAY * 255.0) + 10, "%s：照り返しで真ん中が明るい %s" % [label, got[0]])
	_check(got[1].r8 < got[0].r8, "%s：照り返しは真ん中だけ %s" % [label, got[1]])
	# ライトブルーム：明るすぎた分が物の外へにじむ。ブルームが無ければにじまない。
	var strong := _effect("平行光源(カメラ制御)", {"effect_79_04": 200.0})
	_show(_shot([strong]))
	got = await _read([OUTSIDE])
	_check(absi(got[0].r8 - background.r8) <= TOLERANCE, "%s：ブルームが無ければにじまない %s" % [label, got[0]])
	_show(_shot([strong, _effect("ライトブルーム(カメラ制御)")]))
	got = await _read([OUTSIDE])
	_check(got[0].r8 > background.r8 + 8, "%s：ブルームで物の外が明るい %s" % [label, got[0]])
	# 影：斜め（経度 30）から当てると、手前の四角の影が奥の絵の左へずれて落ちる（中心は x≒787）。
	var slanted := _effect("平行光源(カメラ制御)", {"effect_79_02": 30.0})
	var lit_level := GRAY * (0.5 + 0.5 * cos(deg_to_rad(30.0)))
	_show(_shadow_shot([slanted]))
	got = await _read([Vector2(787, 540), Vector2(1200, 540), Vector2(700, 540)])
	_level(got[0], GRAY * 0.5, "%s：四角の影は環境光だけ" % label)
	_level(got[1], lit_level, "%s：影の外は光が当たる" % label)
	_level(got[2], lit_level, "%s：影の左の外も光が当たる" % label)
	# 影を付けるを切ると影は落ちない。
	_show(_shadow_shot([_effect("平行光源(カメラ制御)", {"effect_79_02": 30.0}, {"影を付ける": false})]))
	got = await _read([Vector2(787, 540)])
	_level(got[0], lit_level, "%s：影を付けないなら影は落ちない" % label)
	# 点光源は影を付けない。
	_show(_shadow_shot([_effect("点光源(カメラ制御)", {"effect_81_01": 600.0})]))
	var spread: Array = await _read([Vector2(787, 540), Vector2(700, 540)])
	_check(absi(spread[0].r8 - spread[1].r8) <= 6, "%s：点光源は影を付けない %s" % [label, spread])


func _level(got: Color, expected: float, label: String) -> void:
	var value := roundi(clampf(expected, 0.0, 1.0) * 255.0)
	_check(absi(got.r8 - value) <= TOLERANCE and absi(got.g8 - value) <= TOLERANCE and absi(got.b8 - value) <= TOLERANCE,
		"%s %s（期待 %d）" % [label, got, value])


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
