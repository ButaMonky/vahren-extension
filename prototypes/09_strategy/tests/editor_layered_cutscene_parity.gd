extends "res://tests/check_battle_cutscene.gd"

const Workbench := preload("res://scripts/strategy/cutscene_editor.gd")
const Playback := preload("res://scripts/strategy/scenario_event_view.gd")
const AT := 0.5
const POINTS := [Vector2(480, 380), Vector2(420, 510), Vector2(1280, 410), Vector2(1100, 410), Vector2(920, 525), Vector2(570, 385)]

var _author_pixels: Array[Color] = []


func _make_source(folder: String) -> bool:
	if not super._make_source(folder):
		return false
	for swatch in [["stage", 16, 9, Color("#202432")], ["orange", 240, 320, Color("#ff7026")],
		["green", 280, 300, Color("#39d675")], ["lamp", 225, 280, Color("#cd9742")]]:
		var image := Image.create_empty(swatch[1], swatch[2], false, Image.FORMAT_RGBA8)
		image.fill(swatch[3])
		if swatch[0] == "lamp":
			for x in range(0, 225, 30):
				image.fill_rect(Rect2i(x, 0, 10, 280), Color("#fff8ad"))
		if not _check(image.save_png(folder.path_join(swatch[0] + ".png")) == OK, "検証用の画像を保存 " + swatch[0]):
			return false
	var doc := Editor.Document.new()
	var path := folder.path_join(SOURCE)
	if not _check(doc.open(path) == OK, "検証する戦略作品を開く"):
		return false
	var shot: Dictionary = doc.data.events[0].nodes[0].shot
	var area := {"x": 800.0, "y": 400.0, "width": 250.0, "height": 320.0}
	# 一枚絵の立ち絵は X・Y が絵の中央。足元を前と同じ所に置くため、y は絵の高さ×拡大率÷2 だけ上げる。
	shot.tracks.append_array([
		{"id": "stage", "kind": "background", "source": "stage.png", "start": 0.0, "end": 2.0},
		{"id": "framed", "kind": "portrait", "source": "orange.png", "start": 0.0, "end": 2.0,
			"properties": {"x": 480.0, "y": 640.0 - 320.0 * 0.5, "scale": 1.0},
			"keys": {"x": [[0.0, 480.0], [1.0, 400.0]]},
			"frame": {"mode": "open_top", "x": 450.0, "y": 455.0, "width": 135.0, "height": 210.0},
			"trail": {"count": 2, "interval": 0.15, "opacity": 0.35}},
		{"id": "nested", "kind": "composition", "start": 0.0, "end": 2.0,
			"mask": {"kind": "rectangle", "x": 1150.0, "y": 200.0, "width": 430.0, "height": 460.0},
			"shot": {"duration": 2.0, "tracks": [
				{"id": "nested_art", "kind": "portrait", "source": "green.png", "start": 0.0, "end": 2.0,
					"properties": {"x": 1230.0, "y": 620.0 - 300.0 * 0.5, "scale": 1.0}},
				{"id": "nested_color", "kind": "region_grayscale", "start": 0.0, "end": 2.0,
					"region": {"x": 1170.0, "y": 330.0, "width": 165.0, "height": 200.0},
					"properties": {"strength": 100.0}}]}},
		{"id": "lamp", "kind": "portrait", "source": "lamp.png", "start": 0.0, "end": 2.0,
			"properties": {"x": 930.0, "y": 700.0 - 280.0 * 0.5, "scale": 1.0}},
		{"id": "glow", "kind": "region_glow", "start": 0.2, "end": 1.5, "region": area,
			"properties": {"strength": 125.0, "threshold": 40.0}},
		{"id": "wave", "kind": "region_distortion", "start": 0.2, "end": 1.5, "region": area.duplicate(),
			"properties": {"amount": 21.0, "wavelength": 80.0, "rate": 0.7, "angle": 0.0, "feather": 0.0}},
	])
	return _check(doc.save(path) == OK and doc.open(path) == OK, "重なった演出を保存して開き直す")


func _import_into_map(folder: String, source: String) -> String:
	var doc := Editor.Document.new()
	if not _check(doc.open(source.path_join(SOURCE)) == OK, "保存した演出を下見で開く"):
		return ""
	var event: Dictionary = doc.data.events[0]
	_resolve_fixture_sources(event.nodes[0].shot, source)
	if DisplayServer.get_name() != "headless":
		root.mode = Window.MODE_WINDOWED
		root.borderless = true
		root.position = DisplayServer.screen_get_position()
		root.size = Vector2i(1920, 1080)
		await process_frame
	var bench := Workbench.new()
	root.add_child(bench)
	bench.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bench.edit_shot(event.nodes[0].shot, doc.data, event.id, event.nodes[0].id)
	bench.seek(AT)
	await _audit(bench._canvas, "編集の下見")
	bench.free()

	var player := Playback.new()
	player.project = doc.data
	root.add_child(player)
	if _check(player.begin(event, {}), "戦略のイベントを開く"):
		player.set_process(false)
		player._canvas.seek(AT)
		await _audit(player._canvas, "戦略")
	player.free()
	return await super._import_into_map(folder, source)


func _resolve_fixture_sources(shot: Dictionary, folder: String) -> void:
	for track: Dictionary in shot.tracks:
		if track.has("source"):
			track.source = folder.path_join(track.source)
		if track.has("shot"):
			_resolve_fixture_sources(track.shot, folder)


func _battle(path: String) -> void:
	var bridge := root.get_node("Bridge")
	bridge.battle_request = {"stage": {"map": path, "_attack_team": 0, "_seed": 711,
		"sides": {"0": {"role": "attack", "dir": "west"}, "1": {"role": "defend"}},
		"squads": [{"team": 0, "leader": "soldier", "x": 2, "y": 4, "facing": [1, 0], "troops": []},
			{"team": 1, "leader": "soldier", "x": 20, "y": 14, "facing": [-1, 0], "troops": []}]}}
	change_scene_to_file("res://scenes/main.tscn")
	await scene_changed
	var battle := current_scene
	battle.paused = true
	_tick_to(battle, 1.1)
	battle._process(0.0)
	var view = battle.gimmick_view
	_check(not _visible(view), "発動待ちの通常戦闘では合成を表示しない")
	_tick_to(battle, 1.7)
	battle.paused = false
	battle._process(0.0)
	if _check(_matches(view, AT), "受け取った作品の通常戦闘でLuaから演出が始まる"):
		var world: CanvasItem = battle.view
		var hud_layer: CanvasLayer = battle.hud.get_parent()
		_check(not world.visible and not hud_layer.visible, "不透明な全面演出の間は背後を描かない")
		view._cutscene.set_particle_map_projector(func(_anchor: Dictionary) -> Array: return [])
		battle._process(0.0)
		_check(world.visible and hud_layer.visible, "地図上の粒子を使う透過演出では戦場とHUDを描く")
		view._cutscene.set_particle_map_projector(Callable())
		battle._process(0.0)
		_check(not world.visible and not hud_layer.visible, "全面演出に戻ると背後を再び隠す")
		battle.set_process(false)
		battle.paused = true
		if DisplayServer.get_name() != "headless":
			var covered := await _screen()
			world.show()
			hud_layer.show()
			var complete := await _screen()
			battle._process(0.0)
			_check(covered.get_data() == complete.get_data(), "背後の描画を省いても全面演出の画素は一致する")
		await _audit(view._cutscene, "通常戦闘")
		_tick_to(battle, 4.0)
		battle._process(0.0)
		_check(not _visible(view) and view._cutscene._playing.is_empty(), "演出終了で戦場に戻り音を止める")
		_check(world.visible and hud_layer.visible, "演出の終了フレームで戦場とHUDの描画を戻す")
	bridge.battle_request = {}
	change_scene_to_file("res://scenes/strategy.tscn")
	await scene_changed


func _audit(canvas: Control, label: String) -> void:
	var pose: Dictionary = canvas.get("_pose")
	var framed: Array = pose.portraits.filter(func(p: Dictionary) -> bool: return p.has("trails"))
	_check(framed.size() == 1 and framed[0].trails.size() == 2, label + "で過去2コマを残像にする")
	_check(pose.compositions.size() == 1, label + "で子の合成を使う")
	_check(pose.glow_regions.size() == 1 and pose.distortion_regions.size() == 1, label + "で発光とゆがみの帯が重なる")
	var gui := DisplayServer.get_name() != "headless"
	var start: Array[Color] = []
	if gui:
		var picture := await _screen()
		start = _pixels(canvas, picture)
		_check(start.size() == POINTS.size(), label + "で舞台の指定位置を画面内に描く")
		if start.size() == POINTS.size():
			_check(start[0].r > start[0].g + 0.30 and _same_color(start[1], start[3]), label + "で枠の上だけはみ出し、横は隠れる")
			_check(absf(start[2].r - start[2].g) < 0.06 and start[2].r > start[3].r + 0.25,
				label + "で子の指定部分だけ色を変える")
			_check(start[5].r > start[3].r + 0.06 and start[5].r < start[0].r - 0.1,
				label + "で動いた立ち絵の後ろに残像を描く")
			if _author_pixels.is_empty():
				_author_pixels = start
				var capture := OS.get_environment("VAHREN_LAYERED_EFFECTS_CAPTURE")
				if not capture.is_empty():
					_check(picture.save_png(capture) == OK, "編集の下見を画像に保存する")
			else:
				_check(_same_pixels(start, _author_pixels), label + "の観測点が編集の下見と一致する")
	canvas.call("seek", 1.7)
	pose = canvas.get("_pose")
	_check(pose.glow_regions.is_empty() and pose.distortion_regions.is_empty(), label + "で帯の終了後は発光とゆがみを外す")
	if gui and start.size() == POINTS.size():
		var after := _pixels(canvas, await _screen())
		_check(after.size() == POINTS.size() and not _same_color(start[4], after[4]), label + "で発光・ゆがみの終了が画素に反映される")
	canvas.call("seek", AT)
	if gui:
		_check(not start.is_empty() and _same_pixels(start, _pixels(canvas, await _screen())), label + "を巻き戻すと同じ絵になる")
		await _measure(canvas, label)


func _screen() -> Image:
	await process_frame
	await RenderingServer.frame_post_draw
	return root.get_texture().get_image()


func _pixels(canvas: Control, picture: Image) -> Array[Color]:
	var transform: Transform2D = canvas.get_global_transform_with_canvas() * canvas.call("_stage_view")
	var colors: Array[Color] = []
	for point: Vector2 in POINTS:
		var pixel := Vector2i(transform * point)
		if not Rect2i(Vector2i.ZERO, picture.get_size()).has_point(pixel):
			return []
		colors.append(picture.get_pixelv(pixel))
	return colors


func _same_color(a: Color, b: Color) -> bool:
	return maxf(absf(a.r - b.r), maxf(absf(a.g - b.g), absf(a.b - b.b))) < 0.08


func _same_pixels(a: Array[Color], b: Array[Color]) -> bool:
	if a.size() != b.size():
		return false
	for i in a.size():
		if not _same_color(a[i], b[i]):
			return false
	return true


func _measure(canvas: Control, label: String) -> void:
	var times: Array[float] = []
	var old_vsync := DisplayServer.window_get_vsync_mode()
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	for frame in 68:
		await process_frame
		var start := Time.get_ticks_usec()
		canvas.call("seek", 0.3 + float(frame % 12) * 0.09)
		await RenderingServer.frame_post_draw
		if frame >= 8:
			times.append((Time.get_ticks_usec() - start) / 1000.0)
	DisplayServer.window_set_vsync_mode(old_vsync)
	times.sort()
	print("%s %s 60 frames p50 %.2f ms p95 %.2f ms max %.2f ms" % [
		label, str(root.size), times[29], times[56], times.back()])
