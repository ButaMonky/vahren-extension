# GPU の粒の物理の続き：壁（縦の面で跳ねる・すべる・くっつく・消える）とうろつき（Meander）。
# 描いた粒の位置を画素で読み、式の値と CPU の計算（子の粒に使う）と比べる。
# 画面ありで動かす：xvfb-run -a -s "-screen 0 1920x1080x24" godot --path . --script res://tests/cutscene_gpu_particles_meander.gd
extends SceneTree

const Gpu := preload("res://scripts/strategy/cutscene_gpu_particles.gd")
const ORIGIN := Vector2(320, 140)
var surface: SubViewport
var passed := 0
var failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	surface = SubViewport.new()
	surface.size = Vector2i(640, 420)
	surface.transparent_bg = true
	surface.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(surface)

	# 右の壁で跳ね返る（反発 100%、摩擦なし）：1/3 秒で壁に着き、0.5 秒では 50 px まで戻る。
	await _expect("右の壁で跳ね返る", {"velocity": 300, "walls": {"mode": "bounce", "right": 100, "bounce": 100, "friction": 0}}, 0.5, Vector2(50, 0))
	# 反発 50%：戻る速さが半分。
	await _expect("反発 50% で戻りが遅い", {"velocity": 300, "walls": {"mode": "bounce", "right": 100, "bounce": 50, "friction": 0}}, 0.5, Vector2(75, 0))
	# くっつく：壁の所で止まる。
	await _expect("壁にくっつく", {"velocity": 300, "walls": {"mode": "stick", "right": 60}}, 0.5, Vector2(60, 0))
	# すべる：壁で横の動きが止まり、重さで壁に沿って落ちる。0.3 秒で壁、0.6 秒で y = ½·300·0.6²。
	await _expect("壁に沿って落ちる", {"velocity": 200, "gravity": 300, "walls": {"mode": "slide", "right": 60, "friction": 0}}, 0.6, Vector2(60, 54))
	# 消える：左の壁に着いたら描かれない。
	var gone := _spawn({"angle": 270, "velocity": 300, "walls": {"mode": "kill", "left": -60}})
	var img := await _frame(gone, 0.5)
	_check(_center(img).x < 0.0, "左の壁に着くと消える")
	gone.free()
	# 片方だけ：sides=left なら右の壁は無い。
	await _expect("片方の壁だけ（右は素通り）", {"velocity": 300, "walls": {"mode": "bounce", "sides": "left", "left": -100, "right": 60}}, 0.5, Vector2(150, 0))
	# 床と壁の両方：床で跳ねてから壁で跳ねる（CPU の計算と描いた位置が同じ）。
	await _match("床と壁の両方で跳ねる", {"velocity": 260, "angle": 120, "gravity": 600,
		"floor": {"mode": "bounce", "y": 60, "bounce": 70, "friction": 5},
		"walls": {"mode": "bounce", "left": -120, "right": 90, "bounce": 80, "bounce_random": 40, "friction": 10}}, [0.4, 0.9, 1.6])

	# うろつき：まっすぐ進む線から外れ、CPU の計算と同じ所に描かれる。巻き戻しても同じ。
	var straight := _spawn({"velocity": 120})
	var line := _center(await _frame(straight, 1.2))
	straight.free()
	var wander := {"velocity": 120, "seed": 5, "meander": {"direction": 120, "speed": 0, "frequency": 2}}
	var node := _spawn(wander)
	var a := await _frame(node, 1.2)
	var wandered := _center(a)
	_check(wandered.x >= 0.0 and wandered.distance_to(line) > 8.0, "うろつきで向きが変わる（まっすぐより %.1f px ずれる）" % wandered.distance_to(line))
	await _frame(node, 0.3)
	var again := await _frame(node, 1.2)
	_check(a.get_data() == again.get_data(), "うろつきは巻き戻しても同じ形")
	node.free()
	await _match("うろつき（向き）を CPU でも同じに計算", wander, [0.5, 1.2, 1.8])
	await _match("うろつき（速さ）と速さの曲線・空気抵抗", {"velocity": 140, "seed": 9, "air_resistance": 0.4,
		"velocity_over_life": [[0, 1.5], [1, 0.3]], "meander": {"direction": 0, "speed": 80, "frequency": 3}}, [0.6, 1.4])
	await _match("うろつきは床と壁の内側に収まる", {"velocity": 200, "gravity": 300, "seed": 3,
		"meander": {"direction": 200, "speed": 50, "frequency": 2},
		"floor": {"mode": "slide", "y": 50}, "walls": {"mode": "slide", "right": 70}}, [0.8, 1.6])
	# うろつきの粒を追う別の粒：速さが変わる分だけ、向きも描いた粒に合う（引き伸ばし）。
	var many := _spawn({"behavior": "explode", "count": 40, "direction": "uniform", "velocity": 150, "life": 2.0,
		"meander": {"direction": 90, "speed": 40, "frequency": 1.5}})
	var first := await _frame(many, 1.0)
	var second := await _frame(many, 1.0)
	_check(first.get_data() == second.get_data(), "粒が多くても同じ時刻なら同じ絵")
	many.free()

	# 子の粒：壁で跳ねた時にも出る。尾はうろつく親の描いた位置から出る。
	var kids := _spawn({"velocity": 300, "life": 3.0, "walls": {"mode": "bounce", "left": -80, "right": 80, "bounce": 90},
		"children": {"mode": "bounce", "count": 1, "life": 0.01, "velocity": 0, "color": "#00ff00"}})
	var births: Array = kids._child_births(kids.config.children)
	_check(births.size() >= 3 and absf(absf((births[0][0] as Vector2).x) - 80.0) < 0.01, "子の粒：壁で跳ねた所から出る（%d 回）" % births.size())
	kids.free()
	var trail := _spawn({"velocity": 120, "seed": 11, "meander": {"direction": 150, "frequency": 2},
		"children": {"mode": "trail", "rate": 1, "life": 0.2, "velocity": 0, "color": "#00ff00", "size": 7}})
	var before := _center(await _frame(trail, 0.9999))
	var after := _center(await _frame(trail, 1.0002), false)
	_check(before.x >= 0.0 and after.x >= 0.0 and before.distance_to(after) < 3.0, "子の粒：うろつく親の描いた所から出る（差 %.2f px）" % before.distance_to(after))
	trail.free()

	# 設定の検査。
	_check(not Gpu.validate({"walls": {"mode": "bounce", "left": 50, "right": 10}}).is_empty(), "検査：壁は 左 < 右")
	_check(not Gpu.validate({"walls": {"mode": "bounce", "sides": "top"}}).is_empty(), "検査：壁の向き")
	_check(not Gpu.validate({"meander": {"direction": 400}}).is_empty(), "検査：うろつきの向きの幅は 0〜360 度")
	_check(not Gpu.validate({"meander": {"wobble": 1}}).is_empty(), "検査：うろつきの知らない項目")
	_check(Gpu.validate({"walls": {"mode": "slide", "sides": "right", "right": 30}, "meander": {"direction": 45, "speed": 20, "frequency": 0.5}}).is_empty(), "検査：正しい壁とうろつき")
	surface.free()
	print("GPU の粒（壁・うろつき）　成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed != 0))


# 描いた位置が、式で求めた位置（発生源からの差）と合う。
func _expect(title: String, settings: Dictionary, at: float, offset: Vector2) -> void:
	var node := _spawn(settings)
	var c := _center(await _frame(node, at))
	var want := ORIGIN + offset
	_check(c.x >= 0.0 and c.distance_to(want) < 1.5, "%s（%s、式では %s）" % [title, c - ORIGIN, offset])
	node.free()


# 描いた位置が、CPU の計算（_parent_state）と合う。
func _match(title: String, settings: Dictionary, times: Array) -> void:
	var node := _spawn(settings)
	var worst := 0.0
	var ok := true
	for t: float in times:
		var c := _center(await _frame(node, t))
		var cpu: Vector2 = node._parent_state(node._births[0], t)[0] + ORIGIN
		if c.x < 0.0:
			ok = false
		worst = maxf(worst, c.distance_to(cpu))
	_check(ok and worst < 1.5, "%s（CPU との差 最大 %.2f px）" % [title, worst])
	node.free()


func _spawn(settings: Dictionary) -> Node2D:
	var config := {"behavior": "explode", "count": 1, "velocity": 110, "life": 2.0,
		"direction": "directional", "angle": 90, "spread": 0, "size": 6, "color": "#ff0000"}
	config.merge(settings, true)
	var node := Gpu.new()
	surface.add_child(node)
	node.position = ORIGIN
	var problem := node.setup(config)
	if not problem.is_empty():
		_check(false, "設定を読み込む：" + problem)
	return node


func _frame(node: Node2D, at: float) -> Image:
	node.set_time(at)
	await process_frame
	await RenderingServer.frame_post_draw
	return surface.get_texture().get_image()


func _center(image: Image, red := true) -> Vector2:
	var data := image.get_data()
	var width := image.get_width()
	var sum := Vector2.ZERO
	var n := 0
	for i in width * image.get_height():
		var b := i * 4
		if data[b + (0 if red else 1)] > 180 and data[b + (1 if red else 0)] < 70:
			sum += Vector2(float(i % width), floorf(float(i) / width)) + Vector2(0.5, 0.5)
			n += 1
	return sum / n if n > 0 else Vector2(-1, -1)


func _check(ok: bool, label: String) -> void:
	if ok:
		passed += 1
		print("  ok  ", label)
	else:
		failed += 1
		print("  NG  ", label)
