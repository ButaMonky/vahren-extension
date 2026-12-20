# #656 台本で指定した区域を名前変更しても、通常戦闘の移動・到着・技を維持する。
extends "res://tests/editor_region_workflow.gd"

const CROSSING := Vector2(19.5, 12.5)
const WATCH := Vector2(10.5, 17.5)
const OTHER_CROSSING := Vector2(15.5, 12.5)


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("march_probe="):
			await _battle_probe(arg.trim_prefix("march_probe="))
			return
	if DisplayServer.get_name() == "headless":
		push_error("Run the authoring regression with a rendered viewport.")
		quit(2)
		return
	await launch()
	await _author_probe()
	await finish("AREA656_MARCH")


func _document(area: String) -> Dictionary:
	return {"name": "MarchOnClock", "start": {"type": "time", "t": 0.1},
		"tracks": [
			{"type": "person_march", "at": 0.2, "person": "harbor_guard", "area": area},
			{"type": "person_march", "at": 0.2, "person": "watch", "area": "watch_area"},
			{"type": "person_arrival", "at": 0.3, "person": "reserve", "area": area},
			{"type": "person_skill_area", "at": 0.4, "person": "caster", "area": area},
			{"type": "rain", "area": "crossing", "keys": [[0.0, 0.0], [2.0, 0.0]]},
			{"type": "person_march", "at": 0.2, "person": "harbor_guard", "area": 42}]}


func _map() -> Dictionary:
	var fixture: Dictionary = ed.BattleMap.blank_dict(40, 30)
	fixture.areas = {"crossing": [[18, 11], [20, 13]], "watch_area": [[9, 16], [11, 18]]}
	fixture.gimmicks = ["march", "inert"]
	fixture.gimmick_scripts = {"march": _document("crossing"),
		"inert": {"name":"Other", "trigger":{"area":"watch_area", "lua":"return false -- crossing"}, "tracks":[]}}
	return fixture


func _author_probe() -> void:
	var fixture := _map()
	var area_before := temp_dir.path_join("before.json")
	var area_after := temp_dir.path_join("after.json")
	var stale_export := temp_dir.path_join("deliberately-stale.json")
	var other_map := temp_dir.path_join("other-map.json")
	ed._open_dict(fixture.duplicate(true))
	ed.set_mode("region", ed._tool_numbers.tool_area)
	await settle()
	var tool = ed.tools[ed._tool_numbers.tool_area]
	var old_map: Dictionary = ed.map.areas.duplicate()
	check("control export from normal Editor", ed._export_map(area_before))
	var row: Button = tool._list.get_child(0).get_child(0)
	row.pressed.emit()
	await settle()
	check("the ordinary visible name field points to crossing", tool._name_edit.is_visible_in_tree() and tool._name_edit.text == "crossing")
	var undo_depth: int = ed.history.undo_count()
	await _rename_trigger_input(tool, "watch_area")
	check("duplicate name rejected without altering records or adding Undo",
		ed.map.areas == old_map and ed.gimmick_docs[0].data == fixture.gimmick_scripts.march and ed.history.undo_count() == undo_depth)
	await _rename_trigger_input(tool, "renamed")
	check("ordinary rename changes only rectangle identifier", not ed.map.areas.has("crossing") and ed.map.areas.get("renamed") == old_map.crossing and ed.map.areas.get("watch_area") == old_map.watch_area)
	var expected := _document("renamed")
	check("update only the three recognized area order types", ed.gimmick_docs[0].data == expected
		and ed.gimmick_docs[1].data == fixture.gimmick_scripts.inert)
	check("ordinary game export accepts renamed map", ed._export_map(area_after))
	var exported: Dictionary = ed.DataLoader.load_json(area_after)
	var serialized_before: Dictionary = ed.DataLoader.load_json(area_before)
	var export_expected: Dictionary = serialized_before.gimmick_scripts.duplicate(true)
	# JSON turns the non-string 42 control into a number. Compare like serialized values.
	for index in [0, 2, 3]:
		export_expected.march.tracks[index].area = "renamed"
	check("export resolves the three areas, preserves other records", exported.gimmick_scripts == export_expected)
	ed.undo()
	check("Undo restores original area and all original tracks", ed.map.areas == old_map
		and ed.gimmick_docs[0].data == fixture.gimmick_scripts.march)
	ed.redo()
	check("Redo restores the new area and exact tracks", ed.map.areas.has("renamed") and not ed.map.areas.has("crossing")
		and ed.gimmick_docs[0].data == expected)
	var stale := exported.duplicate(true)
	for index in [0, 2, 3]:
		stale.gimmick_scripts.march.tracks[index].area = "crossing"
	ed._open_dict(stale)
	await settle()
	check("export separate stale-reference comparison", ed._export_map(stale_export))
	var independent := fixture.duplicate(true)
	independent.areas.crossing = [[14, 11], [16, 13]]
	ed._open_dict(independent)
	await settle()
	check("separate map with same script/area names retains its own rectangle", ed.map.areas.crossing.get_center() != old_map.crossing.get_center()
		and ed.gimmick_docs[0].data.tracks[0].area == "crossing" and ed._export_map(other_map))
	for trial: Array in [[area_before, "match"], [area_after, "match"], [stale_export, "missing"], [other_map, "other"]]:
		var out: Array = []
		var executable := OS.get_environment("PROBE656_CONSOLE")
		if executable.is_empty():
			executable = OS.get_executable_path()
		var status := OS.execute(executable, ["--headless", "--audio-driver", "Dummy", "--path", ProjectSettings.globalize_path("res://"), "--script",
			"res://tests/editor_issue_656_area_order_rename.gd", "--", "march_probe=" + trial[0] + "|" + trial[1]], out, true)
		var result := "".join(out)
		print(result)
		check("normal Battle scene " + String(trial[0]).get_file(), status == 0 and result.contains("AREA656_RESULT true"))


func _battle_probe(arg: String) -> void:
	var parts := arg.split("|")
	var mode := parts[1]
	var bridge := root.get_node("Bridge")
	bridge.battle_request = {"stage": {"map": parts[0], "_seed": 711, "_attack_team": 0,
		"_owners": ["harbor_guard", "watch", "enemy", "reserve", "caster"], "sides": {"0":{"role":"attack", "dir":"west"}, "1":{"role":"defend"}},
		"squads": [{"team":0, "leader":"soldier", "x":6.5, "y":6.5, "facing":[1,0], "troops":[], "hold":true},
			{"team":0, "leader":"soldier", "x":8.5, "y":17.5, "facing":[1,0], "troops":[], "hold":true},
			{"team":1, "leader":"soldier", "x":34.5, "y":25.5, "facing":[-1,0], "troops":[], "hold":true},
			{"team":0, "leader":"soldier", "x":5.5, "y":6.5, "facing":[1,0], "troops":[], "hold":true},
			{"team":0, "leader":"soldier", "x":16.5, "y":12.5, "facing":[1,0], "troops":[], "hold":true,
				"leader_skill": {"name":"Survey field", "kind":"ground_field", "reach":9.0, "radius":0.5, "duration":0.6, "interval":0.2, "power":0.5}}]}}
	change_scene_to_file("res://scenes/main.tscn")
	await scene_changed
	var battle := current_scene
	battle.set_process(false)
	battle.paused = true
	var sim = battle.sim
	sim.set_auto(0, false)
	sim.set_auto(1, false)
	var squad: int = sim.stage_squad_ids[0]
	var watch: int = sim.stage_squad_ids[1]
	var unit: int = sim.squad_members[squad][0]
	var starting: Vector2 = sim.pos[unit]
	var destination := OTHER_CROSSING if mode == "other" else CROSSING
	var march_tick := -1
	var watch_tick := -1
	var trigger_tick := -1
	var reserved_initially: bool = sim.pending_reserve("reserve")
	var arrival_tick := -1
	var arrival_point := Vector2.INF
	var field_tick := -1
	var field_point := Vector2.INF
	for i in 45:
		sim.step()
		if trigger_tick < 0 and not sim.gimmicks.gimmicks.is_empty():
			trigger_tick = sim.tick
		if march_tick < 0 and (sim.squad_goal[squad] as Vector2).is_equal_approx(destination):
			march_tick = sim.tick
		if watch_tick < 0 and (sim.squad_goal[watch] as Vector2).is_equal_approx(WATCH):
			watch_tick = sim.tick
		var arrived: int = sim.stage_squad_ids[3]
		if arrival_tick < 0 and arrived >= 0 and not sim.squad_members[arrived].is_empty():
			arrival_tick = sim.tick
			arrival_point = sim.pos[sim.squad_members[arrived][0]]
		var fields: PackedFloat32Array = sim.native.get_ground_fields()
		if field_tick < 0 and fields.size() >= 7:
			field_tick = sim.tick
			field_point = Vector2(fields[1], fields[2])
	var motion: float = (sim.pos[unit] as Vector2).distance_to(starting)
	var acts: bool = sim.gimmicks.gimmicks.size() == 1 and trigger_tick > 0 and watch_tick > trigger_tick
	var orders_valid := (reserved_initially and arrival_tick == 12 and arrival_point.is_equal_approx(destination)
		and field_tick == 15 and field_point.is_equal_approx(destination))
	var orders_missing := not reserved_initially and arrival_tick == 1 and arrival_point.is_equal_approx(Vector2(5.5, 6.5)) and field_tick == -1
	var matched: bool = acts and ((march_tick == -1 and motion < 0.01 and orders_missing) if mode == "missing"
		else (march_tick == watch_tick and motion > 1.0 and orders_valid))
	print("AREA656_DETAIL reserve_initial=", reserved_initially, " arrival=", arrival_tick, "@", arrival_point,
		" field=", field_tick, "@", field_point)
	print("AREA656_RESULT ", matched, " mode=", mode, " active=", sim.gimmicks.gimmicks.size(), " activates=", trigger_tick, " march=", march_tick,
		" watch=", watch_tick, " pos=", starting, "->", sim.pos[unit], " world_goal=", sim.squad_goal[squad], " motion=", motion)
	quit(int(not matched))
