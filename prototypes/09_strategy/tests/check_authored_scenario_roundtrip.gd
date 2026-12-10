# 作者が編集した地図・演出・技を保存し、遊び直して結末まで進む。
extends SceneTree

const Battle := preload("res://scripts/strategy/strategy_battle.gd")
const Loader := preload("res://scripts/data_loader.gd")
const Rig := preload("res://scripts/motion_rig.gd")
const MapEditor := preload("res://scripts/strategy/strategy_map_editor.gd")
const CITY := "res://data/maps/town_workshop.json"
const TITLE := "水路の街・作者の試演"
const AUTHOR_RIG := "試演の見張り"
const CAPTAINS := ["pilot", "escort", "roundtrip_area", "roundtrip_summon"]
const SKILLS := [
	["槍突きを追加", "石橋の槍", "fixed_strike", 4.75],
	["追尾弾を追加", "水路の導き矢", "homing_shot", 11.5],
	["範囲技を追加", "水路の輪", "area_burst", 9.25],
	["召喚を追加", "見張りの呼び声", "summon_wave", 12.0],
]

var passed := 0
var failed := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	root.size = Vector2i(1920, 1080)
	var folder := "user://authored-roundtrip-%d" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(folder)
	var work_path := folder.path_join("city.work.json")
	var map_path := folder.path_join("city.json")
	var rig_path := folder.path_join("guard.json")
	var scenario_path := folder.path_join("scenario.json")

	change_scene_to_file("res://scenes/editor.tscn")
	await scene_changed
	var editor := current_scene
	editor.open_tab(CITY)
	editor.map.name = TITLE
	_check(editor._save(work_path), "地図の作業ファイルを保存")
	editor.close_tab(editor.doc_i, true)
	_check(editor.open_tab(work_path) >= 0 and editor.map.name == TITLE, "地図の作業ファイルを開き直す")
	_check(editor._export_map(map_path), "戦闘用の地図を書き出す")
	_check(Loader.load_json(map_path).name == TITLE, "書き出した地図は編集後の名前を含む")
	editor.set_mode("motion_maker")
	editor.motion_maker.draft.name = AUTHOR_RIG
	editor.motion_maker._save_to(rig_path)
	var rig := Rig.load_file(rig_path)
	_check(rig.get("name") == AUTHOR_RIG and not rig.get("parts", []).is_empty(), "自作の動きと画像を保存")

	change_scene_to_file("res://scenes/strategy.tscn")
	await scene_changed
	var game := current_scene
	game.set_process(false)
	game._open_city_workshop()
	game._open_strategy_workshop()
	var workshop: Control = game.get_child(game.get_child_count() - 1)
	workshop.selected = "workshop_city"
	workshop._refresh()
	var chooser := _browse(workshop._inspector, workshop, "ゲーム用の地図を選ぶ…")
	if chooser == null:
		_finish(folder)
		return
	chooser.file_selected.emit(ProjectSettings.globalize_path(work_path))
	_check(workshop.doc.get_base("workshop_city").maps.default == "maps/town_workshop.json"
		and workshop._status.text.contains("書き出し"), "作業ファイルには地図を差し替えず書き出しを案内")
	await process_frame
	chooser = _browse(workshop._inspector, workshop, "ゲーム用の地図を選ぶ…")
	if chooser == null:
		_finish(folder)
		return
	var external_map := ProjectSettings.globalize_path(map_path)
	chooser.file_selected.emit(external_map)
	_check(workshop.doc.get_base("workshop_city").maps.default == external_map
		and workshop._status.text.ends_with("city.json"), "拠点に編集した地図を割り当てる")
	await process_frame
	workshop._open_events()
	var events: Control = workshop.get_child(workshop.get_child_count() - 1)
	var shot = events._shot
	shot.select_track(1)
	for button in shot._fields.get_children():
		if button is Button and button.text.ends_with("素材と時間"):
			button.pressed.emit()
			break
	chooser = _browse(shot._fields, shot, "素材を選ぶ…")
	if chooser == null:
		_finish(folder)
		return
	var external_rig := ProjectSettings.globalize_path(rig_path)
	chooser.file_selected.emit(external_rig)
	_check(shot.shot.tracks[1].source == external_rig, "演出の立ち絵に保存した動きを割り当てる")
	events.queue_free()
	await process_frame
	var authored := await _author_skills(workshop)
	if authored.size() != CAPTAINS.size():
		_finish(folder)
		return
	workshop._save(scenario_path)
	workshop.queue_free()
	await process_frame

	workshop = MapEditor.new()
	workshop.play_requested.connect(func(data: Dictionary): game._workshop_scenario = data)
	game.add_child(workshop)
	workshop._load(scenario_path)
	_check(workshop.doc.get_base("workshop_city").maps.default == external_map
		and workshop.doc.data.events[0].nodes[0].shot.tracks[1].source == external_rig, "保存したシナリオを開き直す")
	_check(_as_json(_assignments(workshop.doc.data)) == _as_json(authored), "開き直した作品から四人の技と設定を読み戻す")
	workshop._play()
	workshop.queue_free()
	await process_frame
	game._start_new("blue")
	var intro: Control = game._story_view
	_check(intro != null and intro.flow.current().id == "opening", "作者のシナリオでゲームを始める")
	var track: Dictionary = intro.flow.current().shot.tracks[1]
	var loaded: Dictionary = intro._canvas._rig(track.source)
	_check(loaded.get("name") == AUTHOR_RIG
		and FileAccess.file_exists(Rig.image_path(track.source, String(loaded.parts[0].image))), "ゲーム中の演出が作者のJSONと隣のPNGを読む")
	intro._advance()
	intro._advance()
	intro._footer.get_child(1).pressed.emit()
	intro._footer.get_child(1).pressed.emit()
	await process_frame
	_click(game.overlay, game.base_pos("workshop_west"))
	await process_frame
	var selected: Array[String] = []
	for i in game.person_list.item_count:
		var id: String = game.person_list.get_item_metadata(i)
		if id in CAPTAINS:
			game.person_list.select(i, false)
			game.person_list.multi_selected.emit(i, true)
			selected.append(id)
	if not _check(selected.size() == CAPTAINS.size() and _press(game, "出撃"), "四人を選び、戦略画面の出撃を開く"):
		_finish(folder)
		return
	game.core.rng.seed = 41902
	game.core.weather["center"] = "clear"
	_click(game.overlay, game.base_pos("workshop_city"))
	await process_frame
	if not _check(_press(game.dialog, "戦う（戦闘画面へ）"), "編集した地図へ通常の出撃画面から入る"):
		_finish(folder)
		return
	await scene_changed
	var battle := current_scene
	battle.paused = true
	var sim = battle.sim
	_check(sim.map.name == TITLE and battle.data.stage.map == external_map, "戦闘は書き出した地図をそのまま使う")
	var leaders := {}
	var stage: Dictionary = battle.data.stage
	for i in stage._owners.size():
		var id: String = stage._owners[i]
		if id in CAPTAINS:
			var leader: int = sim.squad_leader[sim.stage_squad_ids[i]]
			leaders[id] = leader
			var skill: Dictionary = authored[id]
			var type: Dictionary = sim.types[sim.utype[leader]]
			_check(_as_json(stage.squads[i].get("leader_skill", {})) == _as_json(skill) and type.has(skill.kind)
				and is_equal_approx(float(type.range), float(skill.reach)), id + " の出撃枠と戦闘の型が制作した技を読む")
	if not _check(leaders.size() == CAPTAINS.size(), "出撃した四人を戦闘に配置する"):
		_finish(folder)
		return
	var observed := {}
	var hits := {leaders.pilot: "槍の命中", leaders.escort: "追尾弾の命中",
		leaders.roundtrip_area: "範囲技の命中"}
	var capture := OS.get_environment("VAHREN_AUTHORED_SKILL_CAMPAIGN_CAPTURE")
	var at := Vector2i(12, 10)
	var before: int = sim.map.h_at(at)
	var changed := false
	while sim.winner == -1 and sim.tick < 9200:
		sim.step()
		changed = changed or sim.map.h_at(at) != before
		if observed.size() < 6:
			_observe_skills(sim, leaders, authored, hits, observed)
			if observed.size() == 6 and not capture.is_empty() and DisplayServer.get_name() != "headless":
				battle._process(0.0)
				await process_frame
				await RenderingServer.frame_post_draw
				var battle_image := root.get_texture().get_image()
				_check(battle_image.get_size() == Vector2i(1920, 1080) and battle_image.save_png(capture) == OK,
					"作品の通常戦闘を1920×1080で記録する")
	print("発動を確認した刻み ", JSON.stringify(observed))
	for key: String in ["槍の命中", "追尾弾の飛行", "追尾弾の命中", "範囲技の溜め", "範囲技の命中", "召喚された弓兵"]:
		_check(observed.has(key), key + " を通常戦闘で観測する")
	_check(sim.winner == 0 and changed, "地図の仕掛けが動き戦闘に勝利する")
	var survivors: Dictionary = Battle.collect(sim, stage).survivors
	_check(survivors.has_all(CAPTAINS) and survivors.size() == stage._owners.size(),
		"元の出撃・防衛枠だけが戦略への帰還結果に載る")
	var caller: int = leaders.roundtrip_summon
	var original_count := 0
	for member: int in sim.squad_members[sim.squad_of[caller]]:
		if member != caller and sim.alive[member] == 1 and sim.summon_sources[member] < 0:
			original_count += 1
	_check(survivors.roundtrip_summon.leader and survivors.roundtrip_summon.troops == original_count,
		"召喚士の帰還兵数に召喚された弓兵を含めない")
	battle._back_to_strategy()
	await scene_changed
	game = current_scene
	game.set_process(false)
	game._close_dialog()
	game._process(0.0)
	_check(game.core.bases["workshop_city"].owner == "blue", "通常戦闘の勝利を戦略上の領地へ反映する")
	_check(game.core.persons["roundtrip_summon"].troops == original_count, "帰還兵数が戦略画面でも一致する")
	var after: Control = game._story_view
	_check(after != null and after.flow.current().id == "return_home", "戦闘から勝利後の演出に進む")
	if after != null:
		after._advance()
		_check(after.flow.current().kind == "end", "シナリオが結末に到達する")
	root.get_node("Bridge").core = null
	_finish(folder)


# 同じ勢力に二人を複製し、四人に一つずつ別の技を作って割り当てる。
func _author_skills(workshop: Control) -> Dictionary:
	workshop._open_people("escort")
	var people := workshop.get_child(workshop.get_child_count() - 1) as Window
	for i in range(2, CAPTAINS.size()):
		if not _check(_press(people, "複製して追加"), "人材の窓で追加用の下書きを作る"):
			return {}
		var id := people.find_child("StrategyPersonId", true, false) as LineEdit
		var label := people.find_child("StrategyPersonName", true, false) as LineEdit
		id.text = CAPTAINS[i]
		id.text_changed.emit(id.text)
		label.text = "水路の術者" if i == 2 else "水路の召喚士"
		label.text_changed.emit(label.text)
		var troops := people.find_child("StrategyPersonTroops", true, false) as SpinBox
		troops.value = 4
		if not _check(_press(people, "追加"), "人材「%s」を保存する" % label.text):
			return {}
	people.queue_free()
	await process_frame
	if not _check(_press(workshop, "技を作る…"), "作品の「技を作る」を開く"):
		return {}
	var window := workshop.get_child(workshop.get_child_count() - 1) as Window
	var assignments := window.find_child("SkillAssignmentPerson", true, false) as OptionButton
	var created := {}
	for i in SKILLS.size():
		var fields: Array = SKILLS[i]
		if not _check(_press(window, fields[0]), String(fields[1]) + " の追加メニューを使う"):
			return {}
		var label := window.find_child("SkillName", true, false) as LineEdit
		label.text = fields[1]
		label.text_changed.emit(label.text)
		var reach := window.find_child("SkillReach", true, false) as SpinBox
		reach.value = fields[3]
		if fields[2] == "summon_wave":
			var unit := window.find_child("SkillSummonUnit", true, false) as OptionButton
			if not _check(_select_option(unit, "archer"), "召喚する兵種を弓兵にする"):
				return {}
		if not _check(_select_option(assignments, CAPTAINS[i]) and _press(window, "選んだ人材に割り当てる"),
				String(fields[1]) + " を指定の人材に割り当てる"):
			return {}
		var skill: Dictionary = _assignments(workshop.doc.data).get(CAPTAINS[i], {})
		if not _check(skill.get("name") == fields[1] and skill.get("kind") == fields[2]
				and is_equal_approx(float(skill.get("reach", 0.0)), float(fields[3])),
				"編集中の人材と技の設定が一致する"):
			return {}
		created[CAPTAINS[i]] = skill.duplicate(true)
	window.queue_free()
	await process_frame
	return created


# 人材と技を同時に読み戻せるよう、IDで照合する。
func _assignments(data: Dictionary) -> Dictionary:
	var catalog: Dictionary = data.get("battle_skills", {})
	var result := {}
	for person: Dictionary in data.persons:
		var skill: String = person.get("battle_skill", "")
		if person.id in CAPTAINS and catalog.has(skill):
			result[person.id] = catalog[skill]
	return result


# JSONで残る値を比較する。個数のintと、読込時の数値表現の違いは吸収する。
func _as_json(value: Variant) -> Variant:
	return JSON.parse_string(JSON.stringify(value))


# 実戦の攻撃者・命中・弾道・召喚元から、技が出た最初の刻みを採取する。
func _observe_skills(sim, leaders: Dictionary, authored: Dictionary, attacks: Dictionary, seen: Dictionary) -> void:
	if not seen.has("追尾弾の飛行"):
		var bows: PackedVector2Array = sim.native.get_homing_shots()
		for point: Vector2 in bows:
			if point.distance_to(sim.pos[leaders.escort]) < 0.25:
				seen["追尾弾の飛行"] = sim.tick
				break
	if not seen.has("範囲技の溜め"):
		var areas: PackedFloat32Array = sim.native.get_area_bursts()
		for i in range(0, areas.size(), 5):
			if int(areas[i]) == leaders.roundtrip_area:
				seen["範囲技の溜め"] = sim.tick
	var events: PackedFloat32Array = sim.native.get_events()
	for i in range(0, events.size(), 5):
		var source := int(events[i + 1])
		var target := int(events[i + 2])
		if int(events[i]) != 0 or not attacks.has(source) or events[i + 4] <= 0.0 \
				or target < 0 or sim.team[source] == sim.team[target]:
			continue
		var key: String = attacks[source]
		if seen.has(key):
			continue
		if source == leaders.pilot:
			var strikes: PackedFloat32Array = sim.native.get_fixed_strikes()
			for j in range(0, strikes.size(), 4):
				var age := strikes[j + 3]
				if int(strikes[j]) == source and age >= float(authored.pilot.hit_start) \
						and age <= float(authored.pilot.hit_end) + 0.0001:
					seen[key] = sim.tick
		elif source == leaders.escort and seen.has("追尾弾の飛行") and (int(events[i + 3]) & 1) != 0:
			seen[key] = sim.tick
		elif source == leaders.roundtrip_area and seen.has("範囲技の溜め"):
			var wait := ceili(float(authored.roundtrip_area.windup) * float(sim.rules.tick_rate))
			if sim.tick - seen["範囲技の溜め"] == wait:
				seen[key] = sim.tick
	if not seen.has("召喚された弓兵"):
		for member in sim.summon_sources.size():
			if sim.summon_sources[member] == leaders.roundtrip_summon and sim.type_ids[sim.utype[member]] == "archer" \
					and sim.team[member] == sim.team[leaders.roundtrip_summon]:
				seen["召喚された弓兵"] = sim.tick
				break


func _select_option(picker: OptionButton, id: String) -> bool:
	for i in picker.item_count:
		if picker.get_item_metadata(i) == id:
			picker.select(i)
			picker.item_selected.emit(i)
			return true
	return false


func _press(parent: Node, title: String) -> bool:
	for button: Button in parent.find_children("*", "Button", true, false):
		if button.text == title and not button.disabled:
			button.pressed.emit()
			return true
	return preload("res://tests/strategy_menu_test_input.gd").press_item(parent, title)


func _click(control: Control, local: Vector2) -> void:
	var point := control.get_global_transform_with_canvas() * local
	for down in [true, false]:
		var click := InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_LEFT
		click.pressed = down
		click.position = point
		click.global_position = point
		root.push_input(click, true)


func _browse(fields: Control, parent: Node, label: String) -> FileDialog:
	for button in fields.get_children():
		if button is Button and button.text == label:
			button.pressed.emit()
			for node in parent.get_children():
				if node is FileDialog:
					_check(node.access == FileDialog.ACCESS_FILESYSTEM, "プロジェクト外のファイルを選べる")
					return node
	_check(false, "選ぶボタンからファイルの窓が開く: " + label)
	return null


func _check(ok: bool, label: String) -> bool:
	if ok:
		passed += 1
	else:
		failed += 1
		print("NG: " + label)
	return ok


func _finish(folder: String) -> void:
	var parts := folder.path_join("guard_parts")
	for file in DirAccess.get_files_at(parts):
		DirAccess.remove_absolute(parts.path_join(file))
	DirAccess.remove_absolute(parts)
	for file in DirAccess.get_files_at(folder):
		DirAccess.remove_absolute(folder.path_join(file))
	DirAccess.remove_absolute(folder)
	print("制作から戦闘まで　成功 %d、失敗 %d" % [passed, failed])
	quit(0 if failed == 0 else 1)
