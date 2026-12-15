# #2231、#2327 合成した通常弾を戦闘に登録し、幅77の子の数で選択を検証する。
extends SceneTree
const Classic := preload("res://scripts/classic_skill.gd")
const Loader := preload("res://scripts/data_loader.gd")
const Map := preload("res://scripts/battle_map.gd")
const Sim := preload("res://scripts/battle_sim.gd")
const Growth := preload("res://scripts/growth.gd")
const NO_LEVEL := {"exp": 100000000, "exp_mul": 1.0, "level_max": 7}

var passed := 0
var failed := 0


func _initialize() -> void:
	var refs := []
	refs.resize(128)
	refs.fill("r1")
	_check(not Classic.part_problem({"next2": refs}).is_empty(), "通常設定は32件まで")
	_check(Classic.part_problem({"vt_chain": true, "next2": refs}).is_empty(), "原作順は128枠まで")
	_check(not Classic.part_problem({"vt_chain": true, "pair_next": refs}).is_empty(), "同時発生の上限は不変")
	refs.append("r1")
	_check(not Classic.part_problem({"vt_chain": true, "next3": refs}).is_empty(), "129枠は拒否")
	_spawn_check({"next2": ["r1", "r1", "r2"]}, 3)
	_spawn_check({"vt_chain": true, "next2": ["r1", "r1", "r2"]}, 1)
	_spawn_check({"vt_chain": true, "next3": ["r1", "blank", "r2"]}, 1)
	_spawn_check({"vt_chain": true, "next_order": true, "next3": ["r1", "r1", "r2"], "next": ["r1"]}, 3)
	print("check_issue_2231_chain: %d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)



func _spawn_check(fields: Dictionary, expected: int) -> void:
	if not _check(ClassDB.class_has_method("BattleNative", "fire_classic_part"), "戦闘ライブラリが技を撃てる"):
		return
	var data := Loader.load_all()
	var map := Map.new()
	map.setup(Map.blank_dict(30, 20), data.terrains, data.rules, data.objects)
	var ring := {"func": "missile", "w": 77, "h": 77, "time": 20, "speed": 0, "far": true, "bright": true}
	var skills := {"t2231_world": {"name": "広がる輪", "kind": "classic", "entry": "go", "parts": {
		"go": {"func": "missile", "check": 320, "range": 320, "w": 8, "h": 8, "speed": 0, "time": 1,
			"next3": ["js"], "next_last": true},
		"js": {"joint_skill": true, "time": 1}.merged(fields), "blank": {"vt_blank": true},
		"r1": ring, "r2": ring.duplicate()}}}
	var chip: Dictionary = data.units.soldier.chip
	var body := {"name": "立つ人", "hp": 100000, "attack": 0, "defense": 0, "speed": 100, "move": 0.0,
		"range": 0.3, "radius": 0.45, "cooldown": 1.0, "chip": chip}
	var types := {"t2231_body": body}
	var squads := [
		{"team": 0, "leader": "t2231_body", "x": 6, "y": 8, "facing": [1, 0], "hold": true, "troops": [],
			"leader_skill": skills.t2231_world, "leader_classic": Classic.resolve(skills.t2231_world, "t2231_world", skills)},
		{"team": 1, "leader": "t2231_body", "x": 10, "y": 8, "facing": [-1, 0], "hold": true, "troops": []},
	]
	var stage := {"_owners": ["t2231_a", "t2231_b"], "_attack_team": 0, "squads": squads, "combat": "vt",
		"_growth_rules": Growth.rules_with(NO_LEVEL), "_battle_transform_skills": skills}
	var rules: Dictionary = data.rules.duplicate(true)
	rules["time_limit_sec"] = 600
	var sim := Sim.new()
	sim.setup(map, stage, types, rules, 2231, [], {}, data.move_types)
	sim.set_auto(0, false)
	sim.set_auto(1, false)
	var most := 0
	for tick in 4 * 30:
		sim.step()
		var shots: PackedFloat32Array = sim.native.get_classic_shots()
		var rings := 0
		for j in shots.size() / 8:
			if is_equal_approx(shots[j * 8 + 5], 77.0):
				rings += 1
		most = maxi(most, rings)
	_check(most == expected, "同時に現れた輪 %d、期待値 %d" % [most, expected])


func _check(ok: bool, label: String) -> bool:
	if ok:
		passed += 1
	else:
		failed += 1
		print("  失敗：", label)
	return ok
