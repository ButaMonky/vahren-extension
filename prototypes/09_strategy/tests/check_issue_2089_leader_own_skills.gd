# #2089 隊長の型を作り直したとき（本人の補正・能力を上げる技など）も、兵種の欄 classic_skills の技を持ち続ける。
#   今までは作り直すと技が外れ、隊長だけ技を使わなかった。自作の数値だけを使う。
# 使い方：godot --headless --path . --script res://tests/check_issue_2089_leader_own_skills.gd
extends SceneTree

const Loader := preload("res://scripts/data_loader.gd")
const Map := preload("res://scripts/battle_map.gd")
const Sim := preload("res://scripts/battle_sim.gd")
const Growth := preload("res://scripts/growth.gd")
const EffectData := preload("res://scripts/effect_data.gd")
const TypeSkills := preload("res://tests/check_classic_type_skills.gd")
const NO_LEVEL := {"exp": 100000000, "exp_mul": 1.0, "level_max": 7}
const EV_HIT := 0

var passed := 0
var failed := 0
var data := {}


func _initialize() -> void:
	data = Loader.load_all()
	var plain := _leader_hits({})
	var boosted := _leader_hits({"atk": 1})
	_check(plain > 0, "補正の無い隊長は兵種の技で当てる（%d 回）" % plain)
	_check(boosted > 0, "補正で型を作り直した隊長も兵種の技で当てる（%d 回）" % boosted)
	print("check_issue_2089_leader_own_skills: %d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)


func _check(ok: bool, label: String) -> bool:
	if ok:
		passed += 1
	else:
		failed += 1
		print("  失敗：", label)
	return ok


# 兵種の技だけを持つ隊長（部下なし）が、届く所の的に当てた回数。bonuses は隊長の本人の補正。
func _leader_hits(bonuses: Dictionary) -> int:
	var units: Dictionary = data.units.duplicate(true)
	units["ts_gun"] = data.units.soldier.merged({"name": "兵", "hp": 1000, "atk": 30, "speed": 0.0, "classic_skills": ["ts_shot"]}, true)
	units["ts_foe"] = data.units.soldier.merged({"name": "的", "hp": 100000, "atk": 0, "def": 0, "speed": 0.0}, true)
	var map := Map.new()
	map.setup(Map.blank_dict(40, 24), data.terrains, data.rules, data.objects)
	var squads := [
		{"team": 0, "leader": "ts_gun", "x": 6, "y": 12, "facing": [1, 0], "hold": true, "troops": [], "leader_battle_bonuses": bonuses},
		{"team": 1, "leader": "ts_foe", "x": 14, "y": 12, "facing": [-1, 0], "hold": true, "troops": []},
	]
	var stage := {"_owners": ["ts_a", "ts_b"], "_attack_team": 0, "squads": squads, "_growth_rules": Growth.rules_with(NO_LEVEL),
		"_battle_transform_skills": {"ts_shot": TypeSkills.shot("試しの弾", 600)}}
	var rules: Dictionary = data.rules.duplicate(true)
	rules["time_limit_sec"] = 300
	var sim := Sim.new()
	sim.setup(map, stage, units, rules, 13, [], EffectData.effects_v2(data.effects), data.move_types)
	sim.set_auto(0, false)
	sim.set_auto(1, false)
	var leader: int = sim.squad_leader[sim.stage_squad_ids[0]]
	var hits := 0
	for i in 600:
		sim.step()
		var ev: PackedFloat32Array = sim.native.get_events()
		for k in range(0, ev.size(), 5):
			if int(ev[k]) == EV_HIT and int(ev[k + 1]) == leader:
				hits += 1
	return hits
