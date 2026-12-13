# #1586 原作式の技 段階6：special（必殺技）。自作の数値だけを使う。
#   on＝1回、数＝その回数（100 以上は何回でも）。召喚でなければ体力が半分を切ってから使う（仮）。
# 使い方：godot --headless --path . --script res://tests/check_classic_special.gd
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
	_shape()
	data = Loader.load_all()
	_battle()
	print("check_classic_special: %d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)


func _check(ok: bool, label: String) -> bool:
	if ok:
		passed += 1
	else:
		failed += 1
		print("  失敗：", label)
	return ok


func _shape() -> void:
	_check(Classic.native_part({"special": "on"}, {}).special == 1 and Classic.native_part({"special": 3}, {}).special == 3,
		"on は 1、数はその回数")
	_check(not Classic.native_part({"special": "off"}, {}).has("special") and not Classic.native_part({"special": "@"}, {}).has("special")
		and not Classic.native_part({}, {}).has("special"), "off・読めない値・無しは渡さない")
	_check(int(Classic.field("special")[3]) <= Classic.WORKING_STAGE, "エディターでは戦闘で効く欄として出す")


static func skill_with(special: Variant) -> Dictionary:
	return {"name": "試しの必殺技", "kind": "classic", "entry": "p", "parts": {"p": {"func": "missile", "special": special,
		"str": {"type": "attack", "pct": 100}, "check": 288, "speed": 6, "w": 16, "h": 16, "time": 60}}}


# 撃ち手の体力の割合を変えて戦い、撃った弾の数（出た弾の数）を返す。
func _casts(special: Variant, hp_ratio: float) -> int:
	var units: Dictionary = data.units.duplicate(true)
	units["cs2_caster"] = data.units.soldier.merged({"name": "撃ち手", "hp": 1000, "atk": 30, "speed": 0.0}, true)
	units["cs2_foe"] = data.units.soldier.merged({"name": "的", "hp": 100000, "atk": 0, "def": 0, "speed": 0.0}, true)
	var map := Map.new()
	map.setup(Map.blank_dict(28, 24), data.terrains, data.rules, data.objects)
	var skill := skill_with(special)
	var squads := [
		{"team": 0, "leader": "cs2_caster", "x": 6, "y": 8, "facing": [1, 0], "hold": true, "troops": [],
			"leader_skill": skill, "leader_classic": Classic.resolve(skill, "cs2", {"cs2": skill})},
		{"team": 1, "leader": "cs2_foe", "x": 12, "y": 8, "facing": [-1, 0], "hold": true, "troops": []},
	]
	var stage := {"_owners": ["cs2_a", "cs2_b"], "_attack_team": 0, "squads": squads, "_growth_rules": Growth.rules_with(NO_LEVEL)}
	var rules: Dictionary = data.rules.duplicate(true)
	rules["time_limit_sec"] = 300
	var sim := Sim.new()
	sim.setup(map, stage, units, rules, 43, [], EffectData.effects_v2(data.effects), data.move_types)
	sim.set_auto(0, false)
	sim.set_auto(1, false)
	var caster: int = sim.squad_leader[sim.stage_squad_ids[0]]
	sim.native.adjust_unit_hp(caster, -1000.0 * (1.0 - hp_ratio))
	var shots := 0
	var seen := 0
	for i in 600:
		sim.step()
		var now: int = sim.native.get_classic_shots().size() / 8
		if now > seen:
			shots += now - seen
		seen = now
	return shots


func _battle() -> void:
	if not _check(ClassDB.class_has_method("BattleNative", "adjust_unit_hp"), "戦闘ライブラリで体力を変えられる"):
		return
	var plain := _casts(0, 1.0)
	var full := _casts(2, 1.0)
	var low := _casts(2, 0.4)
	var many := _casts(100, 0.4)
	_check(plain >= 3, "special の無い技は何回も使う（%d）" % plain)
	_check(full == 0, "必殺技は体力が半分以上なら使わない（%d）" % full)
	_check(low == 2, "必殺技は special の回数まで使う（%d）" % low)
	_check(many >= 3, "100 以上なら何回でも使う（%d）" % many)
