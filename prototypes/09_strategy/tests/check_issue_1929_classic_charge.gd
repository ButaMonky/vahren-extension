# #1929 原作式の技：突撃（func charge）。自作の数値だけを使う。
#   歩くと溜めが増え、溜めが技の height に届くと前の敵へ突撃の技を使う。地形の値が 3 以下の所では溜まらない。
# 使い方：godot --headless --path . --script res://tests/check_issue_1929_classic_charge.gd
extends SceneTree

const Classic := preload("res://scripts/classic_skill.gd")
const Loader := preload("res://scripts/data_loader.gd")
const Map := preload("res://scripts/battle_map.gd")
const Sim := preload("res://scripts/battle_sim.gd")
const Growth := preload("res://scripts/growth.gd")
const EffectData := preload("res://scripts/effect_data.gd")
const NO_LEVEL := {"exp": 100000000, "exp_mul": 1.0, "level_max": 7}

var passed := 0
var failed := 0
var data := {}


func _initialize() -> void:
	data = Loader.load_all()
	if _check(ClassDB.class_has_method("BattleNative", "set_unit_type_classic_charge"), "戦闘ライブラリが突撃に対応している"):
		_fields()
		_charge_fires()
		_slow_ground()
		_dash()
		_no_charge()
	print("check_issue_1929_classic_charge: %d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)


func _check(ok: bool, label: String) -> bool:
	if ok:
		passed += 1
	else:
		failed += 1
		print("  失敗：", label)
	return ok


static func skill(name: String, extra := {}) -> Dictionary:
	var part := {"func": "missile", "str": {"type": "attack", "pct": 50}, "check": 600, "speed": 3, "w": 8, "h": 8, "range": 600}
	return {"name": name, "kind": "classic", "entry": "p", "parts": {"p": part.merged(extra, true)}}


func _fields() -> void:
	_check(Classic.FUNCS.has("charge"), "func の名前に charge がある")
	var part: Dictionary = Classic.native_part({"func": "charge"}, {})
	_check(int(part.func) == 6, "charge は C++ の番号 6 になる")


func _consti(value: int) -> Dictionary:
	var out := {}
	for id: String in data.terrains.keys():
		out[id] = value
	return out


func _make(charge: Variant, dash := false) -> Sim:
	var units: Dictionary = data.units.duplicate(true)
	units["ch_caster"] = data.units.soldier.merged({"name": "走り手", "hp": 100000, "atk": 30}, true)
	units["ch_foe"] = data.units.soldier.merged({"name": "的", "hp": 100000, "atk": 0, "def": 0, "speed": 0.0}, true)
	var map := Map.new()
	map.setup(Map.blank_dict(60, 24), data.terrains, data.rules, data.objects)
	# 1つ目の技はとても遠くからしか使えない（ふだんは撃たない）。弾が出れば突撃の技。
	var main := skill("遠くだけ", {"range_min": 50000})
	var leader := {"team": 0, "leader": "ch_caster", "x": 4, "y": 12, "facing": [1, 0], "troops": [],
		"leader_skill": main, "leader_classic": Classic.resolve(main, "ch_main", {"ch_main": main})}
	if charge is Dictionary:
		leader["leader_classic_charge"] = charge
	var squads := [leader, {"team": 1, "leader": "ch_foe", "x": 40, "y": 12, "facing": [-1, 0], "hold": true, "troops": []}]
	var stage := {"_owners": ["ch_a", "ch_b"], "_attack_team": 0, "squads": squads, "_growth_rules": Growth.rules_with(NO_LEVEL)}
	# 突撃の駆け込み（rules.vt.charge_dash、#2425 ⑦）：既定は on。ここの「突撃の弾が出る」試験は off（今までの動き）で回し、
	# on の動き（弾なし・すぐ当たる・駆け込む）は _dash で確かめる。
	var rules: Dictionary = data.rules.duplicate(true)
	rules["time_limit_sec"] = 300
	rules["vt"] = {"charge_dash": dash}
	var sim := Sim.new()
	sim.setup(map, stage, units, rules, 11, [], EffectData.effects_v2(data.effects), data.move_types)
	return sim


func _charge_entry(consti: int, height := 3) -> Dictionary:
	var s := skill("突撃", {"func": "charge", "height": height})
	return {"skill": s, "classic": Classic.resolve(s, "ch_charge", {"ch_charge": s}), "consti": _consti(consti)}


# [弾が出た刻み（出なければ −1）, 走り手が動いた距離（マス）]
func _run(sim: Sim, ticks: int) -> Array:
	var caster: int = sim.squad_leader[sim.stage_squad_ids[0]]
	var start: Vector2 = sim.native.get_unit_position(caster) if sim.native.has_method(&"get_unit_position") else Vector2.ZERO
	var first := -1
	for i in ticks:
		sim.step()
		if first < 0 and not sim.native.get_classic_shots().is_empty():
			first = i
	var end: Vector2 = sim.native.get_unit_position(caster) if sim.native.has_method(&"get_unit_position") else Vector2.ZERO
	return [first, start.distance_to(end)]


func _charge_fires() -> void:
	var got := _run(_make(_charge_entry(5)), 300)
	_check(got[0] >= 0, "歩いて溜めが height に届くと、突撃の技を使う（%d 刻み目）" % got[0])
	var fast := _run(_make(_charge_entry(9)), 300)
	_check(fast[0] >= 0 and (got[0] < 0 or fast[0] <= got[0]), "地形の値が 8 以上なら溜めが早くたまる（%d ≦ %d）" % [fast[0], got[0]])


func _slow_ground() -> void:
	var got := _run(_make(_charge_entry(2)), 300)
	_check(got[0] < 0, "地形の値が 3 以下の所では溜まらず、突撃しない")


func _no_charge() -> void:
	var got := _run(_make(null), 300)
	_check(got[0] < 0, "突撃の技が無ければ弾は出ない")
	var broken := _run(_make({"skill": "x", "classic": {}}), 300)
	_check(broken[0] < 0, "読めない突撃の欄は飛ばす")


# 駆け込み（charge_dash が on）：突撃の技の弾は出ず、目標の体力がすぐ減る。技が無ければ減らない。
func _dash() -> void:
	var sim := _make(_charge_entry(5), true)
	var foe: int = sim.squad_leader[sim.stage_squad_ids[1]]
	var start_hp: float = sim.native.get_hp()[foe]
	var shot_seen := false
	var hurt := false
	for i in 300:
		sim.step()
		shot_seen = shot_seen or not sim.native.get_classic_shots().is_empty()
		hurt = hurt or float(sim.native.get_hp()[foe]) < start_hp
	_check(hurt, "駆け込み：突撃すると目標の体力がすぐ減る")
	_check(not shot_seen, "駆け込み：突撃の技そのものの弾は出ない")
	var none := _make(null, true)
	var none_foe: int = none.squad_leader[none.stage_squad_ids[1]]
	var none_hp: float = none.native.get_hp()[none_foe]
	for i in 300:
		none.step()
	_check(float(none.native.get_hp()[none_foe]) == none_hp, "駆け込み：突撃の技が無ければ体力は減らない")
