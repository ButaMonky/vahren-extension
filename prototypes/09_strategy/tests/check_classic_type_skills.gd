# #1815 原作式の技：兵種の欄 classic_skills で、兵（と召喚で呼んだユニット）にも技を持たせる。自作の数値だけを使う。
#   兵が技を使う、2つ目からは使える最初の技を使う、知らない技 ID は飛ばす、欄が無ければ今までと同じ。
# 使い方：godot --headless --path . --script res://tests/check_classic_type_skills.gd
extends SceneTree

const Loader := preload("res://scripts/data_loader.gd")
const Map := preload("res://scripts/battle_map.gd")
const Sim := preload("res://scripts/battle_sim.gd")
const Growth := preload("res://scripts/growth.gd")
const EffectData := preload("res://scripts/effect_data.gd")
const NO_LEVEL := {"exp": 100000000, "exp_mul": 1.0, "level_max": 7}
const EV_HIT := 0

var passed := 0
var failed := 0
var data := {}


func _initialize() -> void:
	data = Loader.load_all()
	if _check(ClassDB.class_has_method("BattleNative", "set_unit_type_classic_alternates"), "戦闘ライブラリが複数の技に対応している"):
		_troops_use_skill()
		_second_skill()
		_unknown_and_none()
	print("check_classic_type_skills: %d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)


func _check(ok: bool, label: String) -> bool:
	if ok:
		passed += 1
	else:
		failed += 1
		print("  失敗：", label)
	return ok


static func shot(name: String, reach: int) -> Dictionary:
	var part := {"func": "missile", "str": {"type": "attack", "pct": 50}, "check": reach, "speed": 3, "w": 8, "h": 8, "range": reach}
	return {"name": name, "kind": "classic", "entry": "p", "parts": {"p": part}}


func _make(skills: Variant) -> Sim:
	var units: Dictionary = data.units.duplicate(true)
	units["ts_boss"] = data.units.soldier.merged({"name": "隊長", "hp": 1000, "atk": 0, "speed": 0.0}, true)
	units["ts_gun"] = data.units.soldier.merged({"name": "兵", "hp": 1000, "atk": 30, "speed": 0.0}, true)
	if skills != null:
		units["ts_gun"]["classic_skills"] = skills
	units["ts_foe"] = data.units.soldier.merged({"name": "的", "hp": 100000, "atk": 0, "def": 0, "speed": 0.0}, true)
	var map := Map.new()
	map.setup(Map.blank_dict(40, 24), data.terrains, data.rules, data.objects)
	var squads := [
		{"team": 0, "leader": "ts_boss", "x": 6, "y": 12, "facing": [1, 0], "hold": true, "troops": [{"type": "ts_gun", "count": 3}]},
		{"team": 0, "leader": "ts_gun", "x": 6, "y": 16, "facing": [1, 0], "hold": true, "troops": []},
		{"team": 1, "leader": "ts_foe", "x": 14, "y": 12, "facing": [-1, 0], "hold": true, "troops": []},
	]
	var catalog := {"ts_shot": shot("試しの弾", 600), "ts_short": shot("届かない弾", 40), "ts_plain": {"name": "原作式でない技"}}
	var stage := {"_owners": ["ts_a", "ts_b", "ts_c"], "_attack_team": 0, "squads": squads, "_growth_rules": Growth.rules_with(NO_LEVEL),
		"_battle_transform_skills": catalog}
	var rules: Dictionary = data.rules.duplicate(true)
	rules["time_limit_sec"] = 300
	var sim := Sim.new()
	sim.setup(map, stage, units, rules, 13, [], EffectData.effects_v2(data.effects), data.move_types)
	sim.set_auto(0, false)
	sim.set_auto(1, false)
	return sim


# 1つ目の部隊の隊長でない味方（その兵と、兵種が ts_gun の隊長）が当てた回数。
func _troop_hits(sim: Sim, ticks: int) -> int:
	var leader: int = sim.squad_leader[sim.stage_squad_ids[0]]
	var hits := 0
	for i in ticks:
		sim.step()
		var ev: PackedFloat32Array = sim.native.get_events()
		for k in range(0, ev.size(), 5):
			var who := int(ev[k + 1])
			if int(ev[k]) == EV_HIT and who != leader and who >= 0 and who < sim.team.size() and sim.team[who] == 0:
				hits += 1
	return hits


func _troops_use_skill() -> void:
	_check(_troop_hits(_make(["ts_shot"]), 240) > 0, "兵種の技を持つ兵が技で当てる")


func _second_skill() -> void:
	_check(_troop_hits(_make(["ts_short", "ts_shot"]), 240) > 0, "1つ目が届かないときは2つ目の技を使う")
	_check(_troop_hits(_make(["ts_short"]), 240) == 0, "届く技が無ければ撃たない")


func _unknown_and_none() -> void:
	_check(_troop_hits(_make(["nope", "ts_plain", "ts_shot"]), 240) > 0, "知らない技 ID と原作式でない技は飛ばす")
	_check(_troop_hits(_make(null), 240) == 0, "欄が無い兵種は今までと同じ（離れた敵に当てない）")
	var a := _make(null)
	var b := _make(["nope"])
	_check(a.types.size() == b.types.size(), "使える技が無い欄は型を増やさない")
