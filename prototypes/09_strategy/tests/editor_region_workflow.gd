# 区域・配置を二画面で操作し、保存した地図を実際の試験戦闘に渡す。
extends "res://tests/editor_split_overlays.gd"

const ATTACK := Rect2i(4, 7, 7, 7)
const DEFEND := Rect2i(20, 11, 7, 7)


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("area_rename_probe="):
			await _area_rename_battle(arg.trim_prefix("area_rename_probe="))
			return
		if arg.begins_with("editor_preview="):
			await check_battle()
			return
	await launch()
	if "--rename-trigger" in OS.get_cmdline_user_args():
		await check_area_rename_trigger()
		await finish("区域名変更と通常戦闘の開始条件")
		return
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
	await check_duplicates()
	await finish("区域・配置の二画面と試験戦闘")


func check_duplicates() -> void:
	var source_rect := Rect2i(13, 7, 4, 3)
	var area_name := String(ed.map.areas.find_key(source_rect))
	ed.new_gimmick_doc("元の区域を参照", {"format": "vahren-gimmick", "version": 1,
		"name": "元の区域を参照", "start": {"t": 0}, "trigger": {"area": area_name, "lua": "return units_in_area(0) > 0"},
		"tracks": []})
	var area_copy := await duplicate_layout(5, source_rect, Vector2i(13, 2), "top")
	var attack_copy := await duplicate_layout(7, ATTACK, Vector2i(12, 7), "top")
	var defend_copy := await duplicate_layout(7, DEFEND, Vector2i(10, 16), "iso")
	check("複製後もギミックは元区域を参照", ed.gimmick_docs.back().data.trigger.area == area_name
		and ed.map.areas.get(area_name) == source_rect)
	if area_copy.is_empty() or attack_copy.is_empty() or defend_copy.is_empty():
		return
	var original := JSON.stringify(JSON.parse_string(ed.BattleMap.dict_to_text(ed.map_for_save())))
	var disk := temp_dir.path_join("region-copies.json")
	check("複製した区域と配置を保存", ed._save(disk))
	ed._open_dict(ed.DataLoader.load_json(disk))
	await settle()
	check("再読込でコピーの名前・形・攻守設定と元のギミック参照を維持",
		JSON.stringify(JSON.parse_string(ed.BattleMap.dict_to_text(ed.map_for_save()))) == original
		and ed.gimmick_docs.back().data.trigger.area == area_name)
	ed._select_tool(5)
	ed.look_at_cell(Vector2(14, 3))
	await settle()
	await pick_region(Vector2i(14, 3), "iso")
	check("再読込した区域のコピーを斜めで選択", ed.tools[5]._selected_name == area_copy)
	ed._select_tool(7)
	ed.look_at_cell(Vector2(13, 8))
	await settle()
	await pick_region(Vector2i(13, 8), "top")
	check("再読込した攻め側のコピーを真上で選択", ed.tools[7]._selected_name == attack_copy)
	ed.look_at_cell(Vector2(11, 17))
	await settle()
	await pick_region(Vector2i(11, 17), "iso")
	check("再読込した守り側のコピーを斜めで選択", ed.tools[7]._selected_name == defend_copy)
	var capture := OS.get_environment("VAHREN_REGION_DUPLICATE_CAPTURE")
	if not capture.is_empty():
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(capture)


func duplicate_layout(tool_index: int, rect: Rect2i, destination: Vector2i, side: String) -> String:
	ed._select_tool(tool_index)
	var tool = ed.tools[tool_index]
	ed.look_at_rect(rect)
	await settle()
	await pick_region(rect.get_center(), side)
	var source_selected: bool = tool.selected >= 0 and tool.item_rect(tool.items()[tool.selected]) == rect
	check("複製元を" + side + "の地図から選択", source_selected)
	if not source_selected:
		return ""
	if tool_index == 7:
		for option: String in ["DeploymentLine", "DeploymentHold"]:
			var toggle := tool._opt_box.find_child(option, true, false) as CheckButton
			toggle.button_pressed = true
	var source: String = tool._selected_name
	var stored := _settings(tool, source)
	var count: int = tool.items().size()
	var history_size: int = ed.history.undo_count()
	var button := ed.find_child("RegionDuplicate", true, false) as Button
	var can_duplicate := button != null and not button.disabled and button.is_visible_in_tree()
	check("一覧に「複製」がある", can_duplicate)
	if not can_duplicate:
		return ""
	var ancestor := button.get_parent()
	while ancestor != null and not ancestor is ScrollContainer:
		ancestor = ancestor.get_parent()
	if ancestor is ScrollContainer:
		ancestor.ensure_control_visible(button)
		await settle()
	await tap(button.get_global_rect().get_center())
	var name: String = tool._selected_name
	check("別の名前を付け、同じ形・設定のコピーを選択", not name.is_empty() and name != source
		and tool.items().size() == count + 1 and _settings(tool, name) == stored and _settings(tool, source) == stored)
	check("複製を履歴一回に記録", ed.history.undo_count() == history_size + 1)
	ed.undo()
	await settle()
	check("一回のUndoでコピーだけ外し、元を選択", tool.items().size() == count
		and tool._selected_name == source and _settings(tool, source) == stored)
	ed.redo()
	await settle()
	check("Redoで同じ名前・設定のコピーを選択", tool.items().size() == count + 1
		and tool._selected_name == name and _settings(tool, name) == stored)
	if tool.selected < 0:
		return ""
	tool._bound_fields[0].value = destination.x
	tool._bound_fields[1].value = destination.y
	tool._apply_bounds.pressed.emit()
	await settle()
	var opposite := "iso" if side == "top" else "top"
	ed.look_at_rect(Rect2i(destination, rect.size))
	await settle()
	await pick_region(Rect2i(destination, rect.size).get_center(), opposite)
	check("コピーだけ移動し、逆側の画面でコピーを選択", tool._selected_name == name
		and tool.selected >= 0 and tool.item_rect(tool.items()[tool.selected]) == Rect2i(destination, rect.size) and _settings(tool, source) == stored)
	ed.look_at_rect(rect)
	await settle()
	await pick_region(rect.get_center(), side)
	check("別々の位置から元の区域を選択", tool._selected_name == source)
	return name


func _settings(tool: Variant, name: String) -> Dictionary:
	for item: Variant in tool.items():
		if tool.item_name(item) == name:
			if item is Dictionary:
				var copy: Dictionary = item.duplicate(true)
				copy.erase("name")
				return copy
			return {"rect": tool.item_rect(item)}
	return {}


func pick_region(cell: Vector2i, side: String) -> void:
	var at := pixel(cell, side)
	await motion(at, root.get_mouse_position())
	mouse(at, true, false, false, false, MOUSE_BUTTON_RIGHT)
	mouse(at, false, false, false, false, MOUSE_BUTTON_RIGHT)
	await settle()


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

func check_area_rename_trigger() -> void:
	var fixture: Dictionary = ed.BattleMap.blank_dict(24, 18)
	var lua := "return units_in_area(0) >= 1 -- entry must remain literal source text"
	fixture.areas = {"entry": [[4, 4], [10, 9]], "entry_copy": [[12, 4], [14, 5]], "unrelated": [[16, 4], [18, 5]]}
	fixture.gimmicks = ["entry_fx", "negative_fx"]
	fixture.gimmick_scripts = {
		"entry_fx": {"name": "Entry", "start": {"type": "time", "t": 0.1},
			"trigger": {"area": "entry", "lua": lua},
			"tracks": [{"type": "rain", "keys": [[0.0, 0.8], [3.0, 0.8]]}]},
		"negative_fx": {"name": "entry text", "start": {"type": "time", "t": 0.1},
			"trigger": {"area": "entry_copy", "lua": lua},
			"tracks": []}}
	ed._open_dict(fixture)
	ed.set_mode("region", ed._tool_numbers.tool_area)
	await settle()
	var tool = ed.tools[ed._tool_numbers.tool_area]
	var original: Dictionary = ed.gimmick_docs[1].data.duplicate(true)
	var original_map: Dictionary = ed.map.areas.duplicate()
	var undo_depth: int = ed.history.undo_count()
	var before := temp_dir.path_join("area-rename-before.json")
	var after := temp_dir.path_join("area-rename-after.json")
	check("scratch control game export", ed._export_map(before))
	var row: Button = tool._list.get_child(0).get_child(0)
	row.pressed.emit()
	await settle()
	check("existing area name field is visible and selected", tool._name_edit.is_visible_in_tree() and tool._name_edit.text == "entry")
	await _rename_trigger_input(tool, "unrelated")
	check("duplicate name rejected without changing map, scripts or history", ed.map.areas == original_map
		and ed.gimmick_docs[0].data.trigger.area == "entry" and ed.gimmick_docs[1].data == original
		and ed.history.undo_count() == undo_depth)
	await _rename_trigger_input(tool, "renamed")
	check("ordinary rename changes only selected key and preserves rectangle",
		not ed.map.areas.has("entry") and ed.map.areas.get("renamed") == original_map.entry
		and ed.map.areas.get("unrelated") == original_map.unrelated and ed.map.areas.get("entry_copy") == original_map.entry_copy)
	check("only exact structured area reference changes; Lua and unrelated script do not",
		ed.gimmick_docs[0].data.trigger.area == "renamed" and ed.gimmick_docs[0].data.trigger.lua == lua
		and ed.gimmick_docs[1].data == original and ed.history.undo_count() == undo_depth + 1)
	ed.undo()
	check("one Undo restores original name and reference", ed.map.areas == original_map
		and ed.gimmick_docs[0].data.trigger.area == "entry" and ed.gimmick_docs[1].data == original)
	ed.redo()
	check("one Redo restores new name and reference", not ed.map.areas.has("entry")
		and ed.map.areas.has("renamed") and ed.gimmick_docs[0].data.trigger.area == "renamed")
	check("renamed scratch game export", ed._export_map(after))
	var raw: Dictionary = ed.DataLoader.load_json(after)
	check("ordinary export keeps explicit references and unmodified Lua", raw.gimmick_scripts.entry_fx.trigger.area == "renamed"
		and raw.gimmick_scripts.entry_fx.trigger.lua == lua and raw.gimmick_scripts.negative_fx == original)
	check("source map data did not receive the new name or reference", fixture.areas.has("entry")
		and not fixture.areas.has("renamed") and fixture.gimmick_scripts.entry_fx.trigger.area == "entry")
	ed._open_dict(fixture.duplicate(true))
	await settle()
	check("a separate map with the same script ID loads its original area unchanged", ed.map.areas.has("entry")
		and not ed.map.areas.has("renamed") and ed.gimmick_docs[0].data.trigger.area == "entry")
	# Run the normal scene in a fresh process, not another author preview from this editor.
	for map_path in [before, after]:
		var out: Array = []
		var status := OS.execute(OS.get_executable_path(), PackedStringArray([
			"--headless", "--path", ProjectSettings.globalize_path("res://"),
			"--script", "res://tests/editor_region_workflow.gd", "--", "area_rename_probe="+map_path]), out, true)
		print("".join(out))
		check("normal game activates only the original area condition " + String(map_path).get_file(),
			status == 0 and "".join(out).contains("AREA_RENAME_ACTIVATED Entry"))


func _rename_trigger_input(tool, text: String) -> void:
	var field: LineEdit = tool._name_edit
	await tap(field.get_global_rect().get_center())
	field.text = text
	for down in [true, false]:
		var key := InputEventKey.new()
		key.keycode = KEY_ENTER
		key.pressed = down
		root.push_input(key, true)
	await settle()


func _area_rename_battle(path: String) -> void:
	var bridge := root.get_node("Bridge")
	bridge.battle_request = {"stage": {"map": path, "_seed": 711, "_attack_team": 0,
		"sides": {"0": {"role": "attack", "dir": "west"}, "1": {"role": "defend"}},
		"squads": [{"team": 0, "leader": "soldier", "x": 6, "y": 5, "facing": [1, 0], "troops": [], "hold": true},
			{"team": 1, "leader": "soldier", "x": 20, "y": 14, "facing": [-1, 0], "troops": [], "hold": true}]}}
	change_scene_to_file("res://scenes/main.tscn")
	await scene_changed
	var battle := current_scene
	battle.set_process(false)
	battle.paused = true
	for i in 45:
		battle.sim.step()
	var names: Array = battle.sim.gimmicks.gimmicks.map(func(entry: Dictionary): return entry.data.name)
	if names == ["Entry"]:
		print("AREA_RENAME_ACTIVATED Entry")
	quit(int(names != ["Entry"]))