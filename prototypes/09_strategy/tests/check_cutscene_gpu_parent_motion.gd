# 描かれた親と、そこから生まれる子の位置を画素で比べる。
extends SceneTree

const Gpu := preload("res://scripts/strategy/cutscene_gpu_particles.gd")
const ORIGIN := Vector2(180, 130)
const LIMIT := 3.0
var surface: SubViewport
var passed := 0
var failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if DisplayServer.get_name() == "headless":
		print("NG: 描画付きで実行してください。")
		quit(1)
		return
	surface = SubViewport.new()
	surface.size = Vector2i(640, 420)
	surface.transparent_bg = true
	surface.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(surface)
	await _single("尾・ずらしと球と空気の乱れ", {
		"velocity": 114,
		"field": {"amount": 80, "scale": 2.6, "evolution_speed": 1.8},
		"spheres": [{"x": 100, "y": 10, "radius": 200, "strength": 80},
			{"x": 150, "y": 125, "radius": 190, "strength": -45}],
		"turbulence": {"position": 70, "scale": 1.7, "evolution_speed": 1.4},
		"children": {"mode": "trail", "rate": 1, "life": 0.2}}, 1.0)
	await _single("寿命の終わり・空気抵抗と鋭い速さの曲線", {
		"life": 2.0, "air_resistance": 0.3,
		"velocity_over_life": [[0.0, 0.5], [0.467, 0.5], [0.46875, 12.0], [0.4705, 0.5], [1.0, 0.5]],
		"children": {"mode": "end", "count": 1, "life": 0.2}}, 2.0, true)
	await _single("尾・弱い跳ね返りのあと摩擦で滑る", {
		"floor": {"mode": "bounce", "y": 75, "bounce": 0.2, "friction": 30},
		"gravity": 400, "children": {"mode": "trail", "rate": 1, "life": 0.2}}, 1.0)
	await _single("寿命の終わり・ずらしと床で滑る", {
		"life": 1.5, "floor": {"mode": "slide", "y": 50, "friction": 40},
		"gravity": 650, "field": {"amount": 45, "scale": 3.0, "evolution_speed": 1.8},
		"children": {"mode": "end", "count": 1, "life": 0.2}}, 1.5, true)
	await _single("尾・ぼかしのない球の内と外", {
		"velocity": 100, "sphere_feather": 0,
		"spheres": [{"x": 60, "y": 0, "radius": 60, "strength": 35},
			{"x": 180, "y": 0, "radius": 30, "strength": 55}],
		"children": {"mode": "trail", "rate": 1, "life": 0.2}}, 1.0)
	await _bounces()
	await _two_parents()
	await _removed_by_floor()
	_layer_map()
	surface.free()
	print("GPU粒子の親子の位置　成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed != 0))


# 発生時刻をまたぐ前後で、単独の親と子を色で見分ける。
func _single(title: String, settings: Dictionary, at: float, end := false) -> void:
	var node := _spawn(settings)
	var before := await _frame(node, at - 0.0001)
	var after := await _frame(node, at + 0.0002)
	_compare(title, before, after)
	await _frame(node, 0.1)
	var rewind := await _frame(node, at + 0.0002)
	_check(after.get_data() == rewind.get_data(), title + "の巻き戻し")
	node.free()


# 反発の乱数が効く2回目以降も、実際に描かれた親の隣で発生する。
func _bounces() -> void:
	var settings := {"seed": 73, "life": 2.8, "velocity": 80, "gravity": 400,
		"floor": {"mode": "bounce", "y": 80, "bounce": 62, "bounce_random": 55, "friction": 8},
		"children": {"mode": "bounce", "count": 1, "life": 0.01}}
	var node := _spawn(settings)
	if node.config.is_empty():
		node.free()
		return
	var births: Array = node._child_births(node.config.children)
	_check(births.size() >= 3, "反発にばらつきがある床で3回以上発生")
	for i in mini(births.size(), 5):
		var at: float = births[i][2]
		var before := await _frame(node, at - 0.0001)
		var after := await _frame(node, at + 0.0002)
		_compare("反発のばらつき %d 回目" % (i + 1), before, after)
	if births.size() < 2:
		node.free()
		return
	var prior := await _frame(node, float(births[1][2]) + 0.0002)
	await _frame(node, 2.7)
	var rewind := await _frame(node, float(births[1][2]) + 0.0002)
	_check(prior.get_data() == rewind.get_data(), "反発の巻き戻し")
	node.free()


# 2粒を離した画像から同時に生み、粒番号ごとの反発が一致するかを見る。
func _two_parents() -> void:
	var image := Image.create(261, 1, false, Image.FORMAT_RGBA8)
	image.set_pixel(0, 0, Color.RED)
	image.set_pixel(260, 0, Color.RED)
	var node := _spawn({"start": 12.5, "life": 2.8, "velocity": 60, "gravity": 380,
		"emitter": {"kind": "image"}, "floor": {"mode": "bounce", "y": 76,
			"bounce": 62, "bounce_random": 55, "friction": 8}, "seed": -73,
		"children": {"mode": "bounce", "count": 1, "life": 0.01}}, ImageTexture.create_from_image(image))
	if node.config.is_empty() or node._children == null:
		node.free()
		return
	var groups := [[], []]
	for birth: Array in node._child_births(node.config.children):
		groups[int(birth[0].x >= 250.0)].append(birth)
	_check(groups[0].size() >= 2 and groups[1].size() >= 2, "2粒とも別々に反発する")
	if groups[0].size() >= 2 and groups[1].size() >= 2:
		_check(absf(groups[0][1][2] - groups[1][1][2]) > 0.01, "粒番号で反発の時刻が変わる")
		for index in 2:
			var at: float = groups[index][1][2]
			var before := await _frame(node, at - 0.0001)
			var after := await _frame(node, at + 0.0002)
			var area := Rect2i(index * 380, 0, 380 if index == 0 else 260, 420)
			_compare("異なる粒番号 %d・2回目" % index, before.get_region(area), after.get_region(area))
	node.free()


# 床で消えた親には以降の尾、寿命終了、跳ね返りの子を出さない。
func _removed_by_floor() -> void:
	for mode: String in ["trail", "end", "bounce"]:
		var node := _spawn({"gravity": 400.0, "floor": {"mode": "kill", "y": 50.0},
			"children": {"mode": mode, "rate": 10, "life": 0.15}})
		if node.config.is_empty() or node._children == null:
			node.free()
			continue
		var after := await _frame(node, 2.01)
		var expected := 4 if mode == "trail" else 0
		_check(node._children.count == expected and _center(after, false).x < 0.0,
			"床で消えた後には発生しない・%s（子 %d）" % [mode, node._children.count])
		node.free()


# 明暗の素材を別に渡し、時刻・大きさ・初速・乱れの4つが変わる。
func _layer_map() -> void:
	var image := Image.create(2, 1, false, Image.FORMAT_RGBA8)
	image.fill(Color.WHITE)
	var map := image.duplicate()
	map.set_pixel(1, 0, Color.BLACK)
	var map_texture := ImageTexture.create_from_image(map)
	var node := Gpu.new()
	surface.add_child(node)
	var settings := {"velocity": 40, "direction": "directional", "angle": 90, "spread": 0,
		"start": 2, "duration": 3, "emitter": {"kind": "image",
			"maps": {"image": "strength.png", "birth": "bright_first", "size": 80, "velocity": 60, "turbulence": 90}}}
	var resolver := func(_path: String) -> Texture2D: return map_texture
	var problem := node.setup(settings, ImageTexture.create_from_image(image), resolver)
	_check(problem.is_empty() and node.count == 2, "明暗を決める別画像を使う")
	if node.count == 2:
		var bright: Array = node._births[0]
		var dark: Array = node._births[1]
		_check(is_equal_approx(bright[2], 2.0) and is_equal_approx(dark[2], 5.0), "明るいマスから先に出る")
		_check(is_equal_approx(bright[5], 1.0) and is_equal_approx(dark[5], 0.2), "明るさで大きさを変える")
		var v1: Vector2 = bright[4]
		var v2: Vector2 = dark[4]
		_check(is_equal_approx(v1.length(), 40.0) and is_equal_approx(v2.length(), 16.0), "明るさで初速を変える")
		_check(is_equal_approx(bright[6], 1.0) and is_equal_approx(dark[6], 0.1), "明るさで乱れの強さを変える")
	node.free()


func _spawn(settings: Dictionary, texture: Texture2D = null) -> Node2D:
	var config := {"behavior": "explode", "count": 1, "velocity": 110, "life": 2.0,
		"direction": "directional", "angle": 90, "spread": 0, "size": 10, "color": "#ff0000"}
	config.merge(JSON.parse_string(JSON.stringify(settings)), true)
	config.children.merge({"velocity": 0, "color": "#00ff00", "size": 7, "gravity": 0, "wind": 0,
		"drift_x": 0, "drift_y": 0, "turbulence": {}, "floor": {"mode": "none"}}, true)
	var node := Gpu.new()
	surface.add_child(node)
	node.position = ORIGIN
	var problem := node.setup(config, texture)
	_check(problem.is_empty(), "保存した設定を読み込む " + problem)
	return node


func _frame(node: Node2D, at: float) -> Image:
	node.set_time(at)
	await process_frame
	await RenderingServer.frame_post_draw
	return surface.get_texture().get_image()


func _compare(title: String, before: Image, after: Image) -> void:
	var from := _center(before, true)
	var to := _center(after, false)
	var distance := from.distance_to(to)
	_check(from.x >= 0.0 and to.x >= 0.0 and distance < LIMIT,
		"%s　差 %.2f px（親 %s、子 %s）" % [title, distance, from, to])


func _center(image: Image, red: bool) -> Vector2:
	var color := image.get_data()
	var width := image.get_width()
	var sum := Vector2.ZERO
	var count := 0
	for i in width * image.get_height():
		var byte := i * 4
		if color[byte + (0 if red else 1)] > 180 and color[byte + (1 if red else 0)] < 70:
			sum += Vector2(float(i % width), floorf(float(i) / width)) + Vector2(0.5, 0.5)
			count += 1
	return sum / count if count > 0 else Vector2(-1, -1)


func _check(ok: bool, label: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
	print(("" if ok else "NG: ") + label)
