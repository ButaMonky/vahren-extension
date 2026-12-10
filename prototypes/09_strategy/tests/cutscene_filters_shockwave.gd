# #868：衝撃波（輪が広がりながら後ろの絵をゆがめる）とディスプレイスメントマップ。
# 画面ありで動かす：xvfb-run -a -s "-screen 0 1920x1080x24" godot --path . --script res://tests/cutscene_filters_shockwave.gd
extends SceneTree

const Filters := preload("res://scripts/strategy/cutscene_filters.gd")
const OUT := "user://cutscene_filters"
const W := 480
const H := 270

var _passed := 0
var _failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	var grid := ImageTexture.create_from_image(_grid())
	var original := grid.get_image()
	var c := Vector2(W, H) * 0.5

	var none := await _apply(grid, [{"type": "shockwave", "properties": {"strength": 0}}])
	_check(none.get_data() == original.get_data(), "衝撃波：強さ 0 なら元の絵のまま")

	var wave := [{"type": "shockwave", "properties": {"radius": 100, "width": 30, "strength": 15}}]
	var warped := await _apply(grid, wave)
	var changed_ring := 0
	var changed_outside := 0
	for i in 72:
		var a := TAU * i / 72.0
		for r in [20, 40, 60, 140, 170]:
			if _differs(warped, original, c + Vector2(cos(a), sin(a)) * r):
				changed_outside += 1
		for r in range(90, 111, 4):
			if _differs(warped, original, c + Vector2(cos(a), sin(a)) * r):
				changed_ring += 1
	_check(changed_ring > 20, "衝撃波：輪の中の画素がずれる（%d）" % changed_ring)
	_check(changed_outside == 0, "衝撃波：輪の内側と外側は変わらない（%d）" % changed_outside)

	var line := Image.create(W, H, false, Image.FORMAT_RGBA8)
	line.fill(Color.BLACK)
	for y in H:
		for x in range(int(c.x) + 98, int(c.x) + 101):
			line.set_pixel(x, y, Color.WHITE)
	var pushed := await _apply(ImageTexture.create_from_image(line), wave)
	_check(_row_center(pushed, int(c.y)) > c.x + 101.0, "衝撃波：輪にかかった線は外へ押し出される（%.1f）" % (_row_center(pushed, int(c.y)) - c.x))
	var mono := true
	for x in range(int(c.x) + 85, int(c.x) + 120):
		var p := pushed.get_pixel(x, int(c.y))
		mono = mono and absf(p.r - p.g) < 0.02 and absf(p.g - p.b) < 0.02
	_check(mono, "衝撃波：色ずれ 0 なら赤・緑・青が同じだけずれる")
	var split := await _apply(ImageTexture.create_from_image(line), [{"type": "shockwave", "properties": {"radius": 100, "width": 30, "strength": 15, "chroma": 4}}])
	var colored := false
	for x in range(int(c.x) + 85, int(c.x) + 125):
		var p := split.get_pixel(x, int(c.y))
		colored = colored or absf(p.r - p.b) > 0.3
	_check(colored, "衝撃波：色ずれを付けると赤と青がずれる")
	var glow := await _apply(ImageTexture.create_from_image(line), [{"type": "shockwave", "properties": {"radius": 100, "width": 30, "strength": 0, "brightness": 50}}])
	_check(glow.get_pixel(int(c.x) - 100, int(c.y)).r > 0.3, "衝撃波：明るさを足すと輪が光る")

	var keyed := [{"type": "shockwave", "properties": {"width": 30, "strength": 15},
		"keys": {"radius": [[0.0, 20, "linear"], [1.0, 200, "linear"]]}}]
	var chain := Filters.new()
	root.add_child(chain)
	chain.setup(grid, keyed)
	chain.update(0.0)
	await _frames()
	var early := chain.output.get_image()
	chain.update(1.0)
	await _frames()
	var late := chain.output.get_image()
	_check(_ring_changes(early, original, c, 8, 32) > 10 and _ring_changes(early, original, c, 185, 215) == 0, "キー：始めは中心の近くだけゆがむ")
	_check(_ring_changes(late, original, c, 185, 215) > 10 and _ring_changes(late, original, c, 8, 32) == 0, "キー：半径を広げると輪が外へ移る")
	# 見本：時間を変えた4コマ（広がりながら弱まる）。
	var demo := [{"type": "shockwave", "properties": {"width": 60, "blur": 70, "chroma": 5, "brightness": 25, "falloff": 70},
		"keys": {"radius": [[0.0, 10, "linear"], [1.0, 300, "linear"]], "strength": [[0.0, 28, "linear"], [1.0, 6, "linear"]]}}]
	var bg := ImageTexture.create_from_image(_sample_background())
	chain.setup(bg, demo)
	var sheet := Image.create(W * 2, H * 2, false, Image.FORMAT_RGBA8)
	var times := [0.1, 0.3, 0.5, 0.7]
	for i in times.size():
		chain.update(times[i])
		await _frames()
		var frame := chain.output.get_image()
		frame.convert(Image.FORMAT_RGBA8)
		sheet.blit_rect(frame, Rect2i(Vector2i.ZERO, Vector2i(W, H)), Vector2i((i % 2) * W, (i / 2) * H))
	sheet.save_png(OUT.path_join("shockwave_frames.png"))
	chain.queue_free()

	var flat_map := [{"type": "displacement_map", "properties": {"mode": "luma", "amount_x": 10, "amount_y": 0,
		"filters": [{"type": "fill", "properties": {"color": "#808080ff"}}]}}]
	var flat := await _apply(ImageTexture.create_from_image(line), flat_map)
	_check(absf(_row_center(flat, 40) - (c.x + 99.0)) < 0.5, "ディスプレイスメント：明るさ 50% の元ならずれない")
	var white_map := [{"type": "displacement_map", "properties": {"mode": "luma", "amount_x": 10, "amount_y": 0,
		"filters": [{"type": "fill", "properties": {"color": "#ffffffff"}}]}}]
	var shifted := await _apply(ImageTexture.create_from_image(line), white_map)
	_check(absf(_row_center(shifted, 40) - (c.x + 99.0 + 10.0)) < 1.5, "ディスプレイスメント：白い元で右へ 10px ずれる（%.1f）" % (_row_center(shifted, 40) - c.x - 99.0))
	var gradient_flat := await _apply(grid, [{"type": "displacement_map", "properties": {"mode": "gradient", "filters": [{"type": "fill", "properties": {"color": "#ffffffff"}}]}}])
	_check(not _differs(gradient_flat, original, c + Vector2(13, 7)), "ディスプレイスメント（傾き）：平らな元ならずれない")
	_check(Filters.validate([{"type": "displacement_map", "properties": {"filters": [{"type": "magic"}]}}]).begins_with("ずらしの元の中"), "検査：ずらしの元の手順も調べる")
	_check(Filters.validate([{"type": "shockwave", "properties": {"strength": -40, "brightness": 30}}]) == "", "検査：内へ引く（強さが負）も通る")

	print("衝撃波　成功 %d、失敗 %d（絵：%s）" % [_passed, _failed, ProjectSettings.globalize_path(OUT)])
	await process_frame
	quit(0 if _failed == 0 else 1)


func _apply(source: Texture2D, filters: Array) -> Image:
	var chain := Filters.new()
	root.add_child(chain)
	chain.setup(source, filters)
	await _frames()
	var image := chain.output.get_image()
	chain.queue_free()
	return image


func _frames() -> void:
	for i in 4:
		await process_frame


func _differs(a: Image, b: Image, p: Vector2) -> bool:
	var q := Vector2i(p.round())
	if q.x < 0 or q.y < 0 or q.x >= W or q.y >= H:
		return false
	var x := a.get_pixelv(q)
	var y := b.get_pixelv(q)
	return absf(x.r - y.r) + absf(x.g - y.g) + absf(x.b - y.b) > 0.05


func _ring_changes(a: Image, b: Image, center: Vector2, r0: int, r1: int) -> int:
	var n := 0
	for i in 72:
		var ang := TAU * i / 72.0
		for r in range(r0, r1 + 1, 3):
			if _differs(a, b, center + Vector2(cos(ang), sin(ang)) * r):
				n += 1
	return n


func _row_center(image: Image, y: int) -> float:
	var sum := 0.0
	var weight := 0.0
	for x in W:
		var v := image.get_pixel(x, y).g
		sum += x * v
		weight += v
	return sum / maxf(weight, 0.001)


# 自作の格子（細かい線と色の帯で、ゆがみが見えやすい）。
func _grid() -> Image:
	var image := Image.create(W, H, false, Image.FORMAT_RGBA8)
	for y in H:
		for x in W:
			var on := x % 12 == 0 or y % 12 == 0
			var tint := Color.from_hsv(float(x) / W, 0.5, 0.35)
			image.set_pixel(x, y, Color(0.95, 0.95, 0.95) if on else tint)
	return image


# 見本の背景：夕方の空のグラデーション、太陽、地平線、格子の床（自作）。
func _sample_background() -> Image:
	var image := Image.create(W, H, false, Image.FORMAT_RGBA8)
	var horizon := int(H * 0.62)
	for y in H:
		for x in W:
			var col: Color
			if y < horizon:
				var t := float(y) / horizon
				col = Color("#2a1b4a").lerp(Color("#f0905a"), t)
				var d := Vector2(x, y).distance_to(Vector2(W * 0.5, horizon - 30))
				if d < 34:
					col = Color("#ffe7a0")
			else:
				var depth := float(y - horizon) / (H - horizon)
				col = Color("#1a1030").lerp(Color("#3a2050"), depth)
				var fx := (x - W * 0.5) / (0.2 + depth * 3.0)
				if absf(fmod(fx, 24.0)) < 1.2 or fmod((depth * 10.0) * (depth * 10.0), 3.0) < 0.15:
					col = Color("#ff4fd8")
			image.set_pixel(x, y, col)
	return image


func _check(ok: bool, label: String) -> bool:
	if ok:
		_passed += 1
		print("  ok  ", label)
	else:
		_failed += 1
		print("  NG  ", label)
	return ok
