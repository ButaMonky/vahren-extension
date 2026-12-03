# 通常戦闘の画面で、九点の固定・変形・向きと地形の奥行き判定を確かめる。
extends SceneTree

const Data := preload("res://scripts/data_loader.gd")
const Rig := preload("res://scripts/motion_rig.gd")
const NEAR_SIZE := Vector2i(33, 21)
const FAR_SIZE := Vector2i(25, 19)
const NEAR := [Color("#e74a92"), Color("#5654e4"), Color("#47a6ef"), Color("#f4ae42")]
const FAR := [Color("#f69a59"), Color("#d754cf"), Color("#ea6b67"), Color("#aa80f0")]
const CENTER_INK := Color("#fff495")
const RIGID_INK := Color("#30b48f")
const ART_TOP := -32.0
const CENTER_TRAVEL := 9.0
const PRESET := [
	[Vector2(6.5, 11.5), Vector2.RIGHT], [Vector2(15.5, 11.5), Vector2.LEFT],
	[Vector2(6.5, 19.5), Vector2.DOWN], [Vector2(15.5, 19.5), Vector2.UP],
]

var _passed := 0
var _failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if DisplayServer.get_name() == "headless":
		print("NG: 描画できる画面が必要です")
		quit(1)
		return
	root.mode = Window.MODE_WINDOWED
	root.borderless = true
	root.size = Vector2i(1920, 1080)
	var folder := "user://battle-mesh-pins-%d/" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(folder)
	var path := folder + "rig.json"
	if not _check(_write_fixture(folder) and Rig.save_file(path, _motion()) == OK, "試験用の奇数サイズのPNGと九点の動きを保存する"):
		_finish(folder)
		return
	var stage := _stage(folder, path)
	var bridge := root.get_node("Bridge")
	bridge.battle_request = {"stage": stage}
	var game = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(game)
	bridge.battle_request.clear()
	game.paused = true
	game.set_process(false)
	var sim = game.sim
	if not _check(sim != null and sim.n == 4, "通常の戦闘画面に四人を配置する"):
		game.queue_free()
		await process_frame
		_finish(folder)
		return
	var kind: int = sim.utype[0]
	_check(sim.motion_rigs.get(kind, {}).get("path") == path
		and sim.motion_rigs[kind].data.parts[0].mesh[4].bone == "pull", "通常戦闘が保存した九点のデータを読む")
	var view = game.view
	var feet := PackedVector2Array()
	for i in sim.n:
		feet.append(view.foot_of(i))
	_prepare_view(game, (feet[0] + feet[1] + feet[2] + feet[3]) / 4.0, 4.0)
	await process_frame
	var rest: Image = await _frame(view, 0.0)
	var eased: Image = await _frame(view, 0.5)
	var bent: Image = await _frame(view, 0.5)
	var facing_ok := true
	var colors_ok := true
	var fixed_ok := true
	var bend_ok := true
	var center_ok := true
	var seam_ok := true
	for i in sim.n:
		var direction: Vector2 = PRESET[i][1]
		var far := direction.x + direction.y < 0.0
		var sign_x := -1.0 if direction.x < direction.y else 1.0
		var size := FAR_SIZE if far else NEAR_SIZE
		var colors := FAR if far else NEAR
		var probes := [Vector2(5, 4), Vector2(size.x - 4, 4), Vector2(3, size.y - 3), Vector2(size.x - 4, size.y - 3)]
		facing_ok = facing_ok and Vector2(sim.facing[i]).is_equal_approx(direction)
		for q in probes.size():
			var before := _at(rest, view, _world(feet[i], probes[q], sign_x))
			colors_ok = colors_ok and _is_color(before, colors[q])
		for probe: Vector2 in [Vector2(2, 4), Vector2(2, size.y - 4)]:
			var point := _world(feet[i], probe, sign_x)
			var original := _at(rest, view, point)
			fixed_ok = fixed_ok and _is_color(original, _at(bent, view, point))
		var changing := _world(feet[i], Vector2(size.x * 0.5 + 4.0, size.y * 0.5 - 2.0), sign_x)
		bend_ok = bend_ok and _is_color(_at(rest, view, changing), colors[1]) \
			and _is_color(_at(eased, view, changing), colors[1]) and _is_color(_at(bent, view, changing), colors[0])
		var center := Vector2(size) * 0.5
		center_ok = center_ok and _probe_center(rest, view, _world(feet[i], center, sign_x))
		center.x += CENTER_TRAVEL
		center_ok = center_ok and _probe_center(bent, view, _world(feet[i], center, sign_x))
		# 中の画素をすべて調べ、四つの区画と区画内の対角線のすき間を見つける。
		seam_ok = _interior_is_painted(bent, view, feet[i], size, sign_x, colors) and seam_ok
	_check(facing_ok and colors_ok, "手前・奥の別サイズの絵を、それぞれ左右に反転しても四区画の色を保つ")
	_check(fixed_ok, "中央を動かしても根元に固定した左端の上・下は元の画素を保つ")
	_check(bend_ok, "右上だった場所の色はイージングの中間では変わらず、終点で左上に変わる")
	_check(center_ok and seam_ok, "奇数サイズの中央画素を保ち、区画の境目に地面が見えるすき間がない")
	var badge := feet[0] + Vector2(7, -15)
	_check(_is_color(_at(bent, view, badge), RIGID_INK), "同じユニットの硬い絵は指定した順で布の上に重なる")

	await _check_depth(view, bent, feet[0], badge)
	await _check_reused_atlas(game, view, feet[0])
	var capture := OS.get_environment("VAHREN_BATTLE_MESH_CAPTURE")
	if not capture.is_empty():
		_check(bent.save_png(capture) == OK, "四方向の布の変形を画面写真に保存する")
	game.queue_free()
	await process_frame
	if "--measure" in OS.get_cmdline_user_args():
		await _measure(folder, path, bridge)
	_finish(folder)


# 実際の地形と同じ深度値を布と飾りの一部に置き、影絵と遮蔽されない場所を比べる。
func _check_depth(view, bent: Image, foot: Vector2, badge: Vector2) -> void:
	var cloth := _world(foot, Vector2(22, 7), 1.0)
	var free := _world(foot, Vector2(3, 4), 1.0)
	var material := view._sprites.material as ShaderMaterial
	var original := material.get_shader_parameter("depth_tex") as Texture2D
	var depth := Image.create_empty(original.get_width(), original.get_height(), false, Image.FORMAT_RGBA8)
	depth.fill(Color(0, 0, 0, 0))
	for point in [cloth, badge]:
		depth.fill_rect(Rect2i(Vector2i(point.floor()) - Vector2i(2, 2), Vector2i(5, 5)), Color(1, 0, 1, 1))
	material.set_shader_parameter("depth_tex", ImageTexture.create_from_image(depth))
	var shaded: Image = await _frame(view, 0.0)
	view._sprites.hide()
	var background: Image = await _frame(view, 0.0)
	view._sprites.show()
	material.set_shader_parameter("depth_tex", original)
	var obscured_cloth := _at(shaded, view, cloth)
	var obscured_badge := _at(shaded, view, badge)
	var depth_ok := not _is_color(obscured_cloth, _at(bent, view, cloth)) \
		and not _is_color(obscured_badge, _at(bent, view, badge)) \
		and not _is_color(obscured_cloth, _at(background, view, cloth)) \
		and not _is_color(obscured_badge, _at(background, view, badge)) \
		and _is_color(_at(shaded, view, free), _at(bent, view, free))
	if not depth_ok:
		print("深度試験の画素 布=%s→%s（背景=%s）、飾り=%s→%s（背景=%s）、自由=%s→%s" %
			[_at(bent, view, cloth), obscured_cloth, _at(background, view, cloth), _at(bent, view, badge), obscured_badge,
			_at(background, view, badge), _at(bent, view, free), _at(shaded, view, free)])
	_check(depth_ok,
		"地形の深度に隠れた布と飾りだけを影絵にし、布の別の区画には影響しない")


# 既存のアトラスを引き継いだ画面でも、分割番号に対応する絵が描ける。
func _check_reused_atlas(game: Node, previous, foot: Vector2) -> void:
	var replacement = previous.get_script().new()
	replacement.inherit_batch_assets(previous)
	game.add_child(replacement)
	previous.hide()
	replacement.setup(game.sim, game.tileset)
	replacement.cull_rect = previous.cull_rect
	var frame: Image = await _frame(replacement, 1.0)
	var point := _world(foot, Vector2(20.5, NEAR_SIZE.y * 0.5 - 2.0), 1.0)
	_check(replacement.batcher == previous.batcher and _is_color(_at(frame, replacement, point), NEAR[0]),
		"既存のアトラスを再利用しても、分割した布を同じ位置へ描く")
	replacement.queue_free()


func _stage(folder: String, motion: String) -> Dictionary:
	var stage: Dictionary = Data.load_json("res://data/stage_motion.json")
	stage.map = folder + "map.json"
	stage._seed = 9047
	stage._attack_team = 0
	stage.squads = []
	for i in PRESET.size():
		var point: Vector2 = PRESET[i][0]
		var facing: Vector2 = PRESET[i][1]
		stage.squads.append(_squad(i % 2, point, facing, motion))
	return stage


func _squad(team: int, point: Vector2, facing: Vector2, motion: String) -> Dictionary:
	return {"team": team, "x": point.x, "y": point.y, "leader": "workshop_spearman", "leader_motion": motion,
		"facing": [facing.x, facing.y], "troops": [], "hold": true}


func _prepare_view(game: Node, around: Vector2, zoom: float) -> void:
	game.camera.position = around - Vector2(0, 20)
	game.camera.zoom = Vector2.ONE * zoom
	game.camera.force_update_scroll()
	game.view.cull_rect = Rect2(game.camera.position - Vector2(600, 400), Vector2(1200, 800))
	game.minimap.hide()
	game.hud.hide()
	game.end_label.hide()


func _world(foot: Vector2, point: Vector2, sign_x: float) -> Vector2:
	return foot + Vector2(point.x * sign_x, point.y + ART_TOP)


# 中央にだけ付けた色を、画面の丸め誤差を許して近傍で調べる。
func _probe_center(image: Image, view, point: Vector2) -> bool:
	for dy in [-0.25, 0.0, 0.25]:
		for dx in [-0.25, 0.0, 0.25]:
			if _is_color(_at(image, view, point + Vector2(dx, dy)), CENTER_INK):
				return true
	return false


# 画面に描かれた長方形の内側を全画素調べる。最外周は画面座標の丸めから外す。
func _interior_is_painted(image: Image, view, foot: Vector2, size: Vector2i, sign_x: float, colors: Array) -> bool:
	var scale := Vector2(image.get_size()) / root.get_visible_rect().size
	var camera: Transform2D = view.get_canvas_transform()
	var first: Vector2 = camera * _world(foot, Vector2.ZERO, sign_x) * scale
	var other: Vector2 = camera * _world(foot, Vector2(size), sign_x) * scale
	var begin := Vector2i(first.min(other).ceil()) + Vector2i.ONE
	var end := Vector2i(first.max(other).floor()) - Vector2i.ONE
	if not Rect2i(Vector2i.ZERO, image.get_size()).encloses(Rect2i(begin, end - begin)):
		return false
	var covered_inks := colors + [CENTER_INK, RIGID_INK]
	var gaps := 0
	for y in range(begin.y, end.y):
		for x in range(begin.x, end.x):
			var actual := image.get_pixel(x, y)
			if not covered_inks.any(func(expected: Color) -> bool: return _is_color(actual, expected)):
				gaps += 1
	if gaps > 0:
		print("%s・%d×%d の布の内部に %d 画素のすき間" % ["左向き" if sign_x < 0.0 else "右向き", size.x, size.y, gaps])
	return gaps == 0


func _write_fixture(folder: String) -> bool:
	for spec: Array in [["near.png", NEAR_SIZE, NEAR], ["far.png", FAR_SIZE, FAR]]:
		var size: Vector2i = spec[1]
		var art := Image.create_empty(size.x, size.y, false, Image.FORMAT_RGBA8)
		var divide := Vector2i(size.x >> 1, size.y >> 1)
		for x in size.x:
			for y in size.y:
				var quadrant := int(x >= divide.x) + 2 * int(y >= divide.y)
				art.set_pixel(x, y, CENTER_INK if Vector2i(x, y) == divide else spec[2][quadrant])
		if art.save_png(folder + spec[0]) != OK:
			return false
	var badge := Image.create_empty(7, 8, false, Image.FORMAT_RGBA8)
	badge.fill(RIGID_INK)
	if badge.save_png(folder + "badge.png") != OK:
		return false
	var map: Dictionary = Data.load_json("res://data/maps/town_workshop.json")
	map.height.fill("04".repeat(int(map.size[0])))
	map.objects.clear()
	map.gimmicks.clear()
	var file := FileAccess.open(folder + "map.json", FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(JSON.stringify(map))
	var result := file.get_error()
	file.close()
	return result == OK


func _motion() -> Dictionary:
	var mesh := []
	for i in Rig.MESH_UVS.size():
		mesh.append({"bone": "pull" if i == 4 else "root"})
	return {
		"format": "vahren-motion", "version": 1, "name": "中央がたわむ布",
		"bones": [{"id": "root"}, {"id": "pull", "parent": "root"}],
		"parts": [
			{"id": "cloth", "bone": "root", "image": "near.png", "image_far": "far.png", "y": ART_TOP, "mesh": mesh},
			{"id": "badge", "bone": "root", "image": "badge.png", "x": 4, "y": -19, "order_near": 1, "order_far": 1},
		],
		"clips": {"idle": {"duration": 1.0, "loop": false,
			"tracks": {"pull": {"x": [[0.0, 0.0, "in"], [1.0, CENTER_TRAVEL]]}}}}}


# 同じ96体で格子の布と硬い布を比べる。画面の同期待ちを除き、描画更新1回の時間を集計する。
func _measure(folder: String, mesh_path: String, bridge: Node) -> void:
	var motion := _motion()
	motion.parts[0].erase("mesh")
	var rigid_path := folder + "rigid.json"
	if not _check(Rig.save_file(rigid_path, motion) == OK, "測定用の硬い布を保存する"):
		return
	for path in [rigid_path, mesh_path]:
		var stage := _stage(folder, path)
		stage.squads.clear()
		for row in 8:
			for column in 12:
				var point := Vector2(4.5 + column * 2, 4.5 + row * 2)
				stage.squads.append(_squad((row + column) % 2, point, Vector2.RIGHT, path))
		bridge.battle_request = {"stage": stage}
		var game = (load("res://scenes/main.tscn") as PackedScene).instantiate()
		root.add_child(game)
		bridge.battle_request.clear()
		game.paused = true
		game.set_process(false)
		if not _check(game.sim.n == 96, "測定用の96体を配置する"):
			game.queue_free()
			await process_frame
			continue
		_prepare_view(game, (game.view.foot_of(0) + game.view.foot_of(95)) / 2.0, 1.0)
		await process_frame
		var samples := PackedFloat64Array()
		var drawing := PackedFloat64Array()
		for sample in 96:
			var start := Time.get_ticks_usec()
			game.view.advance(1.0 / 60.0)
			var elapsed := (Time.get_ticks_usec() - start) / 1000.0
			if sample >= 12:
				samples.append(elapsed)
				drawing.append(game.view.sprite_ms)
			await process_frame
		samples.sort()
		drawing.sort()
		print("戦闘描画更新 96体 %s：中央値 %.3f ms、95%%点 %.3f ms（絵の準備の移動平均：中央値 %.3f ms）" %
			["硬い布" if path == rigid_path else "格子の布", samples[42], samples[79], drawing[42]])
		game.queue_free()
		await process_frame


func _frame(view, delta: float) -> Image:
	view.advance(delta)
	await process_frame
	await RenderingServer.frame_post_draw
	return root.get_texture().get_image()


func _at(image: Image, view, point: Vector2) -> Color:
	var screen: Vector2 = view.get_canvas_transform() * point
	var scale := Vector2(image.get_size()) / root.get_visible_rect().size
	var pixel := Vector2i((screen * scale).round())
	return image.get_pixelv(pixel) if Rect2i(Vector2i.ZERO, image.get_size()).has_point(pixel) else Color.TRANSPARENT


func _is_color(actual: Color, expected: Color) -> bool:
	return Vector3(actual.r, actual.g, actual.b).distance_to(Vector3(expected.r, expected.g, expected.b)) < 0.10


func _check(ok: bool, label: String) -> bool:
	if ok:
		_passed += 1
	else:
		_failed += 1
		print("NG: " + label)
	return ok


func _finish(folder: String) -> void:
	for file in DirAccess.get_files_at(folder):
		DirAccess.remove_absolute(folder + file)
	DirAccess.remove_absolute(folder)
	print("通常戦闘の九点：成功 %d、失敗 %d" % [_passed, _failed])
	quit(int(_failed > 0))
