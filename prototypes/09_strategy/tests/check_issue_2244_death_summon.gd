# #2244 倒れたときの技（death_skill、原作の break）からの召喚の試験。自作の数値だけを使う。
#   ・倒れたときの技に召喚の部品があれば、倒れた後でも兵種を呼ぶ（原作の JOKER の break → 呼び直し）。
#   ・呼ばれたユニットは倒れた人の味方で、呼び手の番号は倒れた人。
# 使い方：godot --headless --path . --script res://tests/check_issue_2244_death_summon.gd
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
		var called := _run("t2244_call")
		_check(called.died >= 0, "death_skill のある人が倒れる（%d 刻み）" % called.died)
		_check(called.imps == 1, "倒れた後に呼ぶ（%d 体）" % called.imps)
		_check(called.team_ok and called.source_ok, "呼ばれたユニットは倒れた人の味方で、呼び手は倒れた人")
		_check(called.plain_imps == 0, "倒れた人から倒れたときの技でない形で同じ部品を撃っても呼ばない（%d 体）" % called.plain_imps)
		var without := _run("")
		_check(without.died >= 0 and without.imps == 0, "death_skill が無ければ呼ばない")
	print("check_issue_2244_death_summon: %d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)


func _check(ok: bool, label: String) -> bool:
	if ok:
		passed += 1
	else:
		failed += 1
		print("  失敗：", label)
	return ok


func _make_sim(death_skill: String) -> Sim:
	var map := Map.new()
	map.setup(Map.blank_dict(30, 20), data.terrains, data.rules, data.objects)
	var skills := {
		"t2244_call": {"name": "倒れたときの呼び出し", "kind": "classic", "entry": "a", "parts": {
			"a": {"func": "summon", "add": "t2244_imp", "range": 0}}},
		"t2244_hit": {"name": "叩く", "kind": "classic", "entry": "a", "parts": {
			"a": {"func": "missile", "check": 320, "w": 32, "h": 32, "time": 30, "speed": 8, "str": {"type": "fix", "pct": 500}}}},
	}
	var chip: Dictionary = data.units.soldier.chip
	var martyr := {"name": "倒れる人", "hp": 50, "attack": 0, "defense": 0, "speed": 100, "move": 0.0,
		"range": 0.3, "radius": 0.45, "cooldown": 1.0, "chip": chip}
	if not death_skill.is_empty():
		martyr["death_skill"] = death_skill
	var types := {
		"t2244_martyr": martyr,
		"t2244_imp": {"name": "呼ばれた小鬼", "hp": 100000, "attack": 0, "defense": 0, "speed": 100, "move": 0.0,
			"range": 0.3, "radius": 0.45, "cooldown": 1.0, "chip": chip},
		"t2244_foe": {"name": "倒す人", "hp": 100000, "attack": 20, "defense": 0, "speed": 100, "move": 0.0,
			"range": 0.4, "radius": 0.45, "cooldown": 0.6, "chip": chip},
	}
	var squads := [
		{"team": 0, "leader": "t2244_martyr", "x": 6, "y": 8, "facing": [1, 0], "hold": true, "troops": []},
		# 決着しないよう、離れた所に味方をもう1人置く（決着した刻みには倒れたときの技を撃たない）。
		{"team": 0, "leader": "t2244_foe", "x": 2, "y": 18, "facing": [1, 0], "hold": true, "troops": []},
		{"team": 1, "leader": "t2244_foe", "x": 10, "y": 8, "facing": [-1, 0], "hold": true, "troops": [],
			"leader_skill": skills.t2244_hit, "leader_classic": Classic.resolve(skills.t2244_hit, "t2244_hit", skills)},
	]
	var stage := {"_owners": ["t2244_a", "t2244_b"], "_attack_team": 1, "squads": squads, "combat": "vt",
		"_growth_rules": Growth.rules_with(NO_LEVEL), "_battle_transform_skills": skills}
	var rules: Dictionary = data.rules.duplicate(true)
	rules["time_limit_sec"] = 600
	var sim := Sim.new()
	sim.setup(map, stage, types, rules, 2244, [], {}, data.move_types)
	sim.set_auto(0, false)
	sim.set_auto(1, false)
	return sim


func _run(death_skill: String) -> Dictionary:
	var sim := _make_sim(death_skill)
	var died := -1
	for tick in 15 * RATE:
		sim.step()
		if died < 0 and sim.alive[0] == 0:
			died = tick
		if died >= 0 and tick > died + 90:
			break
	var imps := _count_imps(sim)
	# 否定側：倒れた人から、倒れたときの技でない形（death_skill=false）で同じ部品を撃っても呼ばない。
	var plain_imps := 0
	if not death_skill.is_empty() and died >= 0:
		var part := sim._death_skill_part(death_skill)
		sim.native.fire_classic_part(part, 0, -1, -1, true, false)
		for i in 60:
			sim.step()
		plain_imps = _count_imps(sim) - imps

	var team_ok := true
	var source_ok := true
	for u in sim.n:
		if sim.type_ids[sim.utype[u]] == "t2244_imp":
			team_ok = team_ok and sim.team[u] == 0
			source_ok = source_ok and u < sim.summon_sources.size() and sim.summon_sources[u] == 0
	return {"died": died, "imps": imps, "team_ok": team_ok, "source_ok": source_ok, "plain_imps": plain_imps}


func _count_imps(sim: Sim) -> int:
	var count := 0
	for u in sim.n:
		if sim.type_ids[sim.utype[u]] == "t2244_imp":
			count += 1
	return count
