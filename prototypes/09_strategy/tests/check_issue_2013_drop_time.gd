# #2013 原作式の技：time を書かない落ちる弾・上がる弾が消えない、の再発を防ぐ試験。自作の数値だけを使う。
#   原作は time を書かないと 0 で、落ちる型・drop の弾は落ちた（上がりきった）後、経過が time を超えたら終わる。
#   ・当たり直す（hard）落ちる drop は、落ちた後に残り続けず、終わって next_last の部品を出す。
#   ・上がる drop（speed が負）は、高さ height に着いた後に終わって next_last の部品を出す。
#   ・time を書いた上がる drop は、今までどおり time で終わる（書いた値を守る）。
# 使い方：godot --headless --path . --script res://tests/check_issue_2013_drop_time.gd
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
	if _check(ClassDB.class_has_method("BattleNative", "get_classic_shot_ids"), "戦闘ライブラリが弾の番号を返す"):
		data = Loader.load_all()
		_run()
	print("check_issue_2013_drop_time: %d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)


func _check(ok: bool, label: String) -> bool:
	if ok:
		passed += 1
	else:
		failed += 1
		print("  失敗：", label)
	return ok


func _skills() -> Dictionary:
	var after := {"func": "missile", "speed": 0, "w": 8, "h": 8, "damage": -3, "time": 2}
	return {
		"t2013_fall": {"name": "落ちて当たり直す（time なし）", "kind": "classic", "entry": "a", "parts": {
			"a": {"func": "missile", "movetype": "drop", "str": {"type": "attack", "pct": 10}, "check": 320,
				"speed": 8, "height": 64, "w": 24, "h": 24, "hard": 4, "next": ["after"], "next_last": true},
			"after": after}},
		"t2013_rise": {"name": "上がる（time なし）", "kind": "classic", "entry": "a", "parts": {
			"a": {"func": "missile", "movetype": "drop", "check": 320, "speed": -8, "height": 64, "w": 12, "h": 12,
				"damage": -3, "next": ["after"], "next_last": true},
			"after": after}},
		"t2013_rise_timed": {"name": "上がる（time 40）", "kind": "classic", "entry": "a", "parts": {
			"a": {"func": "missile", "movetype": "drop", "check": 320, "speed": -8, "height": 64, "w": 12, "h": 12,
				"damage": -3, "time": 40}}},
	}


func _run() -> void:
	var map := Map.new()
	map.setup(Map.blank_dict(30, 26), data.terrains, data.rules, data.objects)
	var skills := _skills()
	var names := ["t2013_fall", "t2013_rise", "t2013_rise_timed"]
	var chip: Dictionary = data.units.soldier.chip
	var types := {
		"t2013_shooter": {"name": "撃ち手", "hp": 100000, "attack": 20, "defense": 0, "speed": 100, "move": 0.0,
			"range": 0.4, "radius": 0.45, "cooldown": 0.6, "chip": chip},
		"t2013_foe": {"name": "的", "hp": 100000, "attack": 0, "defense": 0, "speed": 100, "move": 0.0,
			"range": 0.3, "radius": 0.45, "cooldown": 1.0, "chip": chip},
	}
	var squads := []
	for i in names.size():
		var skill: Dictionary = skills[names[i]]
		squads.append({"team": 0, "leader": "t2013_shooter", "x": 6, "y": 4 + i * 8, "facing": [1, 0], "hold": true,
			"troops": [], "leader_skill": skill, "leader_classic": Classic.resolve(skill, names[i], skills)})
	for i in names.size():
		squads.append({"team": 1, "leader": "t2013_foe", "x": 11, "y": 4 + i * 8, "facing": [-1, 0], "hold": true, "troops": []})
	var stage := {"_owners": ["t2013_a", "t2013_b"], "_attack_team": 0, "squads": squads, "combat": "vt",
		"_growth_rules": Growth.rules_with(NO_LEVEL)}
	var rules: Dictionary = data.rules.duplicate(true)
	rules["time_limit_sec"] = 600
	var sim := Sim.new()
	sim.setup(map, stage, types, rules, 2013, [], {}, data.move_types)
	sim.set_auto(0, false)
	sim.set_auto(1, false)
	if not _check(sim.classic_enabled, "原作式の技を登録できる"):
		return
	# 部品の番号 → 技の名前（"t2013_fall" など）と部品の名前
	var part_of := {}
	for key: String in sim._classic_ref_index:
		part_of[int(sim._classic_ref_index[key])] = key
	var first := {}      # 弾の番号 → 初めて見た刻み
	var longest := {}    # 部品の名前 → いちばん長く残った刻みの数
	var seen := {}       # 部品の名前 → 見た
	for tick in 20 * RATE:
		sim.step()
		var shots: PackedFloat32Array = sim.native.get_classic_shots()
		var ids: PackedInt32Array = sim.native.get_classic_shot_ids()
		for j in ids.size():
			var key: String = part_of.get(int(shots[j * 8]), "?")
			seen[key] = true
			if not first.has(ids[j]):
				first[ids[j]] = tick
			longest[key] = maxi(int(longest.get(key, 0)), tick - int(first[ids[j]]))
	_check(seen.has("t2013_fall#a") and seen.has("t2013_rise#a") and seen.has("t2013_rise_timed#a"),
		"3つの技の弾が出た（%s）" % str(seen.keys()))
	# 落ちるのに 64÷8＝8 コマ、上がるのに 8 コマ。1 秒＝100 コマ＝30 刻み。長くても 1 秒の内に終わるはず。
	_check(int(longest.get("t2013_fall#a", 999)) <= RATE, "当たり直す落ちる drop は落ちた後に残らない（%d 刻み）" % int(longest.get("t2013_fall#a", -1)))
	_check(seen.has("t2013_fall#after"), "落ちる drop が終わって next_last の部品を出す")
	_check(int(longest.get("t2013_rise#a", 999)) <= RATE, "上がる drop は上がりきった後に残らない（%d 刻み）" % int(longest.get("t2013_rise#a", -1)))
	_check(seen.has("t2013_rise#after"), "上がる drop が終わって next_last の部品を出す")
	var timed := int(longest.get("t2013_rise_timed#a", -1))
	_check(timed >= 10 and timed <= 16, "time を書いた上がる drop は time（40 コマ＝約 12 刻み）で終わる（%d 刻み）" % timed)
