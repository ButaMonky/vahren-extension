# 粒ごとの範囲を作り、同じ種と時刻の画素を移設後の戦略・戦闘で照合する。
extends "res://tests/editor_cutscene_compositions.gd"

const Cuts := preload("res://scripts/strategy/cutscene_sample.gd")
const CENTRE := FOCUS + Vector2(-120, 0)
const PROBE_EDGE := OUTSIDE + Vector2(36, 0)
const AGE := 0.75
var _configured := false
var _checks: Array[Vector2] = []
var _reference: Array[Color] = []


func _author(source: String) -> bool:
	if not await super._author(source):
		return false
	var doc := Editor.Document.new()
	if not _check(doc.open(source.path_join(SOURCE)) == OK, "粒子を置く既存作品を開く"):
		return false
	var shot: Dictionary = doc.data.events[1].nodes[0].shot
	shot.tracks[0].properties.opacity = 0.0
	var png := Image.create_empty(24, 24, false, Image.FORMAT_RGBA8)
	png.fill_rect(Rect2i(1, 1, 22, 22), Color("#ffb939ff"))
	var sprite: Dictionary = Cuts.ParticleSprites.pack_png(png.save_png_to_buffer(), Vector2(0.5, 0.5)).sprite
	shot.tracks.append(_spark("embers", CENTRE, sprite, 180.0, 12))
	shot.tracks.append(_spark("size_probe", OUTSIDE, sprite, 0.0, 1, 56.0))
	var editor := Editor.new()
	editor.initial_data = doc.data
	root.add_child(editor)
	if not _check(_press(editor, "イベントを作る"), "通常の制作画面で粒子帯を編集する"):
		editor.queue_free()
		return false
	var events = editor.get_child(editor.get_child_count() - 1)
	events.select_event(1)
	var workbench: Control = events._shot
	workbench.select_track(3)
	workbench.seek(AGE)
	await process_frame
	var emitter: Dictionary = workbench._current().emitter
	var legacy := await _crop(workbench._canvas)
	emitter.variation = {"speed": [0, 0], "lifetime": [0, 0], "size": [0, 0]}
	workbench._changed("明示したゼロを比較")
	var neutral := await _crop(workbench._canvas)
	_check(legacy.get_data() == neutral.get_data(), "省略した従来作とゼロを保存した作の画素が完全一致")
	if not _check(_set_range(workbench, "speed", -55, 90) and _set_range(workbench, "lifetime", -40, 75)
		and _set_range(workbench, "size", -45, 85), "制作画面で初速、寿命、初期サイズの最小と最大を決める"):
		editor.queue_free()
		return false
	var sampled: Dictionary = Cuts.sample(workbench.shot, AGE).particles[0]
	var dots := Cuts.particle_points(sampled)
	var world_x: Array[float] = []
	for dot: Vector3 in dots:
		world_x.append(dot.x)
	_checks = [PROBE_EDGE, FOCUS + Vector2(250, 120), SECOND]
	for i: int in [0, 2, 5, 8, 10]:
		if i < dots.size():
			_checks.append(Vector2(dots[i].x, dots[i].y))
	_check(dots.size() == 12 and world_x.max() - world_x.min() > 80.0, "同時に出る12粒の軌跡が異なる")
	var varied := await _crop(workbench._canvas)
	_check(legacy.get_data() != varied.get_data(), "三つの範囲が現在時刻の下見の画素に出る")
	workbench.select_track(4)
	var small := await _pixel(workbench._canvas, PROBE_EDGE)
	_set_range(workbench, "size", 80, 80)
	var large := await _pixel(workbench._canvas, PROBE_EDGE)
	_check(large.r > small.r + 0.55 and _gold(large), "速度と寿命を変えず初期サイズだけ広げると外側にも絵が出る")
	var capture := OS.get_environment("VAHREN_PARTICLE_VARIATION_CAPTURE")
	if not capture.is_empty():
		workbench.select_track(3)
		await process_frame
		var field := workbench.find_child("ParticleVariation_speed_min", true, false) as Control
		var container: Node = field
		while container != null and not container is ScrollContainer:
			container = container.get_parent()
		if container is ScrollContainer:
			container.ensure_control_visible(field)
		await process_frame
		await RenderingServer.frame_post_draw
		var image := root.get_texture().get_image()
		_check(image.save_png(capture) == OK, "粒子の範囲を設定した実画面を保存")
		print("粒のばらつきの描画寸法 %s" % str(image.get_size()))
	workbench.select_track(3)
	_check(_select_varied_birth(workbench, sampled), "選んだ粒の初期サイズが寿命の下見でも使われる")
	events.select_event(0)
	workbench.seek(1.3)
	_scrub(workbench._timeline, 1.3, AGE)
	_reference = await _colors(workbench._canvas)
	_configured = true
	var visual := _check(_active_pixels(_reference), "巻き戻した子画面に広がった火の粉と大きい粒が出る")
	_check(editor.doc.save(source.path_join(SOURCE)) == OK, "制作した範囲と見た目の種を保存")
	var reopened := Editor.Document.new()
	var opened := reopened.open(source.path_join(SOURCE)) == OK
	if opened:
		var reloaded: Dictionary = reopened.data.events[1].nodes[0].shot.tracks[3].emitter
		opened = reloaded.seed == 371 and reloaded.variation.speed == [-55.0, 90.0] \
			and reloaded.variation.lifetime == [-40.0, 75.0] and reloaded.variation.size == [-45.0, 85.0]
	_check(opened, "三つの範囲と種が作業ファイルの再読込で戻る")
	editor.queue_free()
	await process_frame
	return visual


func _spark(id: String, at: Vector2, art: Dictionary, speed: float, count: int, size := 35.0) -> Dictionary:
	var emitter := Cuts.EMITTER_DEFAULT.duplicate(true)
	emitter.merge({"sprite": art, "continuous": false, "bursts": [[0, count]], "lifetime": 1.5,
		"speed": speed, "angle": 90.0, "spread": 12.0, "gravity": 0.0, "seed": 371,
		"lifetime_curves": {"opacity": [[0.0, 100.0], [1.0, 100.0]]}}, true)
	return {"id": id, "kind": "particle", "start": 0.0, "end": 2.0, "emitter": emitter,
		"properties": {"x": at.x, "y": at.y, "size": size}}


func _set_range(editor: Control, id: String, lo: float, hi: float) -> bool:
	var min_name := "ParticleVariation_%s_min" % id
	if editor.find_child(min_name, true, false) == null:
		for button: Button in editor._fields.find_children("*", "Button", true, false):
			if button.text.contains("素材と時間"):
				button.pressed.emit()
				break
	var lower := editor.find_child(min_name, true, false) as SpinBox
	var upper := editor.find_child("ParticleVariation_%s_max" % id, true, false) as SpinBox
	if lower == null or upper == null:
		return false
	lower.value = lo
	upper.value = hi
	return editor._current().emitter.variation[id] == [lo, hi]


func _select_varied_birth(editor: Control, sampled: Dictionary) -> bool:
	if editor.find_child("ParticleLifetimeBirth", true, false) == null:
		for button: Button in editor._fields.find_children("*", "Button", true, false):
			if button.text.contains("粒の寿命の曲線"):
				button.pressed.emit()
				break
	var picker := editor.find_child("ParticleLifetimeBirth", true, false) as OptionButton
	var panel: Control = editor.find_child("ParticleLifetimeEditor", true, false)
	if picker == null or panel == null or picker.item_count < 2:
		return false
	var sizes: Array[float] = []
	Cuts.particle_points(sampled, null, null, sizes)
	if sizes.size() < 2:
		return false
	for i in 2:
		picker.select(i)
		picker.item_selected.emit(i)
		if not is_equal_approx(panel._preview._diameter, 35.0 * 0.25 * sizes[i]):
			return false
	return not is_equal_approx(sizes[0], sizes[1])


func _play_story() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 100
	root.add_child(layer)
	var player := Player.new()
	player.project = _received
	layer.add_child(player)
	if _check(player.begin(_received.events[0], {}), "移設先の戦略演出を開始"):
		player.set_process(false)
		var canvas: Control = player._canvas
		canvas.seek(AGE, true)
		_check(await _picture(canvas, true), "移設先で制作画面と同じ画素を表示")
		canvas.seek(2.3)
		_check(await _picture(canvas, false, false), "帯が終われば火の粉が消える")
		canvas.seek(AGE)
		_check(await _picture(canvas, true), "逆シークでも明るさと位置が再現される")
	layer.queue_free()
	await process_frame


func _picture(canvas: Control, grandchild: bool, child := true) -> bool:
	if not _configured:
		return await super._picture(canvas, grandchild, child)
	var colors := await _colors(canvas)
	if child and not _active_pixels(colors):
		return false
	for i in colors.size():
		var target := _reference[i] if child else BACK
		if not _close(colors[i], target):
			print("画素%d %s ／ %s" % [i, colors[i], target])
			return false
	return true


func _colors(canvas: Control) -> Array[Color]:
	await process_frame
	await RenderingServer.frame_post_draw
	var transform: Transform2D = canvas.get_global_transform_with_canvas() * canvas._stage_view()
	var image := root.get_texture().get_image()
	var colors: Array[Color] = []
	for point: Vector2 in _checks:
		colors.append(image.get_pixelv(Vector2i(transform * point)))
	return colors


func _crop(canvas: Control) -> Image:
	await process_frame
	await RenderingServer.frame_post_draw
	var transform: Transform2D = canvas.get_global_transform_with_canvas() * canvas._stage_view()
	return root.get_texture().get_image().get_region(Rect2i(transform * Rect2(Vector2(310, 240), Vector2(580, 370))))


func _active_pixels(colors: Array[Color]) -> bool:
	if colors.size() != 8 or not _gold(colors[0]) or not _close(colors[1], BACK) or not _close(colors[2], GREEN):
		return false
	for i in range(3, colors.size()):
		if not _gold(colors[i]):
			return false
	return true


func _gold(value: Color) -> bool:
	return value.r > 0.80 and value.g > 0.58 and value.b < 0.30


func _close(a: Color, b: Color) -> bool:
	return absf(a.r - b.r) < 0.045 and absf(a.g - b.g) < 0.045 and absf(a.b - b.b) < 0.045
