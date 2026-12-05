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
	var settings := {"source": {"kind": "image", "step": 2, "wipe": {"angle": 90, "start": 0.2, "duration": 1.6, "feather": 0.15}},
		"lifetime": 1.4, "lifetime_variation": 40, "speed": 260, "speed_variation": 60, "angle": 280, "spread": 30,
		"gravity": -30, "drag": 0.8, "turbulence": 90, "turbulence_scale": 1.2, "size": 2, "size_end": 1, "stretch": 1.5,
		"color": "#ffffffff", "use_source_color": false, "fade_out": 60, "seed": 7}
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
	burst.setup({"source": {"kind": "point"}, "count": 10000, "duration": 0, "lifetime": 1.2, "speed": 300, "speed_variation": 90,
		"spread": 360, "gravity": 200, "drag": 1.2, "shape": "circle", "size": 3, "color": "#ffb040ff", "color_end": "#ff2000ff", "blend": "add", "seed": 3})
	var built := Time.get_ticks_msec() - started
	_check(burst.count == 10000, "点から1万粒")
	var b := await _shot(burst, 0.4)
	var lit := _bright_count(b, Rect2i(Vector2i.ZERO, VIEW))
	_check(lit > 2000, "爆発の粒が広がって見える（明るい画素 %d）" % lit)
	_check(b.get_pixel(480, 200).r > b.get_pixel(480, 200).b, "色は橙から赤へ")
	print("    1万粒を作る時間：%d ms" % built)
	burst.queue_free()
	var big := Particles.new()
	_vp.add_child(big)
	started = Time.get_ticks_msec()
	big.setup({"source": {"kind": "rect", "width": 900, "height": 300}, "count": 100000, "duration": 2, "lifetime": 1.0, "speed": 30, "size": 1})
	print("    10万粒を作る時間：%d ms" % (Time.get_ticks_msec() - started))
	_check(big.count == 100000, "10万粒でも作れる")
	big.queue_free()
	_check(Particles.validate({"source": {"kind": "spiral"}}) != "", "検査：知らない出どころは弾く")
	_check(Particles.validate({"count": 999999}) != "", "検査：粒の数の上限")
	print("GPU の粒　成功 %d、失敗 %d" % [_passed, _failed])
	await process_frame
	quit(0 if _failed == 0 else 1)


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
