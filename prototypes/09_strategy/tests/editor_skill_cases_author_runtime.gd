# 作者画面で設定した発動条件を保存し、全種類の通常戦闘の発動と照合する。
extends "res://tests/editor_skill_cast_lua.gd"

const CasesMap := preload("res://scripts/battle_map.gd")
const CasesSim := preload("res://scripts/battle_sim.gd")
const CasesSkill := preload("res://scripts/combat_skill.gd")
const FIRST_TICK := 15
const CASES := [
	["槍突き", "get_fixed_strikes", 220],
	["追尾弾", "get_homing_shots", 220], ["貫通弾", "get_piercing_shots", 220],
	["光線", "get_instant_beams", 220], ["跳ね返る弾", "get_ricochet_shots", 220],
	["連鎖弾", "get_chain_shots", 220], ["範囲技", "get_area_bursts", 220],
	["放物線の弾", "get_arc_shots", 220], ["落下弾", "get_arc_shots", 220],
	["地面に残る技", "get_ground_fields", 220], ["周回する技", "get_ground_fields", 220],
	["召喚", "get_summon_casts", 220], ["回復", "get_heal_events", 120],
]


# 同じ画面から作った全種類を一つの作品として開き直す。
func _run() -> void:
	root.size = Vector2i(1920, 1080)
	var editor := Editor.new()
	editor.initial_data = Loader.load_json("res://data/strategy/city_workshop.json")
	root.add_child(editor)
	await process_frame
	var ids := PackedStringArray()
	if _check(_press(editor, "技を作る…"), "制作画面を開く"):
		var dialog := editor.get_child(editor.get_child_count() - 1) as AcceptDialog
		for row: Array in CASES:
			ids.append(await _author_case(dialog, row[0], row[2]))
	var scenario_path := "user://skill-cases-%d.json" % Time.get_ticks_usec()
	var reopened := Editor.Document.new()
	var loaded: bool = ids.size() == CASES.size() and not ids.has("") 		and editor.doc.save(scenario_path) == OK and reopened.open(scenario_path) == OK
	if _check(loaded, "十三種類の発動条件を含む作品を保存して開き直す"):
		var fixture := Loader.load_all(Loader.load_json("res://data/stage_motion.json"))
		for i in CASES.size():
			_check_runtime(reopened.data.battle_skills[ids[i]], CASES[i], fixture)
	if FileAccess.file_exists(scenario_path):
		DirAccess.remove_absolute(scenario_path)
	editor.queue_free()
	await process_frame
	print("十三種類の技の制作・発動条件　成功 %d、失敗 %d" % [_passed, _failed])
	quit(int(_failed > 0))


# 体力の異なる敵と味方を値で区別し、正しい候補だけが許可される条件を作る。
func _author_case(skills: Window, title: String, maximum: int) -> String:
	if not _check(_press(skills, "技を追加", true) and _press(skills, title + "を追加"), title + "を制作"):
		return ""
	var id: String = skills.get("_active")
	var dialog := await _open_cast_form(skills)
	if not _check(dialog != null and dialog.visible, title + "の発動条件を開く"):
		return ""
	var source := dialog.find_child("SkillCastLuaSource", true, false) as CodeEdit
	var trial := dialog.find_child("SkillCastLuaTry", true, false) as Button
	var tick := dialog.find_child("SkillCastLuaTick", true, false) as SpinBox
	var target := dialog.find_child("SkillCastLuaTargetMaxHp", true, false) as SpinBox
	var notice := dialog.find_child("SkillCastLuaProblem", true, false) as Label
	source.text = _condition(maximum)
	target.value = maximum
	tick.value = FIRST_TICK - 1
	_click_cast_button(dialog, trial)
	await process_frame
	var early := notice.text.contains("保留")
	tick.value = FIRST_TICK
	target.value = 250
	_click_cast_button(dialog, trial)
	await process_frame
	var mismatched := notice.text.contains("保留")
	target.value = maximum
	_click_cast_button(dialog, trial)
	await process_frame
	_check(early and mismatched and notice.text.contains("発動できます"),
		title + "は一刻早い場合と別の対象を保留し、指定条件だけ発動可能")
	if title == "回復":
		await _capture_cast_form(dialog, source, trial)
	_click_cast_button(dialog, dialog.get_ok_button())
	await process_frame
	_check(not is_instance_valid(dialog), title + "の発動条件を確定")
	return id


func _condition(maximum: int) -> String:
	return "return battle_tick() >= %d and has_target() and target_max_hp() == %d" % [FIRST_TICK, maximum]


# 通常の戦闘計算で、固定した敵と負傷した味方から対象を選ぶ。
func _check_runtime(skill: Dictionary, row: Array, fixture: Dictionary) -> void:
	var title: String = row[0]
	var maximum: int = row[2]
	if not _check(skill.get("cast_lua") == _condition(maximum) and CasesSkill.valid(skill),
			title + "のLua本文と技が開き直した作品に残る"):
		return
	var sim := _battle(skill, fixture, maximum == 120)
	if not _check(sim.squad_leader.size() >= 2, title + "の戦闘の部隊を配置"):
		return
	var first := -1
	for i in 30:
		sim.step()
		if not sim.native.call(row[1]).is_empty():
			first = sim.tick
			break
	_check(first == FIRST_TICK, "%sは下見が発動可になる刻みに実戦で開始（実測 %d）" % [title, first])
	if maximum == 120:
		var hits: PackedFloat32Array = sim.native.get_heal_events()
		_check(hits.size() == 3 and hits[1] == sim.squad_leader[2],
			"回復は敵でも術者でもなく負傷した味方に届く")

	var outside := _battle(skill, fixture, maximum == 120, false)
	var silent := true
	for i in 30:
		outside.step()
		silent = silent and outside.native.call(row[1]).is_empty()
	_check(silent, title + "は同じLuaが真でも、候補が射程外なら発動しない")


func _battle(skill: Dictionary, fixture: Dictionary, healing: bool, in_range := true) -> CasesSim:
	var map := CasesMap.new()
	map.setup(CasesMap.blank_dict(18, 14), fixture.terrains, fixture.rules, fixture.objects)
	var common := {"atk": 12.0, "def": 0.0, "speed": 0.0, "range": 0.01, "radius": 0.25, "cooldown": 0.1}
	var unit: Dictionary = fixture.units.soldier.merged(common, true)
	var units := {"caster": unit.merged({"hp": 250.0}, true), "guard": unit.merged({"hp": 220.0}, true),
		"patient": unit.merged({"hp": 120.0}, true), "soldier": unit}
	var stage := {"squads": [
		{"team": 0, "leader": "caster", "x": 4.5, "y": 5.5, "facing": [1, 0], "hold": true, "troops": [], "leader_skill": skill},
		{"team": 1, "leader": "guard", "x": 6.5 if in_range else 16.5, "y": 5.5, "facing": [-1, 0], "hold": true, "troops": []},
	]}
	var patient_x := 16.5 if healing and not in_range else 4.5
	stage.squads.append({"team": 0, "leader": "patient", "x": patient_x, "y": 3.5,
		"facing": [1, 0], "hold": true, "troops": []})
	var sim := CasesSim.new()
	sim.setup(map, stage, units, fixture.rules, 412, [], fixture.effects, fixture.move_types)
	if sim.squad_leader.size() < stage.squads.size():
		return sim
	sim.set_auto(0, false)
	sim.set_auto(1, false)
	sim.order_attack(0, 1)
	if healing:
		sim.native.add_hazard({"shape": "circle", "center": Vector2(patient_x, 3.5), "radius": 0.2, "t0": 4, "t1": 5, "dps": 1200.0})
	return sim
