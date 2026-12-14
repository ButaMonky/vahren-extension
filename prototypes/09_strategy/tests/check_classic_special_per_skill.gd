# #2140 原作式の技：必殺技（special 1〜99）の回数は技ごとに数え、回復の技にも当てる。自作の数値だけを使う。
#   原作は使えた技をユニットの集まり（+0x1E4C4）に足し、その技の数が special 以上なら使わない（0x546580・0x57BC10）。
# 使い方：godot --headless --path . --script res://tests/check_classic_special_per_skill.gd
extends SceneTree

const Classic := preload("res://scripts/classic_skill.gd")
const Loader := preload("res://scripts/data_loader.gd")
const Map := preload("res://scripts/battle_map.gd")
const Sim := preload("res://scripts/battle_sim.gd")
const Growth := preload("res://scripts/growth.gd")
const EffectData := preload("res://scripts/effect_data.gd")
const NO_LEVEL := {"exp": 100000000, "exp_mul": 1.0, "level_max": 7}
const EV_HIT := 0
const EV_HEAL := 5

var passed := 0
var failed := 0
var data := {}


func _initialize() -> void:
	data = Loader.load_all()
	# 回復の必殺技（special 2）：2 回まで。
	var mend := mending()
	mend.parts.mend["special"] = 2
	var sim := _make(mend, [], true)
	var caster: int = sim.squad_leader[sim.stage_squad_ids[0]]
	var ally: int = sim.squad_leader[sim.stage_squad_ids[2]]
	sim.native.adjust_unit_hp(caster, -600.0)   # 体力が半分を切ってから使う
	sim.native.adjust_unit_hp(ally, -900.0)
	var got := _run(sim, 900)
	_check(got[1] == 2, "special 2 の回復の技は 2 回まで（%d 回）" % got[1])
	# 体力が半分より多いうちは、回復の必殺技も使わない（攻める必殺技と同じ、仮）。
	sim = _make(mend, [], true)
	sim.native.adjust_unit_hp(sim.squad_leader[sim.stage_squad_ids[2]], -900.0)
	got = _run(sim, 300)
	_check(got[1] == 0, "体力が半分より多いうちは回復の必殺技を使わない（%d 回）" % got[1])
	# special 1 の技を 2 つ：技ごとに 1 回ずつ、合わせて 2 回。
	sim = _make(shot("一つ目", {"special": 1, "time": 600}), [more(shot("二つ目", {"special": 1, "time": 600}), "cm_second")])
	sim.native.adjust_unit_hp(sim.squad_leader[sim.stage_squad_ids[0]], -600.0)
	got = _run(sim, 900)
	_check(got[0] == 2, "special 1 の技を 2 つ持つと、それぞれ 1 回ずつ使える（当てた %d 回）" % got[0])
	print("check_classic_special_per_skill: %d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)


func _check(ok: bool, label: String) -> bool:
	if ok:
		passed += 1
	else:
		failed += 1
		print("  失敗：", label)
	return ok


static func shot(name: String, extra := {}) -> Dictionary:
	var part := {"func": "missile", "str": {"type": "attack", "pct": 50}, "check": 600, "speed": 3, "w": 8, "h": 8, "range": 600}
	return {"name": name, "kind": "classic", "entry": "p", "parts": {"p": part.merged(extra, true)}}


static func mending() -> Dictionary:
	return {"name": "試しの癒し", "kind": "classic", "entry": "mend",
		"parts": {"mend": {"func": "heal", "str": {"type": "attack", "pct": 50}, "range": 192}}}


static func more(skill: Dictionary, id: String) -> Dictionary:
	return {"skill": skill, "classic": Classic.resolve(skill, id, {id: skill})}


func _make(main: Dictionary, extra: Array, wounded_ally := false) -> Sim:
	var units: Dictionary = data.units.duplicate(true)
	units["cm_caster"] = data.units.soldier.merged({"name": "撃ち手", "hp": 1000, "atk": 30, "speed": 0.0}, true)
	units["cm_ally"] = data.units.soldier.merged({"name": "味方", "hp": 1000, "atk": 0, "speed": 0.0}, true)
	units["cm_foe"] = data.units.soldier.merged({"name": "的", "hp": 100000, "atk": 0, "def": 0, "speed": 0.0}, true)
	var map := Map.new()
	map.setup(Map.blank_dict(40, 24), data.terrains, data.rules, data.objects)
	var squads := [
		{"team": 0, "leader": "cm_caster", "x": 6, "y": 12, "facing": [1, 0], "hold": true, "troops": [],
			"leader_skill": main, "leader_classic": Classic.resolve(main, "cm_main", {"cm_main": main}), "leader_classic_more": extra},
		{"team": 1, "leader": "cm_foe", "x": 14, "y": 12, "facing": [-1, 0], "hold": true, "troops": []},
	]
	if wounded_ally:
		squads.append({"team": 0, "leader": "cm_ally", "x": 7, "y": 13, "facing": [1, 0], "hold": true, "troops": []})
	var owners := ["cm_a", "cm_b", "cm_c"].slice(0, squads.size())
	var stage := {"_owners": owners, "_attack_team": 0, "squads": squads, "_growth_rules": Growth.rules_with(NO_LEVEL)}
	var rules: Dictionary = data.rules.duplicate(true)
	rules["time_limit_sec"] = 300
	var sim := Sim.new()
	sim.setup(map, stage, units, rules, 11, [], EffectData.effects_v2(data.effects), data.move_types)
	sim.set_auto(0, false)
	sim.set_auto(1, false)
	return sim


# 戦って、[撃ち手の当てた回数, 回復した回数, 弾が出たか] を返す。
func _run(sim: Sim, ticks: int) -> Array:
	var caster: int = sim.squad_leader[sim.stage_squad_ids[0]]
	var hits := 0
	var heals := 0
	var shots := false
	for i in ticks:
		sim.step()
		shots = shots or not sim.native.get_classic_shots().is_empty()
		var ev: PackedFloat32Array = sim.native.get_events()
		for k in range(0, ev.size(), 5):
			if int(ev[k + 1]) != caster:
				continue
			if int(ev[k]) == EV_HIT:
				hits += 1
			elif int(ev[k]) == EV_HEAL:
				heals += 1
	return [hits, heals, shots]
