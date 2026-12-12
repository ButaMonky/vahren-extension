# 様子の合図の計測（#1578 段階 H2、docs/codex/tasks/BATTLE-HOOKS.md §9 H2-6）。合否ではなく数字を表示する。
#   ユニット 2000・様子の合図の登録 256 件（体力・状態・区域・触れた）で、1刻みの合図の処理（_fire_hooks）の平均時間を出す。
# 使い方：godot --headless --path . --script res://tests/bench_battle_hooks.gd
extends SceneTree

const Loader := preload("res://scripts/data_loader.gd")
const Map := preload("res://scripts/battle_map.gd")
const Sim := preload("res://scripts/battle_sim.gd")
const Growth := preload("res://scripts/growth.gd")
const EffectData := preload("res://scripts/effect_data.gd")
const Hooks := preload("res://scripts/battle_hooks.gd")
const TICKS := 60


func _initialize() -> void:
	var data := Loader.load_all()
	var effects := EffectData.effects_v2(data.effects)
	var units: Dictionary = data.units.duplicate(true)
	units["bench_dummy"] = data.units.soldier.merged({"hp": 100000, "atk": 0, "speed": 0.0}, true)
	var hooks: Array = []
	for i in 16:
		hooks.append({"name": "n%d" % i, "lua": "local x = 1"})
	var squads: Array = []
	var owners: Array = []
	for i in 40:
		var troops: Array = [{"type": "bench_dummy", "count": 49}]
		squads.append({"team": i % 2, "leader": "bench_dummy", "x": 2.5 + float(i % 20) * 1.2, "y": 4.0 + float(i / 20) * 12.0 + float(i % 3),
			"facing": [1, 0], "hold": true, "troops": troops})
		owners.append("bench_%d" % i)
	squads[0]["leader_skill"] = {"name": "計測", "kind": "passive", "hooks": hooks}
	var map := Map.new()
	map.setup(Map.blank_dict(40, 40), data.terrains, data.rules, data.objects)
	map.areas["zone"] = Rect2i(Vector2i(5, 5), Vector2i(10, 10))
	var stage := {"_owners": owners, "_attack_team": 0, "squads": squads, "_growth_on": true,
		"_growth_rules": Growth.rules_with({"exp": 100000000, "exp_mul": 1.0, "level_max": 7})}
	var sim := Sim.new()
	sim.setup(map, stage, units, data.rules.duplicate(true), 43, [], effects, data.move_types)
	sim.set_auto(0, false)
	sim.set_auto(1, false)
	var skill: String = sim.type_ids[sim.utype[sim.squad_leader[sim.stage_squad_ids[0]]]]
	var kinds := [["hp_below", {"percent": 30}], ["status_added", {}], ["area_enter", {"area": "zone"}], ["touch", {"distance": 1.0}]]
	var count := 0
	var unit := 0
	while count < Hooks.LIMIT:
		for i in 16:
			if count >= Hooks.LIMIT:
				break
			var kind: Array = kinds[count % 4]
			var params: Variant = Hooks.normalize_params(kind[0], kind[1])
			sim._hooks.put(unit, kind[0], "n%d" % i, skill, unit, 0, 0, params)
			count += 1
		unit += 1
	sim._hook_rebaseline()
	sim.step()
	var total := 0
	var worst := 0
	for i in TICKS:
		sim.step()
		var begin := Time.get_ticks_usec()
		sim._fire_hooks(PackedFloat32Array(), sim.n)
		var spent := Time.get_ticks_usec() - begin
		total += spent
		worst = maxi(worst, spent)
	print("ユニット %d・見張り %d 件・触れた用の記録 %d 人：1刻みの合図の処理 平均 %.3f ms、最大 %.3f ms（%d 刻み）"
		% [sim.n, sim._hooks.list.size(), sim._hook_prev.size(), float(total) / TICKS / 1000.0, float(worst) / 1000.0, TICKS])
	quit(0)
