# 編集した地図、立ち絵、槍兵、複数の戦場イベントを一度の制作と試遊で確かめる。
extends "res://tests/check_authored_scenario_roundtrip.gd"

const MAP_NAME := "水路と時計塔の街・木橋の戦い"
const BRIDGE_NAME := "水路の木橋"
const BRIDGE_EVENT := "水路の木橋の崩落"
const BRIDGE_RECT := Rect2i(22, 10, 3, 10)


func _run() -> void:
	var folder := "user://authored-bridge-%d" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(folder)
	var work_path := folder.path_join("bridge.work.json")
	var map_path := folder.path_join("bridge.json")
	var rig_path := folder.path_join("guard.json")
	var scenario_path := folder.path_join("scenario.json")
	change_scene_to_file("res://scenes/editor.tscn")
	await scene_changed
	var editor := current_scene
	editor.open_tab(CITY)
	editor.map.name = MAP_NAME
	var cells: Array[Vector2i] = []
	for y in range(BRIDGE_RECT.position.y, BRIDGE_RECT.end.y):
		if y not in [14, 15]:
			for x in range(BRIDGE_RECT.position.x, BRIDGE_RECT.end.x):
				cells.append(Vector2i(x, y))
	_check(editor.place_object_line("bridge_wood", cells, 3, 0) == cells.size(), "地図エディターで橋の板を足せる")
	editor.map.areas["木橋"] = BRIDGE_RECT
	editor.map.deploy[0].rect = Rect2i(17, 12, 5, 8)
	editor.map.deploy[1].rect = Rect2i(21, 12, 5, 8)
	_check(editor._save(work_path), "橋を編集した作業ファイルを保存")
	editor.close_tab(editor.doc_i, true)
	_check(editor.open_tab(work_path) >= 0 and editor.map.areas["木橋"] == BRIDGE_RECT
		and editor.map.object_by_event_name(BRIDGE_NAME).id == "bridge_wood", "開き直して区域と橋の名前を維持")
	_check(editor._export_map(map_path), "地図をゲーム用に書き出す")
	editor.set_mode("motion_maker")
	editor.motion_maker.draft.name = AUTHOR_RIG
	editor.motion_maker._save_to(rig_path)
	_check(Rig.load_file(rig_path).get("name") == AUTHOR_RIG, "立ち絵と槍の動きを保存")

	change_scene_to_file("res://scenes/strategy.tscn")
	await scene_changed
	var game := current_scene
	game.set_process(false)
	game._open_city_workshop()
	game._open_strategy_workshop()
	var workshop: Control = game.get_child(game.get_child_count() - 1)
	workshop.selected = "workshop_city"
	workshop._refresh()
	var map_file := _browse(workshop._inspector, workshop, "ゲーム用の地図を選ぶ…")
	var exported_map := ProjectSettings.globalize_path(map_path)
	map_file.file_selected.emit(exported_map)
	await process_frame
	var motion := ProjectSettings.globalize_path(rig_path)
	workshop._open_person_motion()
	var person_window: AcceptDialog = workshop.get_child(workshop.get_child_count() - 1)
	var rig_file := _browse(person_window.get_child(0), person_window, "ボーン・動きのファイルを選ぶ…")
	rig_file.file_selected.emit(motion)
	await process_frame
	person_window.get_ok_button().pressed.emit()
	await process_frame
	workshop._open_events()
	var event_panel: Control = workshop.get_child(workshop.get_child_count() - 1)
	var shot = event_panel._shot
	shot.select_track(1)
	for button in shot._fields.get_children():
		if button is Button and button.text.ends_with("素材と時間"):
			button.pressed.emit()
			break
	var portrait_file := _browse(shot._fields, shot, "素材を選ぶ…")
	portrait_file.file_selected.emit(motion)
	workshop._save(scenario_path)
	workshop.queue_free()
	await process_frame
	workshop = MapEditor.new()
	workshop.play_requested.connect(func(data: Dictionary): game._workshop_scenario = data)
	game.add_child(workshop)
	workshop._load(scenario_path)
	_check(workshop.doc.get_base("workshop_city").maps.default == exported_map
		and workshop.doc.data.persons[0].leader_motion == motion
		and workshop.doc.data.events[0].nodes[0].shot.tracks[1].source == motion, "同じシナリオに地図、立ち絵、隊長の動きを保存")
	workshop._play()
	workshop.queue_free()
	await process_frame
	game._start_new("blue")
	var intro: Control = game._story_view
	intro._canvas.seek(1.1)
	_check(intro._canvas._rig(motion).get("name") == AUTHOR_RIG, "会話前の演出で保存した立ち絵を読む")
	intro._advance()
	intro._advance()
	intro._footer.get_child(1).pressed.emit()
	intro._footer.get_child(1).pressed.emit()
	var core = game.core
	var attack: Dictionary = core.make_attack(["pilot", "escort"], "workshop_city")
	attack.seed = 41902
	core.weather["center"] = "clear"
	var stage := Battle.build_stage(core, attack, "attack")
	game._fight(attack, stage)
	await scene_changed
	var battle := current_scene
	battle.paused = true
	var sim = battle.sim
	_check(sim.map.name == MAP_NAME and sim.map.areas["木橋"] == BRIDGE_RECT, "通常戦闘が書き出した地図を開く")
	var captain: int = sim.squad_leader[0]
	_check(sim.motion_rigs[sim.utype[captain]].path == motion, "通常戦闘の隊長が保存した動きを使う")
	var bridge := sim.map.object_by_event_name(BRIDGE_NAME) as Dictionary
	var river_cell := Vector2i(12, 10)
	var before: int = sim.map.h_at(river_cell)
	var peak := 0
	var bridge_start := -1
	var start_teams := Vector2i.ZERO
	var buildings := {}
	for building: Dictionary in sim.structures.list:
		buildings[building.unit] = true
	var bridge_fell := false
	var used_spear := false
	while sim.winner == -1 and sim.tick < 9200:
		var footing: Vector2i = sim.gimmicks._count_units(BRIDGE_RECT, bridge, buildings)[2]
		sim.step()
		peak = maxi(peak, footing.x + footing.y)
		for e: Dictionary in sim.gimmicks.gimmicks:
			if e.data.name == BRIDGE_EVENT and bridge_start < 0:
				bridge_start = e.start
				start_teams = footing
		if bridge.id == "bridge_debris":
			bridge_fell = true
		if not used_spear:
			var strikes: PackedFloat32Array = sim.native.get_fixed_strikes()
			for i in range(0, strikes.size(), 4):
				used_spear = used_spear or int(strikes[i]) == captain
	_check(sim.gimmicks.gimmicks[0].data.name == "天気：雨" and sim.gimmicks.gimmicks[0].start == 0
		and bridge_start > 0 and bridge_fell and start_teams.x > 0 and start_teams.y > 0
		and start_teams.x + start_teams.y >= 20, "雨と20人で始まる橋の崩落が独立して発動")
	_check(sim.map.h_at(river_cell) != before and used_spear, "雨水による地面の変化と作者の槍突きが起きる")
	_check(sim.winner == 0, "橋が崩れた戦闘が勝利で終わる")
	print("橋の発動 %d 刻み目（攻%d・守%d）、橋の人数 最大 %d 人、勝敗 %d 刻み目" % [bridge_start, start_teams.x, start_teams.y, peak, sim.tick])
	battle._back_to_strategy()
	await scene_changed
	game = current_scene
	game.set_process(false)
	game._close_dialog()
	game._process(0.0)
	var after: Control = game._story_view
	# 見本の章は、橋が実際に崩れた勝利のときだけ復旧の会話を挟んでから帰還の演出へ進む（#1008）。
	_check(after != null and after.flow.current().id == "bridge_collapse_return"
		and core.bases.workshop_city.owner == "blue", "領地が移り、橋の崩落を受けた復旧の会話に進む")
	if after != null and after.flow.current().id == "bridge_collapse_return":
		after._advance()
		_check(after.flow.current().id == "return_home", "復旧の会話のあと勝利後の演出に進む")
		after._advance()
		_check(after.flow.current().kind == "end", "物語の結末に進む")
	root.get_node("Bridge").core = null
	_finish(folder)
