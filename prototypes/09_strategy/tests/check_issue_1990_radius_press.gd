# #1990 押し合いの半径（原作 radius_press）：兵種に radius_press（マス）があれば、人どうしの押し合いにだけそれを使う。
#   書いていなければ今までどおり radius で押し合う。当たりや目標選びは radius のまま。自作の数値だけを使う。
# 使い方：godot --headless --path . --script res://tests/check_issue_1990_radius_press.gd
extends SceneTree

const Loader := preload("res://scripts/data_loader.gd")
const Map := preload("res://scripts/battle_map.gd")
const Sim := preload("res://scripts/battle_sim.gd")
const EffectData := preload("res://scripts/effect_data.gd")

var passed := 0
var failed := 0
var data := {}


func _initialize() -> void:
	data = Loader.load_all()
	var plain := _gap({})
	_check(plain >= 1.1, "radius_press が無ければ radius（0.6）どうしで押し合う（間 %.2f）" % plain)
	var small := _gap({"radius_press": 0.2})
	_check(small >= 0.3 and small < 0.6, "radius_press 0.2 なら 0.2 どうしで押し合う（間 %.2f）" % small)
	var bad := _gap({"radius_press": -1.0})
	_check(absf(bad - plain) < 0.001, "範囲の外の値は使わない（radius のまま、間 %.2f）" % bad)
	print("check_issue_1990_radius_press: %d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)


func _check(ok: bool, label: String) -> bool:
	if ok:
		passed += 1
	else:
		failed += 1
		print("  失敗：", label)
	return ok


# 同じ所に置いた味方の隊長2人を少し動かし、離れた間（マス）を返す。
func _gap(extra: Dictionary) -> float:
	var units: Dictionary = data.units.duplicate(true)
	units["rp_body"] = data.units.soldier.merged({"name": "押す人", "hp": 1000, "atk": 0, "radius": 0.6}, true).merged(extra, true)
	units["rp_foe"] = data.units.soldier.merged({"name": "的", "hp": 1000, "atk": 0}, true)
	var map := Map.new()
	map.setup(Map.blank_dict(40, 24), data.terrains, data.rules, data.objects)
	var squads := [
		{"team": 0, "leader": "rp_body", "x": 10, "y": 12, "facing": [1, 0], "hold": true, "troops": []},
		{"team": 0, "leader": "rp_body", "x": 10, "y": 12, "facing": [1, 0], "hold": true, "troops": []},
		{"team": 1, "leader": "rp_foe", "x": 36, "y": 4, "facing": [-1, 0], "hold": true, "troops": []},
	]
	var stage := {"_owners": ["rp_a", "rp_b"], "_attack_team": 0, "squads": squads}
	var rules: Dictionary = data.rules.duplicate(true)
	rules["time_limit_sec"] = 300
	var sim := Sim.new()
	sim.setup(map, stage, units, rules, 17, [], EffectData.effects_v2(data.effects), data.move_types)
	sim.set_auto(0, false)
	sim.set_auto(1, false)
	for i in 120:
		sim.step()
	return (sim.pos[0] as Vector2).distance_to(sim.pos[1])
