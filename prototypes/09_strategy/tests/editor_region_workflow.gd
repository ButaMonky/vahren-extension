# 区域・配置を二画面で操作し、保存した地図を実際の試験戦闘に渡す。
extends "res://tests/editor_split_overlays.gd"

const ATTACK := Rect2i(4, 7, 7, 7)
const DEFEND := Rect2i(20, 11, 7, 7)


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("editor_preview="):
			await check_battle()
			return
	await launch()
	ed.set_mode("region")
	ed.split_view.set_enabled(true)
	ed.split_view.set_linked(true)
	ed.look_at_cell(Vector2(16, 12))
	await settle()
	for side: String in ["top", "iso"]:
		var offset := Vector2i(0, 0) if side == "top" else Vector2i(0, 6)
		ed._select_tool(4)
		ed.tools[4].selected = ""
		await tap(pixel(Vector2i(14, 8) + offset, side))
		check(side+"で地点を作成", ed.map.points.values().has(Vector2(14.5, 8.5) + Vector2(offset)))
		ed._select_tool(5)
		await drag_region(Vector2i(13, 7) + offset, Vector2i(16, 9) + offset, side)
		check(side+"で区域を作成", ed.map.areas.values().has(Rect2i(Vector2i(13, 7) + offset, Vector2i(4, 3))))
		ed._select_tool(6)
		ed.tools[6].circle = side == "iso"
		await drag_region(Vector2i(16, 8) + offset, Vector2i(18, 8) + offset, side)
		var zones: Array = ed.map.zones
		check(side+"で効果範囲を作成", zones.size() == (1 if side == "top" else 2) and zones.back().shape == ("rect" if side == "top" else "circle"))
		ed._select_tool(7)
		var tool = ed.tools[7]
		tool.role = "attack" if side == "top" else "defend"
		tool.dir = "west" if side == "top" else "any"
		tool.team = 0 if side == "top" else 1
		var target := ATTACK if side == "top" else DEFEND
		await drag_region(target.position, target.end - Vector2i.ONE, side)
		check(side+"で配置区域を作成", ed.map.deploy.any(func(d): return d.rect == target))
		var select_pos := pixel(target.get_center(), side)
		await motion(select_pos, root.get_mouse_position())
		mouse(select_pos, true, false, false, false, MOUSE_BUTTON_RIGHT)
		mouse(select_pos, false, false, false, false, MOUSE_BUTTON_RIGHT)
		await settle()
		check(side+"の地図上から配置区域を選択", tool.selected >= 0 and ed.map.deploy[tool.selected].rect == target)
		if tool.selected < 0:
			continue
		var origin: SpinBox = tool._bound_fields[0]
		origin.value += 1
		tool._apply_bounds.pressed.emit()
		target.position.x += 1
		check(side+"で選択した配置区域の座標を変更", ed.map.deploy[tool.selected].rect == target)
		ed.undo()
		await settle()
		check(side+"で配置区域の座標変更を元に戻す", tool.selected >= 0 and ed.map.deploy[tool.selected].rect.position.x == target.position.x - 1)
	var snapshot: String = ed.BattleMap.dict_to_text(ed.map_for_save())
	var disk := temp_dir.path_join("regions.json")
	ed._save(disk)
	check("保存した地図を開き直す", FileAccess.file_exists(disk))
	if FileAccess.file_exists(disk):
		ed._open_dict(ed.DataLoader.load_json(disk))
		check("再読込で地点・区域・効果・配置を維持", ed.BattleMap.dict_to_text(ed.map_for_save()) == snapshot)
	var capture := OS.get_environment("VAHREN_REGION_CAPTURE")
	if not capture.is_empty():
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(capture)
	var token := Crypto.new().generate_random_bytes(16).hex_encode()
	var preview := "user://editor_preview_%s.json" % token
	var file := FileAccess.open(preview, FileAccess.WRITE)
	file.store_string(snapshot)
	file.close()
	var out: Array = []
	var status := OS.execute(OS.get_executable_path(), PackedStringArray([
		"--headless", "--path", ProjectSettings.globalize_path("res://"),
		"--script", "res://tests/editor_region_workflow.gd", "--", "editor_preview="+token]), out, true)
	if FileAccess.file_exists(preview):
		DirAccess.remove_absolute(preview)
	print("".join(out))
	check("通常の試験戦闘で両軍が指定区域に出る", status == 0 and "".join(out).contains("DEPLOY attack=4 defend=4"))
	await finish("区域・配置の二画面と試験戦闘")


func drag_region(start: Vector2i, end: Vector2i, side: String) -> void:
	var first := pixel(start, side)
	var last := pixel(end, side)
	await motion(first, root.get_mouse_position())
	mouse(first, true)
	drag_event(first, last)
	mouse(last, false)
	await settle()


func check_battle() -> void:
	var battle = load("res://scenes/main.tscn").instantiate()
	await process_frame
	root.add_child(battle)
	battle.set_process(false)
	var counts := [0, 0]
	if battle.sim != null:
		var sim = battle.sim
		for i in sim.pos.size():
			var team: int = sim.team[i]
			var region := ATTACK if team == 0 else DEFEND
			if region.has_point(Vector2i(Vector2(sim.pos[i]).floor())):
				counts[team] += 1
	print("DEPLOY attack=%d defend=%d" % counts)
	battle.queue_free()
	await process_frame
	quit(int(counts != [4, 4]))
