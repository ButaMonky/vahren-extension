# 発光の色、範囲、合成順、透明度を実際の画素で確かめる。
extends SceneTree

const Canvas := preload("res://scripts/strategy/cutscene_canvas.gd")
const Cuts := preload("res://scripts/strategy/cutscene_sample.gd")
const STAGE := Vector2i(1920, 1080)
const HALO := Vector2i(614, 450)
const BRIGHT := Color(1, 0.04, 0.02)
const DARK := Color(0.06, 0.09, 0.12)

var _viewport: SubViewport
var _canvas: Canvas
var _folder := ""
var _passed := 0
var _failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_folder = ProjectSettings.globalize_path("user://cutscene-glow-pixels-%d" % Time.get_ticks_usec())
	DirAccess.make_dir_recursive_absolute(_folder)
	var image := Image.create_empty(STAGE.x, STAGE.y, false, Image.FORMAT_RGBA8)
	image.fill(DARK)
	image.fill_rect(Rect2i(480, 380, 120, 200), BRIGHT)
	image.fill_rect(Rect2i(850, 380, 100, 200), Color(0.45, 0.1, 0.1))
	var background := _source("background", "背景", "lamp.png", image)
	var light := _glow("発光", Rect2(400, 290, 700, 500), {"strength": 180.0, "radius": 72.0, "threshold": 65.0})

	_viewport = SubViewport.new()
	_viewport.size = STAGE
	_viewport.disable_3d = true
	_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(_viewport)
	_canvas = Canvas.new()
	_canvas.size = STAGE
	_viewport.add_child(_canvas)
	if _check(not String(background.source).is_empty() and Cuts.validate(_shot([background, light])).is_empty(),
			"明るい灯りと鈍い色がある演出を用意する"):
		await _localized_light(background, light)
		await _ordering(background, light)
		await _thin_lights()
		await _transparent_child()
		if OS.get_environment("VAHREN_GLOW_BENCH") == "1":
			await _measure(background)
	_viewport.queue_free()
	await process_frame
	for file: String in DirAccess.get_files_at(_folder):
		DirAccess.remove_absolute(_folder.path_join(file))
	DirAccess.remove_absolute(_folder)
	print("演出の発光を画素で確認　成功 %d、失敗 %d" % [_passed, _failed])
	quit(int(_failed != 0))


func _localized_light(background: Dictionary, light: Dictionary) -> void:
	var baseline := await _image([background])
	var glowing := await _image([background, light])
	var original := baseline.get_pixelv(HALO)
	var spread := glowing.get_pixelv(HALO)
	_check(spread.r > original.r + 0.16 and spread.g < original.g + 0.05
		and _close(glowing.get_pixel(280, 450), baseline.get_pixel(280, 450)),
		"赤い灯りが暗い所ににじみ、外の画素は一切変わらない")
	_check(glowing.get_pixel(540, 450).r >= baseline.get_pixel(540, 450).r
		and glowing.get_pixel(540, 450).g < 0.12,
		"元の灯りの明るさを落とさず、赤の色味を保つ")
	_check(_close(glowing.get_pixel(962, 450), baseline.get_pixel(962, 450)),
		"しきい値より暗い色からはにじまない")
	var changed := light.duplicate(true)
	changed.properties.threshold = 30.0
	var brighter_threshold := await _image([background, changed])
	_check(brighter_threshold.get_pixel(962, 450).r > baseline.get_pixel(962, 450).r + 0.06,
		"しきい値を下げると鈍い赤もにじむ")

	changed = light.duplicate(true)
	changed.properties.radius = 32.0
	var narrow := await _image([background, changed])
	changed.properties.radius = 96.0
	var wide := await _image([background, changed])
	_check(_close(narrow.get_pixel(660, 450), baseline.get_pixel(660, 450))
		and wide.get_pixel(660, 450).r > narrow.get_pixel(660, 450).r + 0.05,
		"広がりを大きくしたときだけ遠い画素まで光が届く")

	changed = _glow("枠の外", Rect2(602, 290, 500, 500),
		{"strength": 180.0, "radius": 96.0, "threshold": 65.0})
	var outside := await _image([background, changed])
	_check(_close(outside.get_pixelv(HALO), original), "範囲のすぐ外の灯りを光源にしない")
	changed = _glow("縁", Rect2(400, 442, 700, 300),
		{"strength": 180.0, "radius": 72.0, "threshold": 65.0})
	var hard := await _image([background, changed])
	changed.properties.feather = 64.0
	var faded := await _image([background, changed])
	_check(hard.get_pixelv(HALO).r > faded.get_pixelv(HALO).r + 0.1
		and absf(faded.get_pixelv(HALO).r - original.r) < 0.04,
		"ぼかしで内側の縁のにじみだけを滑らかに弱める")

	changed = light.duplicate(true)
	changed.keys = {"strength": [[0.0, 0.0], [1.0, 180.0]]}
	_canvas.present(_shot([background, changed]))
	var zero := await _read()
	_check(_close(zero.get_pixelv(HALO), original) and _active_glows() == 0,
		"強さ0では画面をコピーしない")
	_canvas.seek(1.0)
	var later := await _read()
	_canvas.seek(0.2)
	await _read()
	_canvas.seek(1.0)
	var again := await _read()
	_canvas.seek(0.0)
	await _read()
	_check(later.get_pixelv(HALO).r > original.r + 0.16
		and _close(again.get_pixelv(HALO), later.get_pixelv(HALO)) and _active_glows() == 0,
		"キーを前後に動かしても同じ時刻は同じ画素になり、0に戻るとコピーを止める")
	_canvas.seek(1.0)
	var reactivated := await _read()
	_check(_close(reactivated.get_pixelv(HALO), later.get_pixelv(HALO)) and _active_glows() == 1,
		"消したあと同じ範囲を再び光らせても画面をコピーし直す")


func _ordering(background: Dictionary, light: Dictionary) -> void:
	var first := await _image([background, light])
	var second := light.duplicate(true)
	second.id = "もう一つの光"
	var stacked := await _image([background, light, second])
	_check(_active_glows() == 2 and stacked.get_pixelv(HALO).r > first.get_pixelv(HALO).r + 0.05,
		"二つの発光は帯の順に画面を重ねる")
	var gray := _track("白黒", Cuts.REGION_GRAYSCALE, {"strength": 100.0})
	gray.region = light.region.duplicate()
	var gray_only := await _image([background, gray])
	var gray_then_light := await _image([background, light, gray])
	_check(_close(gray_then_light.get_pixelv(HALO), gray_only.get_pixelv(HALO)),
		"発光は白黒にした後の画面を読み、白黒になった赤を追加で光らせない")
	_canvas.position = Vector2(300, 100)
	_canvas.size = Vector2(960, 720)
	var small_baseline := await _image([background])
	var small := await _image([background, light])
	var fitted := Vector2i(300, 190) + HALO / 2
	_check(small.get_pixelv(fitted).r > small_baseline.get_pixelv(fitted).r + 0.12
		and _close(small.get_pixel(610, 160), small_baseline.get_pixel(610, 160)),
		"移動した小さい下見でも範囲が一致し、縦の余白に光らない")
	_canvas.position = Vector2.ZERO
	_canvas.size = STAGE


# 小さな灯りからの距離が増えても、光が途切れて別の像が現れないことを確かめる。
func _thin_lights() -> void:
	var image := Image.create_empty(STAGE.x, STAGE.y, false, Image.FORMAT_RGBA8)
	image.fill(DARK)
	image.fill_rect(Rect2i(480, 400, 3, 3), Color.RED)
	image.fill_rect(Rect2i(880, 400, 8, 8), Color.GREEN)
	var background := _source("background", "小さな灯り", "small-lights.png", image)
	var light := _glow("広い光", Rect2(360, 250, 740, 500),
		{"strength": 220.0, "radius": 96.0, "threshold": 85.0})
	var plain := await _image([background])
	var after := await _image([background, light])
	var base := plain.get_pixel(460, 410)
	var continuous_red := true
	var previous_red := 1.0
	var continuous_green := true
	var previous_green := 1.0
	for distance in range(10, 81, 2):
		var red := after.get_pixel(481 + distance, 401).r
		var green := after.get_pixel(883, 403 + distance).g
		continuous_red = continuous_red and red > base.r + 0.011 and red <= previous_red + 0.008
		continuous_green = continuous_green and green > base.g + 0.011 and green <= previous_green + 0.008
		previous_red = red
		previous_green = green
	_check(continuous_red and continuous_green
		and _close(after.get_pixel(598, 401), base) and _close(after.get_pixel(883, 520), base),
		"半径96でも3・8ピクセルの灯りが連続して薄くなり、離れた所に余分な像が出ない")

	var dark := Image.create_empty(4, 4, false, Image.FORMAT_RGBA8)
	dark.fill(DARK)
	background = _source("background", "暗い場面", "dark.png", dark)
	var caption := _track("字幕", "caption", {"x": 685.0, "y": 470.0, "text": "灯りを見て"})
	plain = await _image([background, caption])
	after = await _image([background, caption, light])
	_check(plain.get_data() == after.get_data(), "発光は後から描く字幕へは掛からない")


func _transparent_child() -> void:
	var blue := Image.create_empty(4, 4, false, Image.FORMAT_RGBA8)
	blue.fill(Color.BLUE)
	var parent := _source("background", "青い親", "blue.png", blue)
	var red := Image.create_empty(200, 200, false, Image.FORMAT_RGBA8)
	red.fill(Color.RED)
	var actor := _source("portrait", "赤い子", "red.png", red)
	actor.properties = {"x": 500.0, "y": 570.0, "scale": 1.0, "opacity": 0.5}
	actor.keys = {"x": [[0.0, 500.0], [1.0, 900.0]]}
	var glow := _glow("子の光", Rect2(280, 250, 520, 450),
		{"strength": 220.0, "radius": 72.0, "threshold": 65.0})
	var nested := _track("子の演出", Cuts.COMPOSITION, {})
	nested.shot = _shot([actor, glow])
	var output := await _image([parent, nested])
	var halo := output.get_pixelv(HALO)
	_check(halo.r > 0.1 and halo.g < 0.012 and absf(halo.r + halo.b - 1.0) < 0.02
		and _close(output.get_pixel(790, 450), Color.BLUE),
		"透明な子画面の光は青い親に赤だけで重なり、透明な部分を黒くしない")
	_canvas.seek(1.0)
	var moved := await _read()
	_canvas.seek(0.0)
	var returned := await _read()
	_check(_close(moved.get_pixelv(HALO), Color.BLUE) and _close(returned.get_pixelv(HALO), halo),
		"子で光源を動かして巻き戻しても、ぼかしに古い画面が残らない")


func _active_glows() -> int:
	var count := 0
	for item: Dictionary in _canvas._glows:
		if item.copy.copy_mode == BackBufferCopy.COPY_MODE_RECT and item.display.visible:
			count += 1
	return count


func _measure(background: Dictionary) -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var moving_camera := OS.get_environment("VAHREN_GLOW_BENCH_CAMERA") == "1"
	for full in [false, true]:
		await _measure_regions(background, full, moving_camera)


func _measure_regions(background: Dictionary, full: bool, moving_camera: bool) -> void:
	for count in [0, 1, 4]:
		var tracks := [background]
		if moving_camera:
			var camera := _track("測定のカメラ", "camera", {"zoom": 1.12})
			camera.keys = {"x": [[0.0, 900.0], [3.0, 1020.0]]}
			tracks.append(camera)
		for i in count:
			var box := Rect2(Vector2.ZERO, STAGE) if full else Rect2(120 + 300 * i, 260 + 100 * (i % 2), 680, 460)
			var band := _glow("測定の帯%d" % i, box,
				{"radius": 42.0 + i * 2.0, "threshold": 60.0 + i})
			band.keys = {"strength": [[0.0, 80.0], [3.0, 220.0]]}
			tracks.append(band)
		_canvas.present(_shot(tracks))
		for i in 12:
			_canvas.seek(float(i) / 30.0)
			await RenderingServer.frame_post_draw
		var times: Array[float] = []
		for i in 36:
			var start := Time.get_ticks_usec()
			_canvas.seek(float(i + 15) / 30.0)
			await RenderingServer.frame_post_draw
			times.append(float(Time.get_ticks_usec() - start) / 1000.0)
		times.sort()
		print("%sの発光 %d 本、36 フレーム、中央値 %.3f ms、95 パーセンタイル %.3f ms" % ["全画面" if full else "680×460", count, times[18], times[34]])


func _track(id: String, kind: String, values: Dictionary) -> Dictionary:
	return {"id": id, "kind": kind, "start": 0.0, "end": 6.0, "properties": values}


func _glow(id: String, box: Rect2, values: Dictionary) -> Dictionary:
	var value := _track(id, Cuts.REGION_GLOW, {"strength": 100.0, "radius": 24.0, "threshold": 65.0, "feather": 0.0})
	value.properties.merge(values, true)
	value.region = {"x": box.position.x, "y": box.position.y, "width": box.size.x, "height": box.size.y}
	return value


func _source(kind: String, id: String, file: String, image: Image) -> Dictionary:
	var value := _track(id, kind, {})
	var path := _folder.path_join(file)
	value.source = path if image.save_png(path) == OK else ""
	return value


func _shot(tracks: Array) -> Dictionary:
	return {"duration": 6.0, "tracks": tracks}


func _image(tracks: Array) -> Image:
	_canvas.present(_shot(tracks))
	return await _read()


func _read() -> Image:
	await process_frame
	await RenderingServer.frame_post_draw
	return _viewport.get_texture().get_image()


func _close(a: Color, b: Color) -> bool:
	return absf(a.r - b.r) < 0.012 and absf(a.g - b.g) < 0.012 and absf(a.b - b.b) < 0.012 and absf(a.a - b.a) < 0.012


func _check(ok: bool, label: String) -> bool:
	if ok:
		_passed += 1
	else:
		_failed += 1
		print("NG: " + label)
	return ok
