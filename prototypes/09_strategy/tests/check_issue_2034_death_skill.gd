# #2034 倒れたときの技（兵種の death_skill）の試験。自作の数値だけを使う。
#   ・death_skill のある人が倒れると、倒れた所からその技が出る（原作 skillTroop の dead_ok）。
#   ・death_skill の無い人が倒れても何も出ない。撃てない技の名前は警告だけで止まらない。
# 使い方：godot --headless --path . --script res://tests/check_issue_2034_death_skill.gd
extends SceneTree

const Classic := preload("res://scripts/classic_skill.gd")
const Loader := preload("res://scripts/data_loader.gd")
const Map := preload("res://scripts/battle_map.gd")
const Sim := preload("res://scripts/battle_sim.gd")
const Growth := preload("res://scripts/growth.gd")
const NO_LEVEL := {"exp": 100000000, "exp_mul": 1.0, "level_max": 7}
const RATE := 30

var passed := 0
var failed := 0
var data := {}


func _initialize() -> void:
	if _check(ClassDB.class_has_method("BattleNative", "fire_classic_part"), "戦闘ライブラリが技を撃てる"):
		data = Loader.load_all()
		var with_skill := _run("t2034_boom")
		_check(with_skill.died >= 0, "death_skill のある人が倒れる（%d 刻み）" % with_skill.died)
		_check(with_skill.boom_after >= 0, "倒れた後に倒れたときの技が出る")
		_check(with_skill.boom_before == 0, "倒れる前には出ない")
		var without := _run("")
		_check(without.died >= 0 and without.boom_after < 0, "death_skill が無ければ何も出ない")
		var wrong := _run("t2034_none")
		_check(wrong.died >= 0 and wrong.boom_after < 0, "無い技の名前でも止まらない")
	print("check_issue_2034_death_skill: %d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)


func _check(ok: bool, label: String) -> bool:
	if ok:
		passed += 1
	else:
		failed += 1
		print("  失敗：", label)
	return ok


func _run(death_skill: String) -> Dictionary:
	var map := Map.new()
	map.setup(Map.blank_dict(30, 20), data.terrains, data.rules, data.objects)
	var skills := {
		"t2034_boom": {"name": "倒れたときの光", "kind": "classic", "entry": "a", "parts": {
			"a": {"func": "missile", "w": 96, "h": 96, "time": 40, "speed": 0, "bright": true}}},
		"t2034_hit": {"name": "叩く", "kind": "classic", "entry": "a", "parts": {
			"a": {"func": "missile", "check": 320, "w": 32, "h": 32, "time": 30, "speed": 8, "str": {"type": "fix", "pct": 500}}}},
	}
	var chip: Dictionary = data.units.soldier.chip
	var martyr := {"name": "倒れる人", "hp": 50, "attack": 0, "defense": 0, "speed": 100, "move": 0.0,
		"range": 0.3, "radius": 0.45, "cooldown": 1.0, "chip": chip}
	if not death_skill.is_empty():
		martyr["death_skill"] = death_skill
	var types := {
		"t2034_martyr": martyr,
		"t2034_foe": {"name": "倒す人", "hp": 100000, "attack": 20, "defense": 0, "speed": 100, "move": 0.0,
			"range": 0.4, "radius": 0.45, "cooldown": 0.6, "chip": chip},
	}
	var squads := [
		{"team": 0, "leader": "t2034_martyr", "x": 6, "y": 8, "facing": [1, 0], "hold": true, "troops": []},
		# 決着しないよう、離れた所に味方をもう1人置く（決着した刻みには倒れたときの技を撃たない）。
		{"team": 0, "leader": "t2034_foe", "x": 2, "y": 18, "facing": [1, 0], "hold": true, "troops": []},
		{"team": 1, "leader": "t2034_foe", "x": 10, "y": 8, "facing": [-1, 0], "hold": true, "troops": [],
			"leader_skill": skills.t2034_hit, "leader_classic": Classic.resolve(skills.t2034_hit, "t2034_hit", skills)},
	]
	var stage := {"_owners": ["t2034_a", "t2034_b"], "_attack_team": 1, "squads": squads, "combat": "vt",
		"_growth_rules": Growth.rules_with(NO_LEVEL), "_battle_transform_skills": skills}
	var rules: Dictionary = data.rules.duplicate(true)
	rules["time_limit_sec"] = 600
	var sim := Sim.new()
	sim.setup(map, stage, types, rules, 2034, [], {}, data.move_types)
	sim.set_auto(0, false)
	sim.set_auto(1, false)
	var died := -1
	var before := 0
	var after := -1
	for tick in 15 * RATE:
		sim.step()
		if died < 0 and sim.alive[0] == 0:
			died = tick
		var shots: PackedFloat32Array = sim.native.get_classic_shots()
		var ids: PackedInt32Array = sim.native.get_classic_shot_ids()
		for j in ids.size():
			var w := shots[j * 8 + 5]
			if absf(w) >= 90.0:
				if died < 0:
					before += 1
				elif after < 0:
					after = tick
		if died >= 0 and tick > died + 30:
			break
	return {"died": died, "boom_before": before, "boom_after": after}
