# 制作の大地図と通常戦闘を分けて計測する。実入力、表示待ち、戦闘計算の時間を混ぜない。
extends "res://tests/editor_split_view.gd"

const StageData := preload("res://scripts/data_loader.gd")
const SampleMap := preload("res://scripts/battle_map.gd")
const SampleSim := preload("res://scripts/battle_sim.gd")
const MAP_SIZE := 512
const OBJECT_LIMIT := 3000
const WARM := 6
const SAMPLES := 30
const BATTLE_FRAMES := 90


func _initialize() -> void:
	await settle()
	root.mode = Window.MODE_WINDOWED
	root.borderless = true
	root.size = Vector2i(1920, 1080)
	var pointer := root.get_mouse_position()
	temp_dir = OS.get_temp_dir().path_join("vahren-scale-416-%d" % OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(temp_dir)
	await start_editor()
	split = ed.split_view
	print("測定環境 ", root.size, "、", RenderingServer.get_video_adapter_name(),
		"、垂直同期 ", DisplayServer.window_get_vsync_mode(), "、最大fps ", Engine.max_fps)
	await _brush_and_history()
	await _object_pan()
	ed.free()
	await settle()
	for multiplier in [1, 6]:
		await _battle(multiplier)
	root.warp_mouse(pointer)
	for file: String in DirAccess.get_files_at(temp_dir):
		DirAccess.remove_absolute(temp_dir.path_join(file))
	DirAccess.remove_absolute(temp_dir)
	print("大きな地図と通常戦闘の基準　成功 %d、失敗 %d" % [ok, ng])
	quit(1 if ng else 0)


# 512四方の同じ場所に筆を続けて送り、左右の描画と履歴を確認する。
func _brush_and_history() -> void:
	ed.replace_map(ed.BattleMap.blank_dict(MAP_SIZE, MAP_SIZE), false)
	ed.set_mode("height")
	ed.set_view_mode("top")
	split.set_enabled(true)
	await key(KEY_P)
	await mode(0)
	await number("HeightBrushSize", 32)
	await number("PaintOpacity", 100)
	ed._height_ui.set_paint_height(196)
	var center := Vector2i(256, 256)
	for side in SIDES:
		await fit_side(side)
		split.activate_kind(side)
		ed.look_at_cell(Vector2(center))
		ed.camera.force_update_scroll()
	await settle()
	var viewport := section_rect("top").grow(-8)
	var p := screen_at("top", center - Vector2i(36, 0))
	var last := screen_at("top", center + Vector2i(36, 0))
	if not viewport.has_point(p) or not viewport.has_point(last):
		check("筆の端が両方とも真上の画面内に入る", false)
		return
	var neutral := section_rect("top").position - Vector2(20, -15)
	var patches := {}
	for side: String in SIDES:
		patches[side] = local_patch(side, center, 80).intersection(section_rect(side).grow(-12))
	await motion(neutral, root.get_mouse_position())
	var before := await rendered()
	var revision: int = ed.history.undo_count()
	var original: int = ed.map.h_at(center)
	await motion(p, root.get_mouse_position())
	mouse(p, true)
	var cpu := PackedFloat64Array()
	var frame := PackedFloat64Array()
	for step in range(1, WARM + SAMPLES + 1):
		var cell := center + Vector2i(step * 2 - 36, 0)
		var following := screen_at("top", cell)
		await RenderingServer.frame_post_draw
		var started := Time.get_ticks_usec()
		drag_event(p, following)
		var returned := Time.get_ticks_usec()
		await RenderingServer.frame_post_draw
		if step > WARM:
			cpu.append((returned - started) / 1000.0)
			frame.append((Time.get_ticks_usec() - started) / 1000.0)
		p = following
	mouse(p, false)
	await motion(neutral, p)
	var after := await rendered()
	check("512×512の筆が一回の履歴になり、中央の高さが変わる",
		ed.map.h_at(center) != original and ed.history.undo_count() == revision + 1)
	for side in SIDES:
		check("編集確定後に%sの画素が変わる" % side,
			changed_pixels(before, after, patches[side], 3) > 0)
	_report("512²・直径32・二画面の連続筆／入力処理", cpu)
	_report("512²・直径32・二画面の連続筆／表示まで", frame)
	_capture(after, "01-大地図の連続筆.png")

	# 同じ一筆の直後と確定前を往復し、毎回オートセーブ・読込を含まない取り消しだけを測る。
	var undo_cpu := PackedFloat64Array()
	var undo_frame := PackedFloat64Array()
	for step in WARM + SAMPLES:
		await RenderingServer.frame_post_draw
		var started := Time.get_ticks_usec()
		ed.undo()
		var returned := Time.get_ticks_usec()
		await RenderingServer.frame_post_draw
		if step >= WARM:
			undo_cpu.append((returned - started) / 1000.0)
			undo_frame.append((Time.get_ticks_usec() - started) / 1000.0)
		ed.redo()
		await RenderingServer.frame_post_draw
	ed.undo()
	check("取り消しを繰り返しても元の高さに戻る", ed.map.h_at(center) == original)
	_report("512²・二画面の取り消し／入力処理", undo_cpu)
	_report("512²・二画面の取り消し／表示まで", undo_frame)


# 木と街灯を同じ間隔で置いた地図を、両方向の地図で中ドラッグする。
func _object_pan() -> void:
	var raw := SampleMap.blank_dict(128, 108)
	raw.objects = []
	for y in range(2, 106, 2):
		for x in range(2, 126, 2):
			if raw.objects.size() < OBJECT_LIMIT:
				raw.objects.append({"id": "tree_round" if (x + y) % 6 else "street_lamp", "x": x, "y": y})
	ed.replace_map(raw, false)
	ed.set_mode("object")
	split.set_enabled(true)
	check("物が3000個ある編集地図を開く", ed.map.objects.size() == OBJECT_LIMIT)
	for side: String in SIDES:
		await fit_side(side)
		split.activate_kind(side)
		ed.look_at_cell(Vector2(64, 54))
		ed.camera.force_update_scroll()
		await settle()
		var p: Vector2 = section_rect(side).get_center() + Vector2(-75, 50)
		await motion(p, root.get_mouse_position())
		var pane = split.pane(side)
		var before: Vector2 = pane.map_center
		mouse(p, true, false, false, false, MOUSE_BUTTON_MIDDLE)
		var cpu := PackedFloat64Array()
		var frame := PackedFloat64Array()
		for step in WARM + SAMPLES:
			var next := p + Vector2(3, 1)
			var event := InputEventMouseMotion.new()
			event.position = next
			event.global_position = next
			event.relative = next - p
			event.button_mask = MOUSE_BUTTON_MASK_MIDDLE
			await RenderingServer.frame_post_draw
			var started := Time.get_ticks_usec()
			root.push_input(event, true)
			var returned := Time.get_ticks_usec()
			await RenderingServer.frame_post_draw
			if step >= WARM:
				cpu.append((returned - started) / 1000.0)
				frame.append((Time.get_ticks_usec() - started) / 1000.0)
			p = next
		mouse(p, false, false, false, false, MOUSE_BUTTON_MIDDLE)
		await settle()
		check("%sで中ドラッグした位置が変わる" % side, pane.map_center.distance_to(before) > 1.0)
		_report("物3000・%sの中ドラッグ／入力処理" % side, cpu)
		_report("物3000・%sの中ドラッグ／表示まで" % side, frame)
	_capture(await rendered(), "02-配置物3000.png")


# 同じ通常戦闘を使い、兵数だけを変える。計算のみの刻みと有画面のフレーム間隔は別に採る。
func _battle(multiplier: int) -> void:
	var stage: Dictionary = StageData.load_json("res://data/stage.json")
	stage["_seed"] = 416
	stage["_attack_team"] = 0
	var demo_units := 0
	for squad: Dictionary in stage.squads:
		demo_units += 1
		for group: Dictionary in squad.troops:
			group.count = int(group.count) * multiplier
			demo_units += int(group.count)
	var loaded := StageData.load_all(stage)
	var arena := SampleMap.new()
	arena.setup(loaded.map, loaded.terrains, loaded.rules, loaded.objects)
	var sim := SampleSim.new()
	sim.setup(arena, loaded.stage, loaded.units, loaded.rules, 416,
		loaded.gimmicks, loaded.effects, loaded.move_types)
	var times := PackedFloat64Array()
	for step in 90:
		var began := Time.get_ticks_usec()
		sim.step()
		if step >= 20:
			times.append((Time.get_ticks_usec() - began) / 1000.0)
	print("通常戦闘の条件（兵数含む） ", demo_units, "、部隊数 ", sim.squad_n,
		"、戦闘状態に含まれる実体数 ", sim.n)
	_report("通常戦闘%d体／計算だけの1刻み" % demo_units, times)

	var bridge := root.get_node("Bridge")
	bridge.battle_request = {"stage": stage}
	var main := (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	main.paused = true
	main.zoom_i = 0
	main._apply_zoom()
	await _frame_intervals(24)
	var paused := await _frame_intervals(BATTLE_FRAMES)
	_report("通常戦闘%d体／停止中のフレーム間隔" % demo_units, paused)
	var initial_tick: int = main.sim.tick
	main.paused = false
	await _frame_intervals(30)
	var running := await _frame_intervals(BATTLE_FRAMES)
	_report("通常戦闘%d体／進行中のフレーム間隔" % demo_units, running)
	check("通常戦闘%d体を舞台の部隊に配置し、時間が進む" % demo_units,
		_battle_unit_count(main.sim) == demo_units and _battle_unit_count(sim) == demo_units
		and main.sim.stage_squad_ids.size() == stage.squads.size() and main.sim.tick > initial_tick)
	if multiplier > 1:
		_capture(await rendered(), "03-多数のユニット.png")
	main.free()
	bridge.battle_request.clear()
	await process_frame


# 舞台の部隊に編入された人員だけを数える。建物の実体数は別に出す。
func _battle_unit_count(sim: SampleSim) -> int:
	var size := 0
	for id: int in sim.stage_squad_ids:
		size += sim.squad_members[id].size()
	return size


func _frame_intervals(count: int) -> PackedFloat64Array:
	await RenderingServer.frame_post_draw
	var previous := Time.get_ticks_usec()
	var samples := PackedFloat64Array()
	for i in count:
		await RenderingServer.frame_post_draw
		var drawn := Time.get_ticks_usec()
		samples.append((drawn - previous) / 1000.0)
		previous = drawn
	return samples


func _report(title: String, samples: PackedFloat64Array) -> void:
	var sorted := samples.duplicate()
	sorted.sort()
	var middle := sorted.size() / 2.0
	var median := (sorted[floori(middle)] + sorted[ceili(middle) - 1]) * 0.5
	print("%s　n=%d　中央値 %.2f ms　95%%点 %.2f ms　最大 %.2f ms（測定%d回目）" % [
		title, sorted.size(), median, sorted[ceili(sorted.size() * 0.95) - 1], sorted[-1],
		samples.find(sorted[-1]) + 1])


func _capture(image: Image, filename: String) -> void:
	var folder := OS.get_environment("VAHREN_SCALE_CAPTURE_DIR")
	if not folder.is_empty():
		check("%sの画面写真を保存" % filename,
			image.get_size() == Vector2i(1920, 1080) and image.save_png(folder.path_join(filename)) == OK)
