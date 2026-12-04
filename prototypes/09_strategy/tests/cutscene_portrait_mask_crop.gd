# 複数の立ち絵を従来の全面描画と比べ、マスクの画素と描画面積を確認する。
extends SceneTree

const Canvas := preload("res://scripts/strategy/cutscene_canvas.gd")
const STAGE := Vector2i(1920, 1080)

class FullCanvas extends "res://scripts/strategy/cutscene_canvas.gd":
	func _portrait_surface_rect(_frame: Dictionary, resolution: Vector2i) -> Rect2i:
		return Rect2i(Vector2i.ZERO, resolution)

var _passed := 0
var _failed := 0
var _viewport: SubViewport
var _portrait: Texture2D
var _matte: Texture2D


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var image := Image.create_empty(120, 180, false, Image.FORMAT_RGBA8)
	image.fill(Color.TRANSPARENT)
	image.fill_rect(Rect2i(3, 1, 114, 176), Color(0.8, 0.2, 0.1, 0.9))
	image.fill_rect(Rect2i(15, 22, 90, 54), Color(0.2, 0.5, 1.0, 0.6))
	image.fill_rect(Rect2i(15, 110, 45, 65), Color.TRANSPARENT)
	_portrait = ImageTexture.create_from_image(image)
	var matte := Image.create_empty(64, 64, false, Image.FORMAT_RGBA8)
	matte.fill(Color(1, 1, 1, 0.25))
	matte.fill_rect(Rect2i(12, 8, 40, 42), Color.WHITE)
	_matte = ImageTexture.create_from_image(matte)

	_viewport = SubViewport.new()
	_viewport.size = STAGE
	_viewport.disable_3d = true
	_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(_viewport)
	var base := _attach(FullCanvas.new())
	var cropped := _attach(Canvas.new())
	var headless := DisplayServer.get_name() == "headless"
	for resolution in [STAGE, Vector2i(1366, 768)]:
		var aligned: bool = resolution == STAGE
		_viewport.size = resolution
		for canvas in [base, cropped]:
			canvas.size = resolution
			canvas.present(_shot())
			canvas._textures["square.png"] = _portrait
			canvas._textures["matte.png"] = _matte
		for at: float in [0.0, 0.75, 1.5, 0.2]:
			base.seek(at)
			cropped.seek(at)
			var full_area := _area(base)
			var crop_area := _area(cropped)
			var correct_area := crop_area < full_area / 12.0 if aligned else crop_area == full_area
			_check(base._portrait_outputs.size() == 4 and cropped._portrait_outputs.size() == 4
				and crop_area > 0 and correct_area,
				"画素が揃う画面だけ描画面積を減らす %s %.2fs（%d / %d px）" % [resolution, at, crop_area, full_area])
			if not headless:
				await _same_pixels(base, cropped, "%s %.2fs" % [resolution, at], not aligned)
		for canvas in [base, cropped]:
			canvas.set_camera_overview(Transform2D(0.0, Vector2(0.8, 0.8), 0.0, Vector2(92, 30)))
		_check(_area(base) == _area(cropped), "下見のカメラは全面を使う %s" % resolution)
		if not headless:
			await _same_pixels(base, cropped, "%s 下見のカメラ" % resolution, true)
		for canvas in [base, cropped]:
			canvas.set_camera_overview(null)
	if not headless and OS.get_environment("VAHREN_PORTRAIT_CROP_BENCH") == "1":
		await _benchmark(base, cropped)
	await _fallbacks(base, cropped, headless)
	await _placement_fallbacks(base, cropped, headless)
	_viewport.queue_free()
	await process_frame
	print("立ち絵のマスク描画面　成功 %d、失敗 %d" % [_passed, _failed])
	quit(int(_failed != 0))


func _attach(canvas: Canvas) -> Canvas:
	_viewport.add_child(canvas)
	return canvas


func _shot() -> Dictionary:
	var tracks := [
		{"id": "camera", "kind": "camera", "start": 0.0, "end": 2.0,
		 "keys": {"x": [[0.0, 960.0], [2.0, 983.0]], "zoom": [[0.0, 1.0], [2.0, 1.18]]}},
	]
	for i in 4:
		var x: float = [24.5, 940.25, 982.75, 1891.5][i]
		var y: float = [213.5, 600.25, 632.75, 1078.5][i]
		var mask := {"kind": ["rectangle", "ellipse", "png_alpha", "ellipse"][i],
			"x": floorf(x) - 41.0, "y": floorf(y) - 147.0, "width": 96.0, "height": 180.0,
			"feather": 0.0 if i == 0 else 12.0, "invert": i == 3}
		if i == 2:
			mask.source = "matte.png"
		tracks.append({"id": "portrait%d" % i, "kind": "portrait", "source": "square.png",
			"start": 0.0, "end": 2.0, "mask": mask,
			"properties": {"x": x, "y": y, "scale": 1.0, "rotation": 17.0 * i, "opacity": 0.83},
			"keys": {"x": [[0.0, x], [2.0, x - 20.0 if i == 0 else x + 20.0]],
				"scale": [[0.0, 1.0], [2.0, 1.18]]}})
	return {"duration": 2.0, "tracks": tracks}


func _area(canvas: Canvas) -> int:
	var pixels := 0
	for entry: Dictionary in canvas._portrait_outputs.values():
		var surface: SubViewport = entry.surface
		pixels += surface.size.x * surface.size.y
	return pixels


func _fallbacks(base: Canvas, cropped: Canvas, headless: bool) -> void:
	_viewport.size = STAGE
	base.size = STAGE
	cropped.size = STAGE
	var shot := _shot()
	shot.tracks[1].frame = {"mode": "open_top", "x": 0.0, "y": 135.0, "width": 90.0, "height": 82.0}
	shot.tracks[2].blend = "multiply"
	shot.tracks[3].mask.x += 0.5
	shot.tracks[4].mask.feather = 0.0
	for canvas in [base, cropped]:
		canvas.present(shot)
		canvas._textures["square.png"] = _portrait
		canvas._textures["matte.png"] = _matte
		canvas.seek(0.2)
	var full: Vector2i = base._portrait_outputs.portrait0.surface.size
	_check(cropped._portrait_outputs.portrait0.surface.size == full, "上にはみ出す枠には従来の描画面を使う")
	_check(cropped._portrait_outputs.portrait1.surface.size == full, "特殊合成には従来の描画面を使う")
	_check(cropped._portrait_outputs.portrait2.surface.size == full, "PNGの境界が画素の中央にあるときは全面を使う")
	_check(cropped._portrait_outputs.portrait3.surface.size == full, "硬い楕円には従来の描画面を使う")
	if not headless:
		await _same_pixels(base, cropped, "枠のはみ出し・特殊合成・硬い境界を含む", true)
	shot = _shot()
	shot.tracks[1].mask.x += 0.5
	for canvas in [base, cropped]:
		canvas.present(shot)
		canvas._textures["square.png"] = _portrait
		canvas._textures["matte.png"] = _matte
		canvas.seek(0.2)
	_check(cropped._portrait_outputs.portrait0.surface.size == full, "硬い四角の境界が画素中心にあるときは全面を使う")
	if not headless:
		await _same_pixels(base, cropped, "硬い四角の境界が画素中心にある")


func _placement_fallbacks(base: Canvas, cropped: Canvas, headless: bool) -> void:
	for nested: bool in [false, true]:
		for canvas in [base, cropped]:
			canvas._inside_composition = nested
			canvas.size = STAGE if nested else Vector2(1880, 1080)
			canvas.seek(0.15)
		var label := "入れ子の舞台" if nested else "余白のある舞台"
		_check(_area(base) == _area(cropped), label + "は全面を使う")
		if not headless:
			await _same_pixels(base, cropped, label, true)


func _same_pixels(base: Canvas, cropped: Canvas, label: String, exact := false) -> void:
	var expected := await _read(base, cropped)
	var actual := await _read(cropped, base)
	var source := expected.get_data()
	var crop := actual.get_data()
	var maximum := 0
	var different := 0
	var coverage := 0
	var stride := expected.get_width() * 4
	for start in range(0, source.size(), stride):
		if source.slice(start, start + stride) == crop.slice(start, start + stride):
			continue
		for at in range(start, start + stride, 4):
			var delta := maxi(absi(source[at] - crop[at]), maxi(absi(source[at + 1] - crop[at + 1]),
				maxi(absi(source[at + 2] - crop[at + 2]), absi(source[at + 3] - crop[at + 3]))))
			if delta > 0:
				maximum = maxi(maximum, delta)
				different += 1
				coverage += int(_foreground(source, at) != _foreground(crop, at))
	print("画素 %s 最大差=%d/255 差がある画素=%d 輪郭差=%d" % [label, maximum, different, coverage])
	_check(coverage == 0 and maximum <= (0 if exact else 2), "画素領域と色を保つ %s" % label)


func _foreground(bytes: PackedByteArray, at: int) -> bool:
	return bytes[at] != 16 or bytes[at + 1] != 23 or bytes[at + 2] != 31 or bytes[at + 3] != 255


func _read(canvas: Canvas, other: Canvas) -> Image:
	other.hide()
	canvas.show()
	await process_frame
	await RenderingServer.frame_post_draw
	return _viewport.get_texture().get_image()


func _benchmark(base: Canvas, cropped: Canvas) -> void:
	_viewport.size = STAGE
	var totals := [[], []]
	for pass_index in 4:
		for offset in 2:
			var index := (pass_index + offset) % 2
			var canvas: Canvas = [base, cropped][index]
			var other: Canvas = [cropped, base][index]
			canvas.size = STAGE
			await _read(canvas, other)
			for i in 114:
				var started := Time.get_ticks_usec()
				canvas.seek(float(i) / 60.0)
				await process_frame
				await RenderingServer.frame_post_draw
				if i >= 24:
					totals[index].append((Time.get_ticks_usec() - started) / 1000.0)
	for i in 2:
		var samples: Array = totals[i]
		samples.sort()
		print("立ち絵面 1920×1080 %s n=%d median=%.3f ms p95=%.3f ms %d px" % [
			["全面", "切り出し"][i], samples.size(), samples[samples.size() / 2],
			samples[ceili(samples.size() * 0.95) - 1], _area([base, cropped][i])])


func _check(ok: bool, label: String) -> void:
	if ok:
		_passed += 1
	else:
		_failed += 1
		print("NG: " + label)
