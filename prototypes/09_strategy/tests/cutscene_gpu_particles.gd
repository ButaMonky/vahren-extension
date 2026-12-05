# GPU の粒：絵の画素から粒を出し、切り抜き（ワイプ）と合わせて崩す。時刻を戻しても同じ形。
# 画面ありで動かす：xvfb-run -a -s "-screen 0 1920x1080x24" godot --path . --script res://tests/cutscene_gpu_particles.gd
extends SceneTree

const Particles := preload("res://scripts/strategy/cutscene_gpu_particles.gd")
const OUT := "user://cutscene_gpu_particles"
const VIEW := Vector2i(960, 400)

var _passed := 0
var _failed := 0
var _vp: SubViewport


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	_vp = SubViewport.new()
	_vp.size = VIEW
	_vp.transparent_bg = false
	_vp.disable_3d = true
	_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(_vp)
	var bg := ColorRect.new()
	bg.color = Color("#1d3a2a")
	bg.size = Vector2(VIEW)
	_vp.add_child(bg)

	var word := await _text("RIVE", 160)
	var opaque := _opaque_count(word.get_image(), 2)
	var settings := {"emitter": {"kind": "image", "step": 2, "wipe": {"angle": 90, "start": 0.2, "duration": 1.6, "feather": 0.15}},
		"life": 1.4, "life_random": 40, "velocity": 260, "velocity_random": 60, "direction": "directional", "angle": 280, "spread": 30,
		"gravity": -30, "air_resistance": 0.8, "turbulence": {"position": 90, "scale": 1.2}, "size": 2, "size_over_life": [[0, 1], [1, 0.5]],
		"stretch": 1.5, "color": "#ffffffff", "use_source_color": false, "opacity_over_life": [[0, 1], [0.4, 1], [1, 0]], "seed": 7}
	_check(Particles.validate(settings) == "", "設定の検査が通る")
	var holder := Node2D.new()
	holder.position = Vector2(560, 120)
	_vp.add_child(holder)
	var picture := TextureRect.new()
	picture.texture = word
	holder.add_child(picture)
	var particles := Particles.new()
	holder.add_child(particles)
	particles.setup(settings, word)
	picture.material = particles.wipe_material()
	_check(particles.count == opaque, "絵の濃い画素（2px おき）ごとに1粒（%d 粒）" % particles.count)

	var t0 := await _shot(particles, 0.0)
	var word_area := Rect2i(560, 120, word.get_width(), word.get_height())
	_check(_white_count(t0, Rect2i(0, 0, 540, VIEW.y)) == 0 and _white_count(t0, word_area) > 1000, "始まる前：文字はそのまま、粒は無い")
	var t1 := await _shot(particles, 1.0)
	var used := word.get_image().get_used_rect()  # 文字のある範囲（絵の余白を除く）
	var left_half := Rect2i(560 + used.position.x, 120, used.size.x / 3, word.get_height())
	var right_part := Rect2i(560 + used.end.x - used.size.x / 5, 120, used.size.x / 5, word.get_height())
	# 文字の消え方は、粒を隠して数える（粒は文字の上にしばらく残るため）。
	particles.get_child(0).visible = false
	var w1 := await _shot(particles, 1.0)
	var w2 := await _shot(particles, 2.4)
	particles.get_child(0).visible = true
	_check(_white_count(w1, left_half) < _white_count(t0, left_half) / 10, "ワイプが通った左側は文字が消える")
	_check(_white_count(w1, right_part) > _white_count(t0, right_part) * 0.8, "まだ通っていない右側は残る（%d と %d）" % [_white_count(w1, right_part), _white_count(t0, right_part)])
	_check(_white_count(t1, Rect2i(0, 0, 550, VIEW.y)) > 200, "飛んだ粒が文字の左に出る")
	var t2 := await _shot(particles, 2.4)
	var again := await _shot(particles, 1.0)
	_check(_same(t1, again), "時刻を戻すと同じ形になる（2.4 秒を見たあとに 1.0 秒）")
	_check(_white_count(w2, word_area) == 0, "最後には文字は消える")
	var t3 := await _shot(particles, 5.0)
	_check(_white_count(t3, Rect2i(Vector2i.ZERO, VIEW)) == 0, "寿命が過ぎると粒も消える")

	# 文字が崩れていく様子をコマ送りで保存（見本の GIF 用）。
	for f in 30:
		var frame := await _shot(particles, f * 0.1)
		frame.save_png(OUT.path_join("dissolve_%02d.png" % f))
	holder.queue_free()

	# 点から出す：1万粒の爆発（丸い粒、外向き）。
	var burst := Particles.new()
	burst.position = Vector2(480, 200)
	_vp.add_child(burst)
	var started := Time.get_ticks_msec()
	burst.setup({"behavior": "explode", "count": 10000, "life": 1.2, "velocity": 300, "velocity_random": 90,
		"gravity": 200, "air_resistance": 1.2, "shape": "circle", "size": 3, "color_mode": "over_life",
		"gradient": [[0, "#ffb040"], [1, "#ff2000"]], "blend": 100, "seed": 3})
	var built := Time.get_ticks_msec() - started
	_check(burst.count == 10000, "点から1万粒")
	var b := await _shot(burst, 0.4)
	var lit := _bright_count(b, Rect2i(Vector2i.ZERO, VIEW))
	_check(lit > 2000, "爆発の粒が広がって見える（明るい画素 %d）" % lit)
	var sum := Color(0, 0, 0)
	for y in range(0, VIEW.y, 4):
		for x in range(0, VIEW.x, 4):
			var px := b.get_pixel(x, y)
			if px.r > 0.3:
				sum += px
	_check(sum.r > sum.g * 1.2 and sum.r > sum.b * 1.5, "色は橙から赤へ（赤みが強い）")
	print("    1万粒を作る時間：%d ms" % built)
	burst.queue_free()
	var big := Particles.new()
	_vp.add_child(big)
	started = Time.get_ticks_msec()
	big.setup({"emitter": {"kind": "box", "width": 900, "height": 300}, "rate": 50000, "duration": 2, "life": 1.0, "velocity": 30, "size": 1})
	print("    10万粒を作る時間：%d ms" % (Time.get_ticks_msec() - started))
	_check(big.count >= 99990, "10万粒でも作れる（%d 粒）" % big.count)
	big.queue_free()
	_check(Particles.validate({"emitter": {"kind": "spiral"}}) != "", "検査：知らない発生源は弾く")
	_check(Particles.validate({"behavior": "explode", "count": 999999}) != "", "検査：粒の数の上限")
	_check(Particles.validate({"gradient": [[0, "red?"]]}) != "", "検査：グラデーションの色")
	_check(Particles.validate({"size_over_life": [[2, 1]]}) != "", "検査：曲線の位置は 0〜1")
	await _ae_features()
	print("GPU の粒　成功 %d、失敗 %d" % [_passed, _failed])
	await process_frame
	quit(0 if _failed == 0 else 1)


# AE（Particular）の項目にそろえた機能。
func _ae_features() -> void:
	var bg_dark := Color("#1d3a2a")
	# 1粒だけの爆発で、寿命の曲線（大きさ・濃さ・色）を確かめる。
	var one := _spawn({"behavior": "explode", "count": 1, "velocity": 0, "life": 1.0, "size": 60,
		"size_over_life": [[0, 1], [1, 0.2]], "opacity_over_life": [[0, 1], [1, 0.3]],
		"color_mode": "over_life", "gradient": [[0, "#ff0000"], [1, "#0000ff"]]})
	var early := await _shot(one, 0.05)
	var late := await _shot(one, 0.9)
	_check(_changed(early, bg_dark) > _changed(late, bg_dark) * 3, "大きさの曲線：終わりほど小さい（%d → %d 画素）" % [_changed(early, bg_dark), _changed(late, bg_dark)])
	var ce := early.get_pixel(480, 200)
	var cl := late.get_pixel(480, 200)
	_check(ce.r > 0.8 and cl.b > cl.r, "色の曲線：赤から青へ（%s → %s）" % [ce, cl])
	_check(absf(cl.b - 0.3 * 1.0 - (1.0 - 0.3) * bg_dark.b) < 0.15, "濃さの曲線：終わりは 30%%（%s）" % cl)
	one.queue_free()
	# 加算：重なると明るくなる。
	var stack := _spawn({"behavior": "explode", "count": 20, "velocity": 0, "life": 1.0, "size": 30, "color": "#402010", "blend": 100})
	var added := await _shot(stack, 0.5)
	_check(added.get_pixel(480, 200).r > 0.9, "加算：20 粒重なると明るくなる（%s）" % added.get_pixel(480, 200))
	stack.queue_free()
	var normal := _spawn({"behavior": "explode", "count": 20, "velocity": 0, "life": 1.0, "size": 30, "color": "#402010"})
	var mixed := await _shot(normal, 0.5)
	_check(absf(mixed.get_pixel(480, 200).r - 0.25) < 0.05, "ふつう：重なっても同じ色")
	normal.queue_free()
	# 向き：outwards は中心から外へ。
	var out := _spawn({"behavior": "explode", "count": 400, "emitter": {"kind": "ellipse", "width": 60, "height": 60},
		"direction": "outwards", "spread": 0, "velocity": 300, "life": 1.0, "size": 3})
	var spread_img := await _shot(out, 0.4)
	_check(_changed(spread_img, bg_dark, Rect2i(440, 160, 80, 80)) < 30 and _changed(spread_img, bg_dark) > 200, "外向き：中心のまわりは空き、外へ広がる")
	out.queue_free()
	# 重力と床：床より下へは行かない、跳ね返る。
	var drop := _spawn({"behavior": "explode", "count": 1, "velocity": 0, "life": 3.0, "size": 10, "gravity": 800,
		"floor": {"mode": "bounce", "y": 120, "bounce": 60}}, Vector2(480, 60))
	var lowest := 0
	var went_up := false
	var prev_y := -1
	for f in 30:
		var img := await _shot(drop, f * 0.05)
		var y := _particle_y(img, bg_dark)
		lowest = maxi(lowest, y)
		if prev_y >= 0 and y < prev_y - 2 and f > 5:
			went_up = true
		prev_y = y
	_check(lowest <= 60 + 120 + 6, "床（y=120）より下へは行かない（いちばん下 %d）" % lowest)
	_check(went_up, "床で跳ね返る")
	drop.queue_free()
	var stick := _spawn({"behavior": "explode", "count": 1, "velocity": 0, "life": 3.0, "size": 10, "gravity": 800,
		"floor": {"mode": "kill", "y": 120}}, Vector2(480, 60))
	var gone := await _shot(stick, 1.0)
	_check(_changed(gone, bg_dark) == 0, "床で消える（kill）")
	stick.queue_free()
	# 球の場：中心のまわりの粒を押しのける。
	var field := _spawn({"behavior": "explode", "count": 3000, "emitter": {"kind": "box", "width": 400, "height": 300},
		"velocity": 0, "life": 2.0, "size": 3, "spheres": [{"x": 0, "y": 0, "radius": 60, "strength": 80}], "sphere_feather": 10})
	var pushed := await _shot(field, 0.5)
	_check(_changed(pushed, bg_dark, Rect2i(460, 180, 40, 40)) < 10 and _changed(pushed, bg_dark, Rect2i(300, 80, 60, 60)) > 50, "球の場：真ん中が空く（%d と %d）" % [_changed(pushed, bg_dark, Rect2i(460, 180, 40, 40)), _changed(pushed, bg_dark, Rect2i(300, 80, 60, 60))])
	field.queue_free()
	# 空気の乱れ：形が変わり、同じ時刻なら同じ形。
	var calm_cfg := {"behavior": "explode", "count": 2000, "emitter": {"kind": "box", "width": 400, "height": 200}, "velocity": 0, "life": 3.0, "size": 2}
	var calm := _spawn(calm_cfg)
	var c1 := await _shot(calm, 1.5)
	calm.queue_free()
	var stormy_cfg := calm_cfg.duplicate(true)
	stormy_cfg.turbulence = {"position": 60, "scale": 1, "evolution_speed": 1}
	var stormy := _spawn(stormy_cfg)
	var s1 := await _shot(stormy, 1.5)
	var s0 := await _shot(stormy, 0.2)
	var s2 := await _shot(stormy, 1.5)
	_check(not _same(c1, s1) and _same(s1, s2), "空気の乱れ：形が揺れ、同じ時刻なら同じ形")
	stormy.queue_free()
	# 発生数のキー：0〜1 秒で 0→200 個/秒 なら、およそ 100 粒。
	var ramp := Particles.new()
	_vp.add_child(ramp)
	ramp.setup({"rate_keys": [[0, 0], [1, 200]], "duration": 1.0})
	_check(absi(ramp.count - 100) <= 2, "発生数のキーで数が変わる（%d 粒）" % ramp.count)
	ramp.queue_free()
	# 発生源が動く：速さを引き継ぐと、粒は発生源の進む向きへ流れる。
	var centers := []
	for factor in [0, 50]:
		var moving := _spawn({"rate": 200, "duration": 1.0, "position_keys": [[0, -300, 0], [1, 300, 0]], "velocity": 0,
			"velocity_from_motion": factor, "life": 2.0, "size": 4})
		centers.append(_center_x(await _shot(moving, 1.5), bg_dark))
		moving.queue_free()
	_check(centers[1] > centers[0] + 50, "発生源の動きの速さを粒へ引き継ぐ（真ん中 %d → %d）" % centers)
	await _maps_and_children(bg_dark)
	# 形：光る丸と星も描ける。
	for shape: String in ["glow", "star", "sphere"]:
		var shaped := _spawn({"behavior": "explode", "count": 1, "velocity": 0, "life": 1.0, "size": 40, "shape": shape, "color": "#ffe080"})
		var img := await _shot(shaped, 0.5)
		_check(_changed(img, bg_dark) > 100, "形「%s」を描ける" % shape)
		shaped.queue_free()


# 地図（明るさで出る時刻・大きさ）と子の粒（尾・消える時・跳ねた時）。
func _maps_and_children(bg_dark: Color) -> void:
	var halves := Image.create(100, 40, false, Image.FORMAT_RGBA8)
	halves.fill_rect(Rect2i(0, 0, 50, 40), Color.WHITE)
	halves.fill_rect(Rect2i(50, 0, 50, 40), Color(0.1, 0.1, 0.1))
	var tex := ImageTexture.create_from_image(halves)
	var mapped := Particles.new()
	_vp.add_child(mapped)
	mapped.setup({"emitter": {"kind": "image", "step": 2, "maps": {"birth": "bright_first", "size": 100}}, "duration": 2.0, "velocity": 0}, tex)
	var bright_birth := 0.0
	var dark_birth := 0.0
	var bright_size := 0.0
	var dark_size := 0.0
	for b: Array in mapped._births:
		if b[0].x < 50:
			bright_birth = maxf(bright_birth, b[2])
			bright_size = b[5]
		else:
			dark_birth = maxf(dark_birth, b[2])
			dark_size = b[5]
	_check(bright_birth < 0.2 and dark_birth > 1.6, "地図：明るい所から先に出る（明るい所の最後 %.2f 秒、暗い所 %.2f 秒）" % [bright_birth, dark_birth])
	_check(bright_size > 0.99 and dark_size < 0.2, "地図：暗い所の粒は小さい（%.2f と %.2f）" % [bright_size, dark_size])
	mapped.queue_free()

	# 尾：右へ進む1粒の後ろに、子の粒が線になって残る。
	var comet := _spawn({"behavior": "explode", "count": 1, "direction": "directional", "angle": 90, "spread": 0, "velocity": 300,
		"life": 2.0, "size": 8, "children": {"mode": "trail", "rate": 120, "life": 0.6, "size": 3, "color": "#80c0ff"}}, Vector2(200, 200))
	_check(absi(comet._children.count - 240) <= 2, "尾：1秒に 120 粒、2 秒で約 240 粒（%d 粒）" % comet._children.count)
	var c1 := await _shot(comet, 1.0)
	_check(_changed(c1, bg_dark, Rect2i(380, 196, 100, 8)) > 150 and _changed(c1, bg_dark, Rect2i(220, 196, 100, 8)) < 20, "尾：すぐ後ろに残り、古い所は消えている")
	comet.queue_free()
	# 消える時：花火。上へ飛んだ親が消える所で、子が 40 粒ずつ広がる。
	var fireworks := _spawn({"behavior": "explode", "count": 3, "direction": "directional", "angle": 0, "spread": 40, "velocity": 300,
		"gravity": 200, "life": 1.0, "size": 4, "children": {"mode": "end", "count": 40, "velocity": 150, "life": 1.0, "size": 3, "color": "#ffd060"}}, Vector2(480, 380))
	_check(fireworks._children.count == 120, "消える時：3 粒 × 40 = 120 粒（%d 粒）" % fireworks._children.count)
	var before_end := await _shot(fireworks, 0.9)
	var after_end := await _shot(fireworks, 1.4)
	_check(_changed(after_end, bg_dark) > _changed(before_end, bg_dark) * 5, "消える時：親が消えた後に子が広がる（%d → %d 画素）" % [_changed(before_end, bg_dark), _changed(after_end, bg_dark)])
	fireworks.queue_free()
	# 跳ねた時：床で跳ねるたびに子を出す。子は床の高さで生まれる。
	var spark := Particles.new()
	_vp.add_child(spark)
	spark.setup({"behavior": "explode", "count": 1, "velocity": 0, "gravity": 800, "life": 3.0, "floor": {"mode": "bounce", "y": 100, "bounce": 50},
		"children": {"mode": "bounce", "count": 10, "life": 0.3}})
	_check(spark._children.count >= 20 and spark._children.count % 10 == 0, "跳ねた時：跳ねるたびに 10 粒（%d 粒）" % spark._children.count)
	_check(spark._children._births.all(func(b: Array) -> bool: return absf(b[0].y - 100.0) < 0.5), "跳ねた時：子は床の高さで生まれる")
	spark.queue_free()
	# CPU で求めた親の位置と、GPU が描いた位置が合う（空気の乱れがあっても）。
	var probe := _spawn({"behavior": "explode", "count": 1, "direction": "directional", "angle": 60, "spread": 0, "velocity": 200,
		"gravity": 150, "air_resistance": 0.5, "life": 3.0, "size": 6, "turbulence": {"position": 50, "scale": 1}}, Vector2(300, 200))
	var cpu: Array = probe._parent_state(probe._births[0], 1.2)
	var gpu := await _shot(probe, 1.2)
	var found := _blob_center(gpu, bg_dark)
	_check(found.distance_to(Vector2(300, 200) + cpu[0]) < 3.0, "CPU と GPU の親の位置が合う（%s と %s）" % [found, Vector2(300, 200) + cpu[0]])
	probe.queue_free()
	var ball := Particles.new()
	_vp.add_child(ball)
	ball.setup({"behavior": "explode", "count": 2000, "direction": "sphere", "velocity": 100, "life": 2.0})
	var inner := ball._births.filter(func(b: Array) -> bool: return b[4].length() < 50.0).size()
	_check(inner > 200 and inner < 400, "球の向き：中まで詰まる（初速が半分より遅い粒 %d／2000）" % inner)
	ball.queue_free()
	_check(Particles.validate({"children": {"mode": "explode"}}) != "", "検査：子の粒の出し方")
	_check(Particles.validate({"children": {"mode": "end", "emitter": {}}}) != "", "検査：子の粒に発生源は書けない")


func _blob_center(image: Image, bg: Color) -> Vector2:
	var sum := Vector2.ZERO
	var n := 0
	for y in image.get_height():
		for x in image.get_width():
			var c := image.get_pixel(x, y)
			if absf(c.r - bg.r) + absf(c.g - bg.g) + absf(c.b - bg.b) > 0.3:
				sum += Vector2(x + 0.5, y + 0.5)
				n += 1
	return sum / n if n > 0 else Vector2(-1, -1)


func _spawn(settings: Dictionary, at := Vector2(480, 200)) -> Node2D:
	var p := Particles.new()
	p.position = at
	_vp.add_child(p)
	p.setup(settings)
	return p


func _changed(image: Image, bg: Color, rect := Rect2i(0, 0, 960, 400)) -> int:
	var n := 0
	for y in range(rect.position.y, rect.end.y):
		for x in range(rect.position.x, rect.end.x):
			var c := image.get_pixel(x, y)
			if absf(c.r - bg.r) + absf(c.g - bg.g) + absf(c.b - bg.b) > 0.06:
				n += 1
	return n


func _center_x(image: Image, bg: Color) -> int:
	var sum := 0
	var n := 0
	for y in range(0, image.get_height(), 2):
		for x in range(0, image.get_width(), 2):
			var c := image.get_pixel(x, y)
			if absf(c.r - bg.r) + absf(c.g - bg.g) + absf(c.b - bg.b) > 0.06:
				sum += x
				n += 1
	return sum / n if n > 0 else -1


func _particle_y(image: Image, bg: Color) -> int:
	var sum := 0
	var n := 0
	for y in image.get_height():
		for x in range(470, 491):
			var c := image.get_pixel(x, y)
			if absf(c.r - bg.r) + absf(c.g - bg.g) + absf(c.b - bg.b) > 0.06:
				sum += y
				n += 1
	return sum / n if n > 0 else -1


func _shot(p: Node, t: float) -> Image:
	p.set_time(t)
	for i in 3:
		await process_frame
	return _vp.get_texture().get_image()


func _text(word: String, size: int) -> ImageTexture:
	var vp := SubViewport.new()
	vp.size = Vector2i(size * word.length() * 7 / 10 + 20, size + 20)
	vp.transparent_bg = true
	vp.disable_3d = true
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	var label := Label.new()
	label.text = word
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_outline_color", Color.WHITE)
	label.add_theme_constant_override("outline_size", size / 7)
	label.position = Vector2(10, 0)
	vp.add_child(label)
	root.add_child(vp)
	for i in 4:
		await process_frame
	var image := vp.get_texture().get_image()
	vp.queue_free()
	return ImageTexture.create_from_image(image)


func _opaque_count(image: Image, step: int) -> int:
	var n := 0
	for y in range(0, image.get_height(), step):
		for x in range(0, image.get_width(), step):
			if image.get_pixel(x, y).a >= 0.5:
				n += 1
	return n


func _white_count(image: Image, rect: Rect2i) -> int:
	var n := 0
	rect = rect.intersection(Rect2i(Vector2i.ZERO, image.get_size()))
	for y in range(rect.position.y, rect.end.y):
		for x in range(rect.position.x, rect.end.x):
			var c := image.get_pixel(x, y)
			if c.r > 0.5 and c.g > 0.5 and c.b > 0.5:
				n += 1
	return n


func _bright_count(image: Image, rect: Rect2i) -> int:
	var n := 0
	for y in range(rect.position.y, rect.end.y, 2):
		for x in range(rect.position.x, rect.end.x, 2):
			if image.get_pixel(x, y).r > 0.4:
				n += 1
	return n


func _same(a: Image, b: Image) -> bool:
	for y in range(0, a.get_height(), 3):
		for x in range(0, a.get_width(), 3):
			if not a.get_pixel(x, y).is_equal_approx(b.get_pixel(x, y)):
				return false
	return true


func _check(ok: bool, label: String) -> bool:
	if ok:
		_passed += 1
		print("  ok  ", label)
	else:
		_failed += 1
		print("  NG  ", label)
	return ok
