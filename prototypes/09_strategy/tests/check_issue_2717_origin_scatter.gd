# #2717 origin を持つ静止弾は、射程があっても散布した所に出ること。自作の数値だけを使う。
# 使い方：godot --headless --path . --script res://tests/check_issue_2717_origin_scatter.gd
extends SceneTree

const Classic := preload("res://scripts/classic_skill.gd")
const Loader := preload("res://scripts/data_loader.gd")
const Map := preload("res://scripts/battle_map.gd")
const Sim := preload("res://scripts/battle_sim.gd")

var passed := 0
var failed := 0
var data := {}


func _initialize() -> void:
	data = Loader.load_all()
	var owner := Vector2(6, 8)
	var near := _spawns(false)
	_check(near.size() == 8 and near.all(func(p: Vector2): return p.distance_to(owner) < 0.01),
		"origin の無い部品は発生元のまま %s" % [near])
	var spread := _spawns(true)
	_check(spread.size() == 8 and spread.any(func(p: Vector2): return p.distance_to(owner) > 0.5),
		"origin のある部品は散布した所に出る %s" % [spread])
	# 散布は 100px（約3.2マス）まで。遠い目標を射程へ寄せた分は位置に足さない。
	_check(spread.all(func(p: Vector2): return p.distance_to(owner) <= 100.0 / 32.0 + 0.01), "発生元から散布の半径の中 %s" % [spread])
	print("check_issue_2717_origin_scatter: %d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)


func _check(ok: bool, label: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		print("  失敗：", label)


# 射程より遠い相手へ8回撃ち、弾が出た位置（マス）を返す。
func _spawns(with_origin: bool) -> Array:
	var units: Dictionary = data.units.duplicate(true)
	units["so_unit"] = data.units.soldier.merged({"name": "試し", "hp": 1000, "atk": 0, "speed": 0.0}, true)
	var map := Map.new()
	map.setup(Map.blank_dict(40, 24), data.terrains, data.rules, data.objects)
	var squads := [
		{"team": 0, "leader": "so_unit", "x": 6, "y": 8, "facing": [1, 0], "hold": true, "troops": []},
		{"team": 1, "leader": "so_unit", "x": 30, "y": 8, "facing": [-1, 0], "hold": true, "troops": []},
	]
	var sim := Sim.new()
	sim.setup(map, {"_owners": ["so_a", "so_b"], "_attack_team": 0, "squads": squads}, units, data.rules.duplicate(true),
		2717, [], data.effects, data.move_types)
	sim.set_auto(0, false)
	sim.set_auto(1, false)
	var part := {"func": "missile", "speed": 0, "range": 160, "time": 20, "random_space": 100, "random_space_min": 40, "damage": -2}
	if with_origin:
		part["origin"] = true
	var id: int = sim.native.add_classic_part(Classic.native_part(part, {}))
	var out := []
	for i in 8:
		sim.native.fire_classic_part(id, sim.squad_leader[sim.stage_squad_ids[0]], sim.squad_leader[sim.stage_squad_ids[1]], -1)
	var shots: PackedFloat32Array = sim.native.get_classic_shots()
	for k in range(0, shots.size(), 8):
		out.append(Vector2(shots[k + 1], shots[k + 2]))
	return out
