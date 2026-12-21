# #683・#1652：カットエディターの「モデルファイル」に MMD のモデル（PMX/PMD）と動き（VMD）を置き、
# カメラ制御の下で 3D として正しく映るかを確かめる。試験のモデルは自作の箱人形（tools/mmd/make_test_models.py）。
#  - 保存の検査（.obj・PMX/PMD・VMD・物理）
#  - 採時：足元の位置・カメラの値（カメラの効果も）・2D の変形を掛けないこと
#  - Godot のカメラの写し方がカメラ制御の透視の式と同じ点に写すこと
#  - 描画（xvfb-run のときだけ）：標準のカメラ・カメラの移動・遠ざける・傾き・横から・後ろ・2D の物との奥行きの順・VMD
#  - 設定欄：動き（VMD）と物理を変えて、取り消し・やり直し
# 画面ありで動かす：xvfb-run -a -s "-screen 0 1920x1080x24" godot --path . --script res://tests/cutscene_mmd_object.gd
extends SceneTree

const Canvas := preload("res://scripts/strategy/cutscene_canvas.gd")
const Cuts := preload("res://scripts/strategy/cutscene_sample.gd")
const Lens := preload("res://scripts/strategy/cutscene_camera_control.gd")
const Place := preload("res://scripts/strategy/cutscene_mmd_place.gd")
const Renderer := preload("res://scripts/strategy/cutscene_mmd_object.gd")
const Board := preload("res://scripts/strategy/cutscene_editor.gd")
const PMX := "res://tests/data/mmd/box_doll.pmx"
const PMD := "res://tests/data/mmd/box_doll.pmd"
const HAIR := "res://tests/data/mmd/box_doll_hair.pmx"
const VMD := "res://tests/data/mmd/box_doll_motion.vmd"
const STAGE := Vector2i(1920, 1080)
const BACKDROP := Color("#10171f")

var passed := 0
var failed := 0
var _viewport: SubViewport
var _canvas: Canvas
var _drawn := false


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		print("NG ", label)


func _run() -> void:
	_drawn = DisplayServer.get_name() != "headless"
	_viewport = SubViewport.new()
	_viewport.size = STAGE
	_viewport.disable_3d = true
	_viewport.transparent_bg = false
	_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(_viewport)
	_canvas = Canvas.new()
	_canvas.size = STAGE
	_viewport.add_child(_canvas)
	_validate()
	_sampling()
	_placement()
	await _projection()
	if _drawn:
		await _drawing()
		await _depth_order()
		await _motion()
	else:
		print("画面なしのため、描画の試験は飛ばします")
	await _editor()
	print("MMDのモデル（カット）　成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed > 0))


func _model(id: String, layer: int, properties: Dictionary, model := {}) -> Dictionary:
	var settings := {"file": PMX, "adjust": false}
	settings.merge(model, true)
	var props := {"x": 960.0, "y": 800.0, "scale": 1.0}
	props.merge(properties, true)
	return {"id": id, "kind": Cuts.FRAME_CLIP, "layer": layer, "start": 0.0, "end": 4.0, "properties": props,
		"model_object": settings}


func _camera(layer: int, properties: Dictionary, extra := {}) -> Dictionary:
	var track := {"id": "camera%d" % layer, "kind": Cuts.CAMERA_CONTROL, "layer": layer, "start": 0.0, "end": 4.0,
		"properties": properties}
	track.merge(extra, true)
	return track


func _shot(tracks: Array) -> Dictionary:
	return {"duration": 4.0, "layer_order": "free", "tracks": tracks}


func _model_frame(pose: Dictionary, id := "doll") -> Dictionary:
	for frame: Dictionary in pose.get("portraits", []):
		if frame.id == id:
			return frame
	return {}


func _close(a: Vector2, b: Vector2, tolerance := 0.05) -> bool:
	return a.distance_to(b) <= tolerance


# 保存の検査。
func _validate() -> void:
	_check(Place.validate_settings({"file": "", "adjust": false}).is_empty(), "未指定は通る")
	_check(Place.validate_settings({"file": "C:/a/b.obj", "adjust": true}).is_empty(), ".obj は今までどおり通る")
	_check(Place.validate_settings({"file": "C:/a/b.PMX", "adjust": false}).is_empty()
		and Place.validate_settings({"file": "C:/a/b.pmd", "adjust": false}).is_empty(), "PMX・PMD は通る（大文字も）")
	_check(not Place.validate_settings({"file": "C:/a/b.png", "adjust": false}).is_empty(), "画像はモデルにできない")
	_check(Place.validate_settings({"file": "a.pmx", "adjust": false, "motion": "m.vmd", "physics": false}).is_empty(), "動き（VMD）と物理")
	_check(not Place.validate_settings({"file": "a.pmx", "adjust": false, "motion": "m.vpd"}).is_empty(), "動きは VMD だけ")
	_check(not Place.validate_settings({"file": "a.pmx", "adjust": false, "physics": 1}).is_empty(), "物理は真偽値")
	var shot := _shot([_model("doll", 2, {}, {"motion": VMD, "physics": false})])
	_check(Cuts.validate(shot).is_empty(), "PMX＋VMD の帯を保存できる")
	shot.tracks[0].model_object.motion = "x.wav"
	_check(not Cuts.validate(shot).is_empty(), "動きの拡張子が違うと保存できない")
	_check(Place.handles(_model("a", 1, {})) and not Place.handles(_model("a", 1, {}, {"file": "a.obj"})), "MMD として描くのは PMX/PMD だけ")


# 採時：足元の位置・カメラの値・2D の変形を掛けない。
func _sampling() -> void:
	var pose := Cuts.sample(_shot([_model("doll", 2, {"rotation": 30.0, "scale": 2.0})]), 0.5)
	var frame := _model_frame(pose)
	_check(frame.has("model") and frame.model.file == PMX, "モデルの物は frame.model を持つ")
	if not frame.has("model"):
		return
	_check(_close(Vector2(frame.pose.x, frame.pose.y), Vector2(960, 800)), "標準のカメラ：Z=0 の足元は置いた点")
	_check(float(frame.pose.scale) == 1.0 and float(frame.pose.rotation) == 0.0 and not frame.pose.has("draw_transform"),
		"モデルの絵には 2D の回転・拡大・行列を掛けない")
	var standard := Place.standard_camera()
	_check(frame.model.camera.eye == standard.eye and is_equal_approx(frame.model.camera.focal, 1024.0), "カメラ制御が無いときは標準のカメラ")
	_check(is_equal_approx(frame.model.time, 0.5) and frame.model.physics and frame.model.motion.is_empty(), "時刻・物理（既定は入り）・動きなし")
	var place: Transform3D = frame.model.placement
	_check(place.origin.is_equal_approx(Vector3(0, 260, 0)) and is_equal_approx(place.basis.get_scale().x, 2.0), "置き方：足元と拡大率を 3D で持つ")
	# カメラ制御：右へ 200px 動かすと足元は左へ 200px。2倍遠いと中央へ半分寄る。
	pose = Cuts.sample(_shot([_camera(1, {"x": 200.0, "target_x": 200.0}), _model("doll", 2, {})]), 0.5)
	frame = _model_frame(pose)
	_check(_close(Vector2(frame.pose.x, frame.pose.y), Vector2(760, 800)), "カメラを右へ動かすと足元は左へ")
	pose = Cuts.sample(_shot([_camera(1, {"z": -2048.0}), _model("doll", 2, {})]), 0.5)
	frame = _model_frame(pose)
	_check(_close(Vector2(frame.pose.x, frame.pose.y), Vector2(960, 670)), "2倍遠いと足元は中央へ半分寄る")
	_check(is_equal_approx(frame.model.camera.eye.z, -2048.0), "カメラの位置をそのまま渡す")
	# カメラの効果（目標中心回転）を掛けた後のカメラを渡す。
	var turning := {"kind": "effect", "enabled": true, "filter_name": "目標中心回転", "properties": {"effect_97_01": 90.0}}
	var shot := _shot([_camera(1, {}, {"attached_effects": [turning]}), _model("doll", 2, {})])
	frame = _model_frame(Cuts.sample(shot, 0.5))
	var expected := Lens.state(Lens.DEFAULTS, Vector3.ZERO, shot.tracks[0], 0.5)
	_check(frame.model.camera.eye.is_equal_approx(expected.eye) and frame.model.camera.forward.is_equal_approx(expected.forward)
		and absf(frame.model.camera.eye.z) < 1.0, "カメラの効果（目標中心回転）を掛けたカメラで描く")
	# 対象レイヤーの外の物は標準のカメラ。
	pose = Cuts.sample(_shot([_camera(1, {"x": 200.0, "target_x": 200.0, "layers": 1.0}), _model("other", 2, {}), _model("doll", 3, {})]), 0.5)
	frame = _model_frame(pose)
	_check(_close(Vector2(frame.pose.x, frame.pose.y), Vector2(960, 800)), "対象レイヤーの外は標準のカメラ")
	# .obj は今までどおり描かない（frame を作らない）。
	pose = Cuts.sample(_shot([_model("doll", 2, {}, {"file": "C:/a/b.obj"})]), 0.5)
	_check(_model_frame(pose).is_empty(), ".obj の物は描かない（今までどおり）")
	# カメラ制御の光源の 2D の段は外す（3D の光で当てる）。
	var light := {"kind": "effect", "enabled": true, "filter_name": "平行光源(カメラ制御)", "properties": {}}
	frame = _model_frame(Cuts.sample(_shot([_camera(1, {}, {"attached_effects": [light]}), _model("doll", 2, {})]), 0.5))
	var effects: Array = frame.pose.get("object_effects", [])
	_check(not effects.any(func(item: Variant) -> bool: return item is Dictionary and item.get("filter_name") == "光源(カメラ制御)")
		and not frame.model.camera.lighting.is_empty(), "カメラ制御の光源は 3D の光として渡す")


# 置き方の回転の向きは 2D の標準描画と同じ。
func _placement() -> void:
	var turned := Place.placement({"x": 960.0, "y": 540.0, "rotation_y": 90.0})
	_check((turned.basis * Vector3(1, 0, 0)).is_equal_approx(Vector3(0, 0, -1)), "Y軸回転 90°：右が手前へ")
	turned = Place.placement({"x": 960.0, "y": 540.0, "rotation": 90.0})
	_check((turned.basis * Vector3(1, 0, 0)).is_equal_approx(Vector3(0, 1, 0)), "Z軸回転 90°：右が下へ（画面で右回り）")
	turned = Place.placement({"x": 960.0, "y": 540.0, "rotation_x": 90.0})
	_check((turned.basis * Vector3(0, 1, 0)).is_equal_approx(Vector3(0, 0, 1)), "X軸回転 90°：下が奥へ")
	# 2D の標準描画の行列と、同じ点に写る（Z=0 の面の点）。
	var pose := {"x": 900.0, "y": 600.0, "rotation": 25.0, "rotation_x": 20.0, "rotation_y": -30.0, "scale": 1.5,
		"center_x": 10.0, "center_y": -20.0, "aspect": 20.0}
	var flat := Cuts.standard_matrix(Vector2(900, 600), pose)
	var place := Place.placement(pose)
	var ok := true
	for local in [Vector2(0, 0), Vector2(50, -80), Vector2(-120, 30)]:
		var world: Vector3 = place * Vector3(local.x, local.y, 0.0)
		var projected: Vector2 = Vector2(world.x, world.y) + Vector2(STAGE) * 0.5
		var drawn: Vector2 = flat * local
		ok = ok and projected.distance_to(drawn) < 0.01
	_check(ok, "回転・中心・縦横比・拡大率は 2D の標準描画と同じ向き（正面から見た平行投影で比べる）")


# Godot のカメラの写し方が、カメラ制御の透視の式（Lens.project）と同じ点に写す。
func _projection() -> void:
	var view := SubViewport.new()
	view.size = STAGE
	view.own_world_3d = true
	root.add_child(view)
	var camera := Camera3D.new()
	camera.keep_aspect = Camera3D.KEEP_HEIGHT
	view.add_child(camera)
	camera.current = true
	var settings := [
		{}, {"x": 200.0, "target_x": 200.0}, {"z": -2048.0}, {"x": 1024.0, "z": 0.0}, {"tilt": 30.0},
		{"fov": 30.0, "y": -300.0}, {"x": 400.0, "y": -500.0, "z": -600.0, "target_y": 100.0, "tilt": -15.0, "fov": 80.0},
		{"z": 1024.0}]
	var points := [Vector3(0, 0, 0), Vector3(120, -200, 50), Vector3(-300, 150, 400), Vector3(50, 260, -100)]
	var worst := 0.0
	for values: Dictionary in settings:
		var props := Lens.DEFAULTS.duplicate()
		props.merge(values, true)
		var state := Lens.state(props, Vector3(float(props.target_x), float(props.target_y), float(props.target_z)))
		camera.transform = Place.camera_transform(state)
		camera.fov = Place.vertical_fov(float(state.focal))
		for point: Vector3 in points:
			var seen := Lens.project(state, point)
			if not seen.visible:
				continue
			var godot := Place.to_godot(point)
			_check(not camera.is_position_behind(godot), "見える点は Godot のカメラでも前にある")
			worst = maxf(worst, camera.unproject_position(godot).distance_to(seen.point))
	_check(worst < 0.05, "Godot のカメラとカメラ制御の式で同じ点に写る（最大のずれ %.4f px）" % worst)
	view.queue_free()
	await process_frame


# 描いた絵の、背景色でない画素の範囲。
func _bounds(image: Image) -> Rect2i:
	var found := Rect2i()
	var first := true
	for y in range(0, image.get_height(), 2):
		for x in range(0, image.get_width(), 2):
			var pixel := image.get_pixel(x, y)
			if absf(pixel.r - BACKDROP.r) + absf(pixel.g - BACKDROP.g) + absf(pixel.b - BACKDROP.b) < 0.08:
				continue
			if first:
				found = Rect2i(x, y, 1, 1)
				first = false
			else:
				found = found.expand(Vector2i(x, y))
	return found


# 行 y の、背景色でない画素の左端から右端までの幅。
func _row_width(image: Image, y: int) -> int:
	var left := -1
	var right := -1
	for x in image.get_width():
		var pixel := image.get_pixel(x, y)
		if absf(pixel.r - BACKDROP.r) + absf(pixel.g - BACKDROP.g) + absf(pixel.b - BACKDROP.b) >= 0.08:
			if left < 0:
				left = x
			right = x
	return 0 if left < 0 else right - left + 1


func _show(shot: Dictionary, at: float, textures := {}) -> Image:
	_canvas.present(shot)
	for name: String in textures:
		_canvas._textures[name] = textures[name]
	_canvas.seek(at)
	for i in 4:
		await process_frame
		await RenderingServer.frame_post_draw
	return _viewport.get_texture().get_image()


# 描く：標準のカメラ・カメラ制御の移動・遠ざける・傾き・横・後ろ。
func _drawing() -> void:
	var image := await _show(_shot([_model("doll", 2, {})]), 0.5)
	var base := _bounds(image)
	_check(base.has_area() and absf(base.get_center().x - 960) <= 8 and absf(base.end.y - 800) <= 8
		and base.size.y > 250 and base.size.y < 450, "標準のカメラ：足元を置いた点に、立って描く（%s）" % base)
	var renderer: Node = _canvas._mmd_renderer
	_check(renderer != null and renderer.model_node("doll") != null and renderer.problem(PMX).is_empty(), "モデルを読み込んで 3D の物を作る")
	# カメラ制御（既定の値）でも同じ絵。
	var same := _bounds(await _show(_shot([_camera(1, {}), _model("doll", 2, {})]), 0.5))
	_check(same == base, "カメラ制御の既定の値は標準のカメラと同じ（%s）" % same)
	var moved := _bounds(await _show(_shot([_camera(1, {"x": 200.0, "target_x": 200.0}), _model("doll", 2, {})]), 0.5))
	_check(absi(moved.position.x - (base.position.x - 200)) <= 3 and absi(moved.end.y - base.end.y) <= 3, "カメラを右へ動かすと左へずれる（%s）" % moved)
	var far := _bounds(await _show(_shot([_camera(1, {"z": -2048.0}), _model("doll", 2, {})]), 0.5))
	_check(absf(float(far.size.y) / base.size.y - 0.5) < 0.06 and absi(far.end.y - 670) <= 6, "2倍遠いと半分の大きさで中央へ寄る（%s）" % far)
	var tilted := _bounds(await _show(_shot([_camera(1, {"tilt": 90.0}), _model("doll", 2, {"y": 540.0})]), 0.5))
	var upright_image := await _show(_shot([_model("doll", 2, {"y": 540.0})]), 0.5)
	var upright := _bounds(upright_image)
	_check(absf(float(tilted.size.x) - upright.size.y) <= 8 and absf(float(tilted.size.y) - upright.size.x) <= 8, "傾き 90°で横に倒れて見える（%s）" % tilted)
	var narrow_image := await _show(_shot([_camera(1, {"fov": 30.0}), _model("doll", 2, {"y": 540.0})]), 0.5)
	var narrow := _bounds(narrow_image)
	# 視野角 30° の焦点距離は 1024px の約 1.97 倍。画面の中央を中心に拡大して写る（上ははみ出すので足元の行の幅で比べる）。
	var zoom := Lens.focal(30.0) / 1024.0
	var near_feet := _row_width(upright_image, roundi(540.0 - 20.0 / zoom))
	var zoomed := _row_width(narrow_image, 520)
	_check(near_feet > 0 and absf(float(zoomed) / near_feet - zoom) < 0.15 and narrow.position.y == 0 and absi(narrow.end.y - 540) <= 8,
		"視野角を狭めると中央を中心に大きく写る（幅 %d → %d）" % [near_feet, zoomed])
	# 真横から見る：正面の幅と違う幅で、足元は同じ点。
	var side := _bounds(await _show(_shot([_camera(1, {"x": 1024.0, "z": 0.0}), _model("doll", 2, {"y": 540.0})]), 0.5))
	_check(side.has_area() and absi(side.size.x - upright.size.x) > 10 and absf(side.get_center().x - 960) <= 12, "真横から見ると奥行きの幅で写る（%s）" % side)
	# Y軸回転 90° の物を正面から見るのは、真横から見るのと同じ形。
	var turned := _bounds(await _show(_shot([_model("doll", 2, {"y": 540.0, "rotation_y": -90.0})]), 0.5))
	_check(absi(turned.size.x - side.size.x) <= 6 and absi(turned.size.y - side.size.y) <= 6, "Y軸回転 90° は横から見た形（%s）" % turned)
	# カメラの後ろに置いた物は描かない。
	var behind := await _show(_shot([_model("doll", 2, {"z": -1500.0})]), 0.5)
	_check(not _bounds(behind).has_area(), "カメラの後ろの物は描かない")
	# 透明度。
	image = await _show(_shot([_model("doll", 2, {"opacity": 0.0})]), 0.5)
	_check(not _bounds(image).has_area(), "透明度 0 は描かない")


func _square(width: int, height: int, color: Color) -> Texture2D:
	var image := Image.create_empty(width, height, false, Image.FORMAT_RGBA8)
	image.fill(color)
	return ImageTexture.create_from_image(image)


# カメラ制御の対象では、2D の物とモデルを奥行きの順に描く（遠い物が奥）。
func _depth_order() -> void:
	var textures := {"red.png": _square(400, 400, Color.RED)}
	var red := {"id": "red", "kind": "portrait", "layer": 3, "source": "red.png", "start": 0.0, "end": 4.0,
		"properties": {"x": 960.0, "y": 700.0, "scale": 1.0}}
	# 400×400 の赤い板は X・Y が絵の中央なので、x 760〜1160、y 500〜900 に出る。
	var square := Rect2i(762, 502, 396, 396)
	for z in [-200.0, 300.0]:
		# モデルだけの絵で、赤い板と重なる所の画素を集める。
		var alone := await _show(_shot([_camera(1, {}), _model("doll", 2, {"y": 800.0, "z": z})]), 0.5)
		var spots: Array[Vector2i] = []
		for y in range(square.position.y, square.end.y, 6):
			for x in range(square.position.x, square.end.x, 6):
				var pixel := alone.get_pixel(x, y)
				if absf(pixel.r - BACKDROP.r) + absf(pixel.g - BACKDROP.g) + absf(pixel.b - BACKDROP.b) > 0.15:
					spots.append(Vector2i(x, y))
		var image := await _show(_shot([_camera(1, {}), _model("doll", 2, {"y": 800.0, "z": z}), red]), 0.5, textures)
		var reds := 0
		for spot in spots:
			var pixel := image.get_pixelv(spot)
			if pixel.r > 0.9 and pixel.g < 0.1 and pixel.b < 0.1:
				reds += 1
		if z < 0.0:
			_check(spots.size() > 50 and reds < spots.size() / 20, "モデルが手前なら赤い板の上に描く（%d / %d）" % [reds, spots.size()])
		else:
			_check(spots.size() > 50 and reds > spots.size() * 19 / 20, "モデルが奥なら赤い板に隠れる（%d / %d）" % [reds, spots.size()])


# VMD の動き：時刻で姿勢が変わる。物理つきのモデルも描ける。
func _motion() -> void:
	var still := await _show(_shot([_model("doll", 2, {"y": 700.0}, {"motion": VMD})]), 0.0)
	var later := await _show(_shot([_model("doll", 2, {"y": 700.0}, {"motion": VMD})]), 1.0)
	var renderer: Node = _canvas._mmd_renderer
	_check(renderer.problem(VMD).is_empty(), "VMD を読める")
	_check(_difference(still, later) > 100, "時刻で姿勢が変わる")
	var again := await _show(_shot([_model("doll", 2, {"y": 700.0}, {"motion": VMD})]), 0.0)
	_check(_difference(still, again) < 20, "時刻を戻すと同じ姿勢")
	var hair := await _show(_shot([_model("doll", 2, {"y": 700.0}, {"file": HAIR, "motion": VMD})]), 0.5)
	_check(_bounds(hair).has_area() and renderer.problem(HAIR).is_empty(), "物理つきのモデル（髪）を描ける")
	var pmd := await _show(_shot([_model("doll", 2, {"y": 700.0}, {"file": PMD, "physics": false})]), 0.5)
	_check(_bounds(pmd).has_area(), "PMD も描ける")
	var missing := await _show(_shot([_model("doll", 2, {}, {"file": "res://tests/data/mmd/無い.pmx"})]), 0.5)
	_check(not _bounds(missing).has_area() and not renderer.problem("res://tests/data/mmd/無い.pmx").is_empty(), "無いファイルは描かず理由を残す")


func _difference(a: Image, b: Image) -> int:
	var count := 0
	for y in range(0, a.get_height(), 4):
		for x in range(0, a.get_width(), 4):
			var p := a.get_pixel(x, y)
			var q := b.get_pixel(x, y)
			if absf(p.r - q.r) + absf(p.g - q.g) + absf(p.b - q.b) > 0.1:
				count += 1
	return count


func _settle() -> void:
	for i in 3:
		await process_frame


# 設定欄：MMD のときだけ動き・物理の欄。変えて、取り消し・やり直し。
func _editor() -> void:
	root.size = STAGE
	var board := Board.new()
	root.add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	board.edit_shot(_shot([_model("doll", 2, {})]))
	await _settle()
	board.select_track(0)
	await _settle()
	var physics := board._fields.find_child("StoryModelPhysics", true, false) as BaseButton
	var motion := board._fields.find_child("StoryModelMotion", true, false) as Button
	_check(physics != null and motion != null and physics.button_pressed and motion.text == "動き（VMD）", "MMD のときは動きと物理の欄（物理は既定で入り）")
	if physics == null or motion == null:
		board.free()
		return
	var start := board.shot.duplicate(true)
	physics.button_pressed = false
	await _settle()
	_check(board._current().model_object == {"file": PMX, "adjust": false, "physics": false}, "物理を切ると physics: false を保存")
	_check(board.undo_edit() and board.shot == start, "物理の変更を取り消す")
	preload("res://scripts/strategy/cutscene_model_object.gd")._motion_selected(VMD, board, board._current(), motion, FileDialog.new())
	await _settle()
	_check(board._current().model_object.get("motion") == VMD and Cuts.validate(board.shot).is_empty(), "動き（VMD）を選ぶ")
	var clear := board._fields.find_child("StoryModelMotionClear", true, false) as Button
	_check(clear != null, "動きを外す釦")
	if clear != null:
		clear.pressed.emit()
		await _settle()
		_check(not board._current().model_object.has("motion"), "動きを外す")
		_check(board.undo_edit() and board._current().model_object.get("motion") == VMD, "外したのを取り消す")
	# .obj のときは MMD の欄を出さない。
	board.edit_shot(_shot([_model("doll", 2, {}, {"file": "C:/a/b.obj"})]))
	await _settle()
	board.select_track(0)
	await _settle()
	_check(board._fields.find_child("StoryModelPhysics", true, false) == null, ".obj には動きと物理の欄が無い")
	board.free()
