# #1587 原作式の技 段階6：倒したときに出す部品（afterdeath）。自作の数値だけを使う。
# 使い方：godot --headless --path . --script res://tests/check_classic_afterdeath.gd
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
	if _check(ClassDB.class_has_method("BattleNative", "get_classic_shot_looks"), "戦闘ライブラリが原作式の技に対応している"):
		data = Loader.load_all()
		_battle()
		_summon_on_kill()
	print("check_classic_afterdeath: %d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)


func _check(ok: bool, label: String) -> bool:
	if ok:
		passed += 1
	else:
		failed += 1
		print("  失敗：", label)
	return ok


func _shape() -> void:
	var skill := dash()
	var resolved := Classic.resolve(skill, "cd_shot", {"cd_shot": skill})
	_check(not resolved.is_empty() and resolved.next.has([0, 7, [1]]), "afterdeath は部品を指す一覧（番号 7）として渡す")
	_check(Classic.native_part(skill.parts.cut, {}).afterdeath_kind == 3, "afterdeath_kind を渡す")
	_check(Classic.field("afterdeath")[2] == "refs" and Classic.field("afterdeath")[3] <= Classic.WORKING_STAGE,
		"afterdeath は部品を指す欄で、戦闘で効く")
	_check(Classic.lua_text(skill, "cd_shot").contains("afterdeath（倒したときの部品）は Lua ではまだ書けません"),
		"Lua で書くと：afterdeath はまだ書けないと断る")


static func dash() -> Dictionary:
	return {"name": "試しの倒し撃ち", "kind": "classic", "entry": "cut",
		"parts": {"cut": {"func": "missile", "str": {"type": "attack", "pct": 100}, "check": 256, "range": 320, "speed": 10,
			"w": 8, "h": 8, "afterdeath": ["ghost"], "afterdeath_kind": 3},
			"ghost": {"func": "sword", "speed": 2, "time": 30, "damage": -2, "w": 20, "h": 20, "rush": 3}}}


func _make_sim(summon := false, hp := 5) -> Sim:
	var units: Dictionary = data.units.duplicate(true)
	units["cd_runner"] = data.units.archer.merged({"name": "原作式の倒し撃ち", "hp": 1000, "atk": 60, "speed": 0.0}, true)
	units["cd_foe"] = data.units.soldier.merged({"name": "弱い的", "hp": hp, "atk": 0, "def": 0, "speed": 0.0}, true)
	units["cd_child_a"] = data.units.soldier.duplicate()
	units["cd_child_b"] = data.units.soldier.duplicate()
	var map := Map.new()
	map.setup(Map.blank_dict(28, 24), data.terrains, data.rules, data.objects)
	var skill := dash()
	if summon:
		# §20.3a。3 は対象のマスク。撃破1回につき中継部品を1回経て候補のうち1体だけ。
		skill.parts.ghost = {"func": "missile", "joint_skill": true, "vt_chain": true, "next3": ["child"]}
		skill.parts["child"] = {"func": "summon", "add2": "cd_child_a,cd_child_b", "summon_level": 100}
	var squads := [
		{"team": 0, "leader": "cd_runner", "x": 6, "y": 8, "facing": [1, 0], "hold": true, "troops": [],
			"leader_skill": skill, "leader_classic": Classic.resolve(skill, "cd_shot", {"cd_shot": skill})},
		{"team": 1, "leader": "cd_foe", "x": 10, "y": 8, "facing": [-1, 0], "hold": true, "troops": []},
		{"team": 1, "leader": "cd_foe", "x": 20, "y": 20, "facing": [-1, 0], "hold": true, "troops": []},
	]
	var stage := {"_owners": ["cd_a", "cd_b"], "_attack_team": 0, "squads": squads, "_growth_rules": Growth.rules_with(NO_LEVEL)}
	var rules: Dictionary = data.rules.duplicate(true)
	rules["time_limit_sec"] = 300
	var sim := Sim.new()
	sim.setup(map, stage, units, rules, 47, [], EffectData.effects_v2(data.effects), data.move_types)
	sim.set_auto(0, false)
	sim.set_auto(1, false)
	return sim


func _summon_on_kill() -> void:
	for hp in [5, 100000]:
		var sim := _make_sim(true, hp)
		for tick in 120:
			sim.step()
		_check(sim.n == (4 if hp == 5 else 3), "撃破時だけ1体を連鎖召喚（的のHP %d、人数 %d）" % [hp, sim.n])
		if sim.n == 4:
			_check(sim.team[3] == 0, "倒した側の味方として出現")


func _ghosts(sim: Sim) -> int:
	var shots: PackedFloat32Array = sim.native.get_classic_shots()
	var count := 0
	for i in range(0, shots.size(), 8):
		if is_equal_approx(shots[i + 5], 20.0):
			count += 1
	return count


func _battle() -> void:
	var sim := _make_sim()
	_check(sim.classic_enabled and sim.prepare_checkpoint(), "afterdeath つきの技を登録し、途中保存の準備ができる（%s）" % sim.checkpoint_problem)
	var foe: int = sim.squad_leader[sim.stage_squad_ids[1]]
	var most := 0
	var saved := PackedByteArray()
	var died_at := -1
	for i in 120:
		sim.step()
		var ghosts := _ghosts(sim)
		most = maxi(most, ghosts)
		if died_at < 0 and sim.native.get_alive()[foe] == 0:
			died_at = i
		if saved.is_empty() and ghosts > 0:
			saved = sim.capture_checkpoint()
	_check(died_at >= 0, "弱い的が倒れる")
	_check(most == 1, "倒したとき afterdeath の部品が1発だけ出る（rush 3 を見ない、剣でも飛ぶ。最大 %d 発）" % most)
	var core: PackedByteArray = sim.native.capture_checkpoint()
	_check(core.size() > 8 and core[4] == 35, "原作式の技のある途中保存は版35（#1495 以降の原作式の技の欄）")
	var reload := _make_sim()
	reload.prepare_checkpoint()
	_check(not saved.is_empty() and reload.restore_checkpoint(saved), "版35を読み戻せる（%s）" % reload.checkpoint_problem)
	_check(_ghosts(reload) == 1, "読み戻した後も afterdeath の弾が残っている")
