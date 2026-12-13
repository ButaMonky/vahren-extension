# #1797 原作式の技：1人に技を複数持たせ、使える最初の技を使う。自作の数値だけを使う。
#   1つ目が使えないときは次の技を使う、回復の技は傷ついた味方がいれば使う、壊れた欄は飛ばす。
# 使い方：godot --headless --path . --script res://tests/check_classic_multi_skill.gd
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
	if _check(ClassDB.class_has_method("BattleNative", "set_unit_type_classic_alternates"), "戦闘ライブラリが複数の技に対応している"):
		_next_skill()
		_heal_and_attack()
		_attack_first()
		_broken_entries()
	print("check_classic_multi_skill: %d passed, %d failed" % [passed, failed])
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


func _next_skill() -> void:
	var far_only := shot("遠くだけ", {"range_min": 5000})
	var alone := _run(_make(far_only, []), 150)
	_check(not alone[2], "1つ目の技が使えない距離なら、技が1つだけの人は撃たない")
	var both := _run(_make(far_only, [more(shot("近く"), "cm_near")]), 150)
	_check(both[2] and both[0] >= 1, "1つ目が使えないとき、2つ目の技を使って当てる（%d 回）" % both[0])
	var first := _run(_make(shot("いつも"), [more(shot("遠くだけ2", {"range_min": 5000}), "cm_far")]), 150)
	_check(first[0] >= 1, "1つ目が使えるときは1つ目を使う")


func _heal_and_attack() -> void:
	# 一覧の先が回復、次が攻め：傷ついた味方がいれば治し、いなければ攻める（原作は一覧の順に使える最初の技）。
	var sim := _make(mending(), [more(shot("攻め"), "cm_attack")], true)
	var ally: int = sim.squad_leader[sim.stage_squad_ids[2]]
	sim.native.adjust_unit_hp(ally, -20.0)   # 2回ほどで治る
	var got := _run(sim, 240)
	_check(got[1] >= 1, "1つ目の回復の技で、傷ついた味方を治す（%d 回）" % got[1])
	_check(got[0] >= 1, "治す相手がいないときは、2つ目の技で敵を攻める（%d 回）" % got[0])


func _broken_entries() -> void:
	var far_only := shot("遠くだけ", {"range_min": 5000})
	var junk := [3, {"skill": "x"}, {"skill": shot("部品なし"), "classic": {}}, more(shot("近く"), "cm_near")]
	var got := _run(_make(far_only, junk), 150)
	_check(got[0] >= 1, "読めない欄は飛ばし、読める技だけを使う")


func _attack_first() -> void:
	# 一覧の先が攻めなら、傷ついた味方がいても攻めを使う。
	var sim := _make(shot("攻め"), [more(mending(), "cm_mend")], true)
	var ally: int = sim.squad_leader[sim.stage_squad_ids[2]]
	sim.native.adjust_unit_hp(ally, -600.0)
	var got := _run(sim, 150)
	_check(got[0] >= 1 and got[1] == 0, "一覧の先の技が使えるうちは、後ろの技は使わない（当てた %d 回、治した %d 回）" % [got[0], got[1]])
