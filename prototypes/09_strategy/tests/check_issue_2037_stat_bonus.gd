# #2037 戦闘中の能力の足し分の試験。自作の数値だけを使う。
#   ・回復の部品（attr = attack）の弾が当たると、ダメージではなく攻撃を足し引きする（原作 0x551490）。
#   ・下げられるのは 始めの値×2 − 上限（attack_max%）まで。幅の無い兵種は変わらない。途中保存で戻る。
# 使い方：godot --headless --path . --script res://tests/check_issue_2037_stat_bonus.gd
extends SceneTree

const Classic := preload("res://scripts/classic_skill.gd")
const Loader := preload("res://scripts/data_loader.gd")
const Map := preload("res://scripts/battle_map.gd")
const Sim := preload("res://scripts/battle_sim.gd")
const Growth := preload("res://scripts/growth.gd")
const NO_LEVEL := {"exp": 100000000, "exp_mul": 1.0, "level_max": 7}
const RATE := 30

var passed := 0
var failed := 0
var data := {}


func _initialize() -> void:
	if _check(ClassDB.class_has_method("BattleNative", "get_unit_stats"), "戦闘ライブラリが能力を返す"):
		data = Loader.load_all()
		var with_max := _run(130)
		_check(with_max.died >= 0, "倒れる人が倒れる（%d 刻み）" % with_max.died)
		_check(with_max.before == 100.0, "倒れる前の相手の攻撃は 100")
		_check(with_max.after == 70.0, "倒れたときの技で相手の攻撃が下限 70（100×2 − 130）まで下がる（%s）" % with_max.after)
		_check(with_max.hp_ok, "回復の部品の弾は相手の体力を減らさない")
		_check(with_max.restored == 70.0, "途中保存から戻しても下がったまま")
		var without := _run(0)
		_check(without.died >= 0 and without.after == 100.0, "attack_max が無い相手は変わらない")
	print("check_issue_2037_stat_bonus: %d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)


func _check(ok: bool, label: String) -> bool:
	if ok:
		passed += 1
	else:
		failed += 1
		print("  失敗：", label)
	return ok


func _run(attack_max: int) -> Dictionary:
	var map := Map.new()
	map.setup(Map.blank_dict(30, 20), data.terrains, data.rules, data.objects)
	var skills := {
		"t2037_down": {"name": "士気が下がる", "kind": "classic", "entry": "a", "parts": {
			"a": {"func": "heal", "attr": "attack", "attack_us": 0, "w": 400, "h": 400, "time": 3, "speed": 0,
				"onehit": true, "str": {"type": "fix", "pct": -50}}}},
		"t2037_hit": {"name": "叩く", "kind": "classic", "entry": "a", "parts": {
			"a": {"func": "missile", "check": 320, "w": 32, "h": 32, "time": 30, "speed": 8, "str": {"type": "fix", "pct": 500}}}},
	}
	var chip: Dictionary = data.units.soldier.chip
	var martyr := {"name": "倒れる人", "hp": 50, "attack": 0, "defense": 0, "speed": 100, "move": 0.0,
		"range": 0.3, "radius": 0.45, "cooldown": 1.0, "chip": chip, "death_skill": "t2037_down"}
	var foe := {"name": "倒す人", "hp": 100000, "attack": 100, "defense": 0, "speed": 100, "move": 0.0,
		"range": 0.4, "radius": 0.45, "cooldown": 0.6, "chip": chip}
	if attack_max > 0:
		foe["attack_max"] = attack_max
	var types := {"t2037_martyr": martyr, "t2037_foe": foe}
	var squads := [
		{"team": 0, "leader": "t2037_martyr", "x": 6, "y": 8, "facing": [1, 0], "hold": true, "troops": []},
		# 決着しないよう、離れた所に味方をもう1人置く（決着した刻みには倒れたときの技を撃たない）。
		{"team": 0, "leader": "t2037_foe", "x": 2, "y": 18, "facing": [1, 0], "hold": true, "troops": []},
		{"team": 1, "leader": "t2037_foe", "x": 10, "y": 8, "facing": [-1, 0], "hold": true, "troops": [],
			"leader_skill": skills.t2037_hit, "leader_classic": Classic.resolve(skills.t2037_hit, "t2037_hit", skills)},
	]
	var stage := {"_owners": ["t2037_a", "t2037_b"], "_attack_team": 1, "squads": squads, "combat": "vt",
		"_growth_rules": Growth.rules_with(NO_LEVEL), "_battle_transform_skills": skills}
	var rules: Dictionary = data.rules.duplicate(true)
	rules["time_limit_sec"] = 600
	var sim := Sim.new()
	sim.setup(map, stage, types, rules, 2037, [], {}, data.move_types)
	sim.set_auto(0, false)
	sim.set_auto(1, false)
	var foe_unit := -1
	var died := -1
	var before := -1.0
	var hp_start := -1.0
	for tick in 15 * RATE:
		sim.step()
		if foe_unit < 0:
			foe_unit = _foe_unit(sim)
			hp_start = _hp(sim, foe_unit)
			before = _attack(sim, foe_unit)
		if died < 0 and sim.alive[0] == 0:
			died = tick
		if died >= 0 and tick > died + 20:
			break
	var after := _attack(sim, foe_unit)
	var hp_ok := _hp(sim, foe_unit) >= hp_start
	var saved: PackedByteArray = sim.native.capture_checkpoint()
	sim.native.restore_checkpoint(saved)
	return {"died": died, "before": before, "after": after, "hp_ok": hp_ok, "restored": _attack(sim, foe_unit)}


# 2組目の隊長（倒す人）のユニットの番号。
func _foe_unit(sim: Variant) -> int:
	var info: PackedInt32Array = sim.native.get_unit_info()   # ユニットごとに [陣営, 兵種, 部隊]
	for i in info.size() / 3:
		if info[i * 3] == 1:
			return i
	return -1


func _attack(sim: Variant, unit: int) -> float:
	var stats: PackedFloat32Array = sim.native.get_unit_stats()
	return stats[unit * 11 + 2] if unit >= 0 and unit * 11 + 2 < stats.size() else -1.0


func _hp(sim: Variant, unit: int) -> float:
	var hp: PackedFloat32Array = sim.native.get_hp()
	return hp[unit] if unit >= 0 and unit < hp.size() else -1.0
