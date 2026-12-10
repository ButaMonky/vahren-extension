# 実際の戦闘シーンで両軍240部隊を表示し、入力から次の描画通知までを測る。
extends SceneTree

const Map := preload("res://scripts/battle_map.gd")
const Presets := preload("res://scripts/strategy/cutscene_particle_presets.gd")
const Skill := preload("res://scripts/combat_skill.gd")
const SIZE := Vector2i(1920, 1080)
const SQUADS_PER_SIDE := 120
const INPUT_SAMPLES := 24
const SEED := 621
const CAST_COLOR := "#ff18ef"
const APPEAR_COLOR := "#4ff9ff"

var _battle
var _path := ""
var _checks := 0
var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if not _check(DisplayServer.get_name() != "headless", "描画する画面を開く"):
		quit(1)
		return
	root.mode = Window.MODE_WINDOWED
	root.size = SIZE
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	await _frame()
	_check(root.size == SIZE and Vector2i(root.get_visible_rect().size) == SIZE, "ウィンドウと描画領域は1920×1080")
	print("RENDER_ENV ", JSON.stringify({
		"godot": Engine.get_version_info().string, "os": OS.get_name(), "cpu": OS.get_processor_name(),
		"adapter": RenderingServer.get_video_adapter_name(), "driver": RenderingServer.get_video_adapter_api_version(),
		"window": str(root.size), "viewport": str(root.get_visible_rect().size),
		"vsync": DisplayServer.window_get_vsync_mode(),
	}))
	var card := RenderingServer.get_video_adapter_name().to_lower()
	_check(not card.is_empty() and not card.contains("llvmpipe") and not card.contains("software"), "ソフトウェアレンダラー以外で動く")
	if not _open_battle():
		_finish()
		return
	var started := Time.get_ticks_usec()
	root.add_child(_battle)
	_battle.paused = true
	_battle.zoom_i = 0
	_battle._apply_zoom()
	await _frame()
	print("RENDER_READY_MS %.2f" % _ms_since(started))
	var sim = _battle.sim
	_check(sim.n == 1920 and sim.squad_n == 240 and sim.alive_count(0) == 960 and sim.alive_count(1) == 960
		and sim.squad_team.count(0) == 120 and sim.squad_team.count(1) == 120, "戦闘画面で両軍とも120部隊・960体を生成")
	var view_rect := Rect2(Vector2.ZERO, Vector2(SIZE))
	var feet := [0, 0]
	for unit in sim.n:
		if view_rect.has_point(root.get_canvas_transform() * _battle.view.foot_of(unit)):
			feet[sim.team[unit]] += 1
	print("RENDER_VISIBLE ", feet)
	_check(feet[0] > 0 and feet[1] > 0, "両軍のユニットが同じ画面に入る")
	for i in 6:
		await _frame()
	await _measure_inputs()
	await _measure_running(false)
	await _measure_running(true)
	_finish()


func _open_battle() -> bool:
	var fixture := Map.blank_dict(128, 108)
	fixture.deploy = [
		{"role": "attack", "dir": "west", "team": 0, "rect": [[4, 4], [53, 103]]},
		{"role": "defend", "team": 1, "rect": [[74, 4], [123, 103]]},
	]
	_path = OS.get_temp_dir().path_join("vahren-b01-%d.json" % OS.get_process_id())
	var file := FileAccess.open(_path, FileAccess.WRITE)
	if not _check(file != null, "試験専用の地図を準備"):
		return false
	file.store_string(Map.dict_to_text(fixture))
	file.close()
	var squads: Array[Dictionary] = []
	for team in 2:
		for slot in SQUADS_PER_SIDE:
			var squad := {"team": team, "leader": "knight", "troops": [{"type": "soldier", "count": 7}]}
			if slot == 9:
				var wave := Skill.summon_wave("平原の応援", "soldier")
				wave.reach = 20.0
				wave.windup = 0.2
				wave.count = 2
				wave.alive_cap = 2
				wave["summon_particles"] = {"cast": _preset("詠唱", CAST_COLOR), "appear": _preset("出現", APPEAR_COLOR)}
				squad["leader"] = "archer"
				squad["leader_skill"] = wave
			squads.append(squad)
	root.get_node("Bridge").battle_request = {"stage": {
		"map": _path, "_seed": SEED, "_attack_team": 0, "squads": squads,
		"sides": {"0": {"role": "attack", "dir": "west"}, "1": {"role": "defend"}},
	}}
	_battle = load("res://scenes/main.tscn").instantiate()
	return true


func _preset(title: String, color: String) -> Dictionary:
	return {"format": Presets.FORMAT, "version": float(Presets.VERSION), "name": title, "span": 0.48,
		"emitter": {"rate": 20.0, "lifetime": 0.48, "angle": 0.0, "spread": 180.0, "speed": 18.0,
			"gravity": 0.0, "seed": 352.0}, "properties": {"color": color, "size": 26.0}, "keys": {}}


# 同じ画面内でそれぞれの入力を24回送る。計算は停止し、描画と入力処理にかかる時間を取る。
func _measure_inputs() -> void:
	var rect := Rect2(60, 220, 600, 600)
	var expected := {}
	var sim = _battle.sim
	var screen := root.get_canvas_transform()
	for unit in sim.n:
		if sim.team[unit] == 0 and rect.has_point(screen * _battle.view.foot_of(unit)):
			expected[sim.squad_of[unit]] = true
	print("INPUT_SELECTION_SQUADS ", expected.size(), " rect=", rect)
	if not _check(expected.size() >= 10, "範囲選択の中に味方が10部隊以上入る"):
		return
	var selected_ok := true
	var drag_ms := PackedFloat64Array()
	var select_ms := PackedFloat64Array()
	for i in INPUT_SAMPLES:
		_battle.view.selected.clear()
		var start := Time.get_ticks_usec()
		_button(MOUSE_BUTTON_LEFT, true, rect.position)
		_motion(rect.end, rect.size, MOUSE_BUTTON_MASK_LEFT)
		await _frame()
		drag_ms.append(_ms_since(start))
		var overlay: bool = _battle.box.active
		start = Time.get_ticks_usec()
		_button(MOUSE_BUTTON_LEFT, false, rect.end)
		await _frame()
		select_ms.append(_ms_since(start))
		selected_ok = selected_ok and overlay and _battle.view.selected == expected
	_check(selected_ok, "ドラッグ枠と味方だけの選択結果を毎回確認")
	_print_stats("選択枠のドラッグ", drag_ms)
	_print_stats("範囲選択の確定", select_ms)

	var command_ms := PackedFloat64Array()
	var commands_ok := true
	var targets := [Vector2(700, 760), Vector2(750, 805)]
	for i in INPUT_SAMPLES:
		var point: Vector2 = targets[i % targets.size()]
		var order_first: int = sim.order_log.size()
		var start := Time.get_ticks_usec()
		_motion(point)
		_button(MOUSE_BUTTON_RIGHT, true, point)
		_button(MOUSE_BUTTON_RIGHT, false, point)
		await _frame()
		command_ms.append(_ms_since(start))
		var orders: Array = sim.order_log.slice(order_first)
		var ordered := {}
		for order in orders:
			if order[2] == "move":
				ordered[order[1]] = true
		commands_ok = commands_ok and orders.size() == expected.size() and ordered == expected
	_check(commands_ok, "右クリックの移動命令が選んだ全ての部隊に届く")
	_print_stats("移動命令", command_ms)

	var center := Vector2(960, 540)
	var camera = _battle.camera
	var pan_ms := PackedFloat64Array()
	var pan_ok := true
	_button(MOUSE_BUTTON_MIDDLE, true, center)
	for i in INPUT_SAMPLES:
		var delta := Vector2(74, 18) * (1.0 if i % 2 == 0 else -1.0)
		var before: Vector2 = camera.position
		var start := Time.get_ticks_usec()
		_motion(center + delta, delta, MOUSE_BUTTON_MASK_MIDDLE)
		await _frame()
		pan_ms.append(_ms_since(start))
		pan_ok = pan_ok and camera.position.is_equal_approx(before - delta)
	_button(MOUSE_BUTTON_MIDDLE, false, center)
	_check(pan_ok, "中ドラッグの移動量が毎回カメラに反映")
	_print_stats("パン", pan_ms)

	var zoom_ms := PackedFloat64Array()
	var zoom_ok := true
	for i in INPUT_SAMPLES:
		var zoom_in := i % 2 == 0
		var start := Time.get_ticks_usec()
		_button(MOUSE_BUTTON_WHEEL_UP if zoom_in else MOUSE_BUTTON_WHEEL_DOWN, true, center)
		await _frame()
		zoom_ms.append(_ms_since(start))
		zoom_ok = zoom_ok and camera.zoom == Vector2.ONE * (2 if zoom_in else 1)
	_check(zoom_ok, "ホイールによる1倍と2倍の表示を毎回確認")
	_print_stats("拡縮", zoom_ms)


# 操作試験の命令を取り除いて、戦闘を始める。粒子があるフレームとないフレームを別に数える。
func _measure_running(check_pixels: bool) -> void:
	_key(KEY_R)
	await _frame()
	var sim = _battle.sim
	var layer = _battle.view.get("_summon_skill_particles")
	if not _check(layer != null, "通常戦闘が詠唱と出現の粒子を準備"):
		return
	_key(KEY_SPACE)
	var normal_ms := PackedFloat64Array()
	var particles_ms := PackedFloat64Array()
	var cast_sources := {}
	var spawned_units := {}
	var cast_visible := false
	var spawn_visible := false
	var first_cast_tick := -1
	var first_spawn_tick := -1
	var max_plays := 0
	var started := Time.get_ticks_usec()
	var previous := started
	while sim.tick < 150 and _ms_since(started) < 30000.0:
		await _frame()
		var now := Time.get_ticks_usec()
		var has_particles: bool = not layer.plays.is_empty()
		if not check_pixels:
			if has_particles:
				particles_ms.append((now - previous) / 1000.0)
			else:
				normal_ms.append((now - previous) / 1000.0)
		previous = now
		max_plays = maxi(max_plays, layer.plays.size())
		var cast_probe := {}
		var spawn_probe := {}
		for play: Dictionary in layer.plays:
			if play.phase == "cast":
				cast_sources[play.source] = true
				if first_cast_tick < 0:
					first_cast_tick = play.tick
				if check_pixels and not cast_visible and cast_probe.is_empty():
					cast_probe = play
			else:
				spawned_units[play.target] = true
				if first_spawn_tick < 0:
					first_spawn_tick = play.tick
				if check_pixels and not spawn_visible and spawn_probe.is_empty():
					spawn_probe = play
		if not cast_probe.is_empty() or not spawn_probe.is_empty():
			var image := root.get_texture().get_image()
			if not cast_probe.is_empty():
				cast_visible = _particle_visible(image, cast_probe.anchor, Color(CAST_COLOR))
			if not spawn_probe.is_empty():
				spawn_visible = _particle_visible(image, spawn_probe.anchor, Color(APPEAR_COLOR))
		if check_pixels and cast_visible and spawn_visible:
			break
	_key(KEY_SPACE)
	if check_pixels:
		_check(cast_visible and spawn_visible, "詠唱と出現の粒子を戦闘画面の画素で確認")
		return
	_check(sim.tick >= 150, "戦闘を150刻みまで進める")
	_check(cast_sources.size() == 2 and spawned_units.size() == 4 and sim.n == 1924 and sim.squad_n == 242,
		"両軍の術者が各2体を召喚し、242部隊・1924体が戦う")
	print("PARTICLE_EVENTS cast_tick=%d spawn_tick=%d end_tick=%d max_plays=%d" %
		[first_cast_tick, first_spawn_tick, sim.tick, max_plays])
	_print_stats("戦闘中・召喚粒子なし", normal_ms)
	_print_stats("戦闘中・召喚粒子あり", particles_ms)


func _particle_visible(image: Image, world: Vector2, color: Color) -> bool:
	var point := Vector2i(root.get_canvas_transform() * world)
	for y in range(maxi(0, point.y - 24), mini(image.get_height(), point.y + 25)):
		for x in range(maxi(0, point.x - 24), mini(image.get_width(), point.x + 25)):
			var pixel := image.get_pixel(x, y)
			if absf(pixel.r - color.r) < 0.15 and absf(pixel.g - color.g) < 0.15 and absf(pixel.b - color.b) < 0.15:
				return true
	return false


func _frame() -> void:
	await process_frame
	await RenderingServer.frame_post_draw


func _button(button: MouseButton, pressed: bool, point: Vector2) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = button
	event.pressed = pressed
	event.position = point
	event.global_position = point
	root.push_input(event, true)


func _motion(point: Vector2, relative := Vector2.ZERO, mask := 0) -> void:
	var event := InputEventMouseMotion.new()
	event.position = point
	event.global_position = point
	event.relative = relative
	event.button_mask = mask
	root.push_input(event, true)


func _key(code: Key) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.pressed = true
	root.push_input(event, true)


func _ms_since(start: int) -> float:
	return (Time.get_ticks_usec() - start) / 1000.0


func _print_stats(label: String, values: PackedFloat64Array) -> void:
	if not _check(not values.is_empty(), label + "の計測値がある"):
		return
	values.sort()
	var median := values[ceili(values.size() * 0.50) - 1]
	var p95 := values[ceili(values.size() * 0.95) - 1]
	print("RENDER_MS %s n=%d p50=%.2f p95=%.2f max=%.2f" % [label, values.size(), median, p95, values[-1]])


func _check(condition: bool, label: String) -> bool:
	if condition:
		_checks += 1
		print("OK ", label)
	else:
		_failures += 1
		print("NG ", label)
	return condition


func _finish() -> void:
	if not _path.is_empty():
		DirAccess.remove_absolute(_path)
	print("検査：成功 %d、失敗 %d" % [_checks, _failures])
	quit(int(_failures != 0))
