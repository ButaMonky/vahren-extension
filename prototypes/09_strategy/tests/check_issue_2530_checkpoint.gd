# #2530 倒れたときの技（Lua の部品の組）や飛んでいる途中の原作式の弾がある保存を、作り直した戦闘へ読み戻せること。
#   自作の数値だけを使う。
# 使い方：godot --headless --path . --script res://tests/check_issue_2530_checkpoint.gd
extends SceneTree

const Classic := preload("res://scripts/classic_skill.gd")
const Loader := preload("res://scripts/data_loader.gd")
const Map := preload("res://scripts/battle_map.gd")
const Sim := preload("res://scripts/battle_sim.gd")
const Growth := preload("res://scripts/growth.gd")
const NO_LEVEL := {"exp": 100000000, "exp_mul": 1.0, "level_max": 7}

var passed := 0
var failed := 0
var data := {}


func _initialize() -> void:
	data = Loader.load_all()
	# 敵の弾が飛んでいる途中（倒れたときの技は無し）。
	_roundtrip("飛んでいる弾", "", func(sim: Sim) -> bool: return not sim.native.get_classic_shots().is_empty())
	# 倒れたときの技だけで使う飛び道具（途中で部品の組として足される）。
	_roundtrip("倒れたときの飛び道具", "t2530_burst", func(sim: Sim) -> bool: return sim.alive[0] == 0)
	# 倒れたときの召喚。呼ばれた後は、GDScript が空の戦闘で部隊を先に確かめる道を通る。
	_roundtrip("倒れたときの召喚", "t2530_call", func(sim: Sim) -> bool: return sim.n > 3)
	# 呼ばれた後に、弾も飛んでいる途中。
	_roundtrip("召喚の後の飛んでいる弾", "t2530_call",
		func(sim: Sim) -> bool: return sim.n > 3 and not sim.native.get_classic_shots().is_empty())
	print("check_issue_2530_checkpoint: %d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)


func _check(ok: bool, label: String) -> bool:
	if ok:
		passed += 1
	else:
		failed += 1
		print("  失敗：", label)
	return ok


func _make_sim(death_skill: String) -> Sim:
	var map := Map.new()
	map.setup(Map.blank_dict(30, 20), data.terrains, data.rules, data.objects)
	var skills := {
		"t2530_call": {"name": "倒れたときの呼び出し", "kind": "classic", "entry": "a", "parts": {
			"a": {"func": "summon", "add": "t2530_imp", "range": 0}}},
		"t2530_burst": {"name": "倒れたときの弾", "kind": "classic", "entry": "a", "parts": {
			"a": {"func": "missile", "check": 320, "w": 32, "h": 32, "time": 90, "speed": 2, "str": {"type": "fix", "pct": 3}}}},
		"t2530_hit": {"name": "叩く", "kind": "classic", "entry": "a", "parts": {
			"a": {"func": "missile", "check": 320, "w": 32, "h": 32, "time": 30, "speed": 8, "str": {"type": "fix", "pct": 500}}}},
	}
	var chip: Dictionary = data.units.soldier.chip
	var base := {"name": "試し", "hp": 100000, "attack": 0, "defense": 0, "speed": 100, "move": 0.0,
		"range": 0.3, "radius": 0.45, "cooldown": 1.0, "chip": chip}
	var types := {
		"t2530_martyr": base.merged({"hp": 50}, true),
		"t2530_imp": base.duplicate(),
		"t2530_foe": base.merged({"attack": 20, "range": 0.4, "cooldown": 0.6}, true),
	}
	if not death_skill.is_empty():
		types.t2530_martyr["death_skill"] = death_skill
	var squads := [
		{"team": 0, "leader": "t2530_martyr", "x": 6, "y": 8, "facing": [1, 0], "hold": true, "troops": []},
		{"team": 0, "leader": "t2530_foe", "x": 2, "y": 18, "facing": [1, 0], "hold": true, "troops": []},
		{"team": 1, "leader": "t2530_foe", "x": 10, "y": 8, "facing": [-1, 0], "hold": true, "troops": [],
			"leader_skill": skills.t2530_hit, "leader_classic": Classic.resolve(skills.t2530_hit, "t2530_hit", skills)},
	]
	var stage := {"_owners": ["t2530_a", "t2530_b"], "_attack_team": 1, "squads": squads, "combat": "vt",
		"_growth_rules": Growth.rules_with(NO_LEVEL), "_battle_transform_skills": skills}
	var rules: Dictionary = data.rules.duplicate(true)
	rules["time_limit_sec"] = 600
	var sim := Sim.new()
	sim.setup(map, stage, types, rules, 2530, [], data.effects, data.move_types)
	sim.set_auto(0, false)
	sim.set_auto(1, false)
	return sim


# when が真になった刻みで保存し、作り直した戦闘へ読み戻して、その後の進み方が同じになることを確かめる。
func _roundtrip(label: String, death_skill: String, when: Callable) -> void:
	var sim := _make_sim(death_skill)
	_check(sim.prepare_checkpoint(), label + "：保存の準備")
	var reached := false
	for i in 450:
		sim.step()
		if when.call(sim):
			reached = true
			break
	if not _check(reached, label + "：保存する場面まで進む"):
		return
	var saved := sim.capture_checkpoint()
	var restored := _make_sim(death_skill)
	restored.prepare_checkpoint()
	if not _check(restored.restore_checkpoint(saved), label + "：読み戻せる（%s）" % restored.checkpoint_problem):
		return
	for i in 120:
		sim.step()
		restored.step()
	_check(restored.n == sim.n and restored.native.get_hp() == sim.native.get_hp()
		and restored.native.get_classic_shots() == sim.native.get_classic_shots(),
		label + "：読み戻した後も同じように進む（人数 %d / %d）" % [sim.n, restored.n])
