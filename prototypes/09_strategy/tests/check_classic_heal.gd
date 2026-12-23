# #1494 原作式の技 段階3：回復（docs/codex/tasks/CLASSIC-SKILL.md §3）。自作の数値だけを使う。
#   GDScript から func heal の技を登録し、傷ついた味方が回復する、敵は狙わない、allfunc・random_space_min が渡る。
# 使い方：godot --headless --path . --script res://tests/check_classic_heal.gd
extends SceneTree

const Classic := preload("res://scripts/classic_skill.gd")
const Loader := preload("res://scripts/data_loader.gd")
const Map := preload("res://scripts/battle_map.gd")
const Sim := preload("res://scripts/battle_sim.gd")
const Growth := preload("res://scripts/growth.gd")
const NO_LEVEL := {"exp": 100000000, "exp_mul": 1.0, "level_max": 7}
const EV_HIT := 0
const EV_HEAL := 5

var passed := 0
var failed := 0
var data := {}


func _initialize() -> void:
	var out := Classic.native_part({"func": "heal", "allfunc": true, "random_space_min": 40, "range": 160}, {})
	_check(out.func == 3 and out.get("allfunc") == true and out.random_space_min == 40, "回復の欄を C++ の形にする")
	_check(Classic.WORKING_STAGE >= 3, "回復の欄（段階3）は戦闘で効く")
	if _check(ClassDB.class_has_method("BattleNative", "supports_classic_skill"), "戦闘ライブラリが原作式の技に対応している"):
		data = Loader.load_all()
		_heal_battle()
		for list in ["hp,all", "hp,mp", "hp"]:
			_heal_list_battle(list)
	print("check_classic_heal: %d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)


func _check(ok: bool, label: String) -> bool:
	if ok:
		passed += 1
	else:
		failed += 1
		print("  失敗：", label)
	return ok


static func mending() -> Dictionary:
	return {"name": "試しの癒し", "kind": "classic", "entry": "mend",
		"parts": {"mend": {"func": "heal", "str": {"type": "attack", "pct": 50}, "range": 192, "next": ["glow"]},
			"glow": {"func": "missile", "speed": 0, "time": 10, "damage": -2}}}


func _heal_battle() -> void:
	var units: Dictionary = data.units.duplicate(true)
	units["ch_healer"] = data.units.soldier.merged({"name": "原作式の癒し手", "hp": 1000, "atk": 40, "speed": 0.0}, true)
	units["ch_ally"] = data.units.soldier.merged({"name": "味方", "hp": 1000, "atk": 0, "speed": 0.0}, true)
	units["ch_foe"] = data.units.soldier.merged({"name": "的", "hp": 1000, "atk": 0, "speed": 0.0}, true)
	var map := Map.new()
	map.setup(Map.blank_dict(28, 24), data.terrains, data.rules, data.objects)
	var skill := mending()
	var squads := [
		{"team": 0, "leader": "ch_healer", "x": 6, "y": 8, "facing": [1, 0], "hold": true, "troops": [],
			"leader_skill": skill, "leader_classic": Classic.resolve(skill, "ch_mend", {"ch_mend": skill})},
		{"team": 0, "leader": "ch_ally", "x": 8, "y": 8, "facing": [1, 0], "hold": true, "troops": []},
		{"team": 1, "leader": "ch_foe", "x": 9, "y": 8, "facing": [-1, 0], "hold": true, "troops": []},
	]
	var stage := {"_owners": ["ch_a", "ch_b", "ch_c"], "_attack_team": 0, "squads": squads,
		"_growth_rules": Growth.rules_with(NO_LEVEL)}
	var rules: Dictionary = data.rules.duplicate(true)
	rules["time_limit_sec"] = 300
	var sim := Sim.new()
	sim.setup(map, stage, units, rules, 43, [], {}, data.move_types)
	sim.set_auto(0, false)
	sim.set_auto(1, false)
	_check(sim.classic_enabled, "回復の技が登録された")
	var healer: int = sim.squad_leader[sim.stage_squad_ids[0]]
	var ally: int = sim.squad_leader[sim.stage_squad_ids[1]]
	sim.native.adjust_unit_hp(ally, -600.0)
	var heals := 0
	var hits := 0
	var glow := false
	for i in 120:
		sim.step()
		glow = glow or not sim.native.get_classic_shots().is_empty()
		var ev: PackedFloat32Array = sim.native.get_events()
		for k in range(0, ev.size(), 5):
			if int(ev[k + 1]) != healer:
				continue
			if int(ev[k]) == EV_HEAL and int(ev[k + 2]) == ally:
				heals += 1
			elif int(ev[k]) == EV_HIT:
				hits += 1
	_check(heals >= 1, "傷ついた味方が回復する（%d 回）" % heals)
	_check(hits == 0, "回復の技を持つ隊長は敵を叩かない")
	_check(glow, "回復した所から次の部品（光）が出る")


# #2727 add2 の並びの番号は 2^24 を超える整数。C++ へ渡すときに単精度に丸めると、最下位の体力の印が消える。
func _heal_list_battle(list: String) -> void:
	var units: Dictionary = data.units.duplicate(true)
	units["ch_healer"] = data.units.soldier.merged({"name": "並びの癒し手", "hp": 1000, "atk": 40, "speed": 0.0}, true)
	units["ch_ally"] = data.units.soldier.merged({"name": "味方", "hp": 1000, "atk": 0, "speed": 0.0}, true)
	units["ch_foe"] = data.units.soldier.merged({"name": "的", "hp": 1000, "atk": 0, "speed": 0.0}, true)
	var map := Map.new()
	map.setup(Map.blank_dict(28, 24), data.terrains, data.rules, data.objects)
	var skill := {"name": "並びの癒し", "kind": "classic", "entry": "mend",
		"parts": {"mend": {"func": "heal", "add2": list, "add_all": true, "str": {"type": "attack", "pct": 50}, "range": 192}}}
	var squads := [
		{"team": 0, "leader": "ch_healer", "x": 6, "y": 8, "facing": [1, 0], "hold": true, "troops": [],
			"leader_skill": skill, "leader_classic": Classic.resolve(skill, "ch_mend", {"ch_mend": skill})},
		{"team": 0, "leader": "ch_ally", "x": 8, "y": 8, "facing": [1, 0], "hold": true, "troops": []},
		{"team": 1, "leader": "ch_foe", "x": 20, "y": 8, "facing": [-1, 0], "hold": true, "troops": []},
	]
	var stage := {"_owners": ["ch_a", "ch_b", "ch_c"], "_attack_team": 0, "squads": squads,
		"_growth_rules": Growth.rules_with(NO_LEVEL)}
	var rules: Dictionary = data.rules.duplicate(true)
	rules["time_limit_sec"] = 300
	var sim := Sim.new()
	sim.setup(map, stage, units, rules, 43, [], {}, data.move_types)
	sim.set_auto(0, false)
	sim.set_auto(1, false)
	var ally: int = sim.squad_leader[sim.stage_squad_ids[1]]
	sim.native.adjust_unit_hp(ally, -600.0)
	var before: float = sim.native.get_hp()[ally]
	for i in 120:
		sim.step()
	_check(sim.native.get_hp()[ally] > before, "add2 = %s の回復で体力が戻る（%.0f → %.0f）" % [list, before, sim.native.get_hp()[ally]])
