# #2051 joint_skill の部品の試験。自作の数値だけを使う。
#   原作は joint_skill=on を読むと next_last を on、damage を −3 にする（0x59F73B）。
#   つまり当たりを調べず、消えるときに next3 などの次の部品を全部出す。
#   以前の Ex は next_last が立たず、当たらないつなぎの部品は次の部品を出さなかった（広がる演出が欠けていた）。
# 使い方：godot --headless --path . --script res://tests/check_issue_2051_joint_skill.gd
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
	var joint := Classic.native_part({"joint_skill": true, "time": 1, "next3": ["a", "b"]}, {})
	_check(joint.get("next_last") == true, "joint_skill は next_last を立てる")
	_check(int(joint.get("damage", 0)) == -3, "joint_skill は damage −3（当たりを調べない）")
	var written := Classic.native_part({"joint_skill": "on", "damage": 5}, {})
	_check(int(written.get("damage", 0)) == -3 and written.get("joint_skill") == true, "書いた damage より joint_skill が勝つ（on の文字も読む）")
	var plain := Classic.native_part({"time": 1, "next3": ["a"]}, {})
	_check(not plain.has("next_last"), "joint_skill が無ければ変えない")
	_spawn_check()
	print("check_issue_2051_joint_skill: %d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)


# 戦闘で：入口 → つなぎ（joint_skill、time 1）→ next3 の 3 つの輪が全部出る。
func _spawn_check() -> void:
	if not _check(ClassDB.class_has_method("BattleNative", "fire_classic_part"), "戦闘ライブラリが技を撃てる"):
		return
	var data := Loader.load_all()
	var map := Map.new()
	map.setup(Map.blank_dict(30, 20), data.terrains, data.rules, data.objects)
	var ring := {"func": "missile", "w": 77, "h": 77, "time": 20, "speed": 0, "far": true, "bright": true}
	var skills := {"t2051_world": {"name": "広がる輪", "kind": "classic", "entry": "go", "parts": {
		"go": {"func": "missile", "check": 320, "range": 320, "w": 8, "h": 8, "speed": 0, "time": 1,
			"next3": ["js"], "next_last": true},
		"js": {"joint_skill": true, "time": 1, "next3": ["r1", "r2", "r3"]},
		"r1": ring, "r2": ring.duplicate(), "r3": ring.duplicate()}}}
	var chip: Dictionary = data.units.soldier.chip
	var body := {"name": "立つ人", "hp": 100000, "attack": 0, "defense": 0, "speed": 100, "move": 0.0,
		"range": 0.3, "radius": 0.45, "cooldown": 1.0, "chip": chip}
	var types := {"t2051_body": body}
	var squads := [
		{"team": 0, "leader": "t2051_body", "x": 6, "y": 8, "facing": [1, 0], "hold": true, "troops": [],
			"leader_skill": skills.t2051_world, "leader_classic": Classic.resolve(skills.t2051_world, "t2051_world", skills)},
		{"team": 1, "leader": "t2051_body", "x": 10, "y": 8, "facing": [-1, 0], "hold": true, "troops": []},
	]
	var stage := {"_owners": ["t2051_a", "t2051_b"], "_attack_team": 0, "squads": squads, "combat": "vt",
		"_growth_rules": Growth.rules_with(NO_LEVEL), "_battle_transform_skills": skills}
	var rules: Dictionary = data.rules.duplicate(true)
	rules["time_limit_sec"] = 600
	var sim := Sim.new()
	sim.setup(map, stage, types, rules, 2051, [], {}, data.move_types)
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
	_check(most == 3, "つなぎの部品が消えるとき、next3 の輪が 3 つとも出る（%d）" % most)


func _check(ok: bool, label: String) -> bool:
	if ok:
		passed += 1
	else:
		failed += 1
		print("  失敗：", label)
	return ok
