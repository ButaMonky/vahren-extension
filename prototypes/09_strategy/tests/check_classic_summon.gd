# #1583 原作式の技 段階6：召喚（func summon）。自作の数値だけを使う。
# 使い方：godot --headless --path . --script res://tests/check_classic_summon.gd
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
	if _check(ClassDB.class_has_method("BattleNative", "get_classic_summon_levels"), "戦闘ライブラリが原作式の技に対応している"):
		data = Loader.load_all()
		_battle()
	print("check_classic_summon: %d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)


func _check(ok: bool, label: String) -> bool:
	if ok:
		passed += 1
	else:
		failed += 1
		print("  失敗：", label)
	return ok


func _shape() -> void:
	var index := {"cs_wisp": 4, "cs_imp": 5}
	var part := Classic.native_part(call_skill().parts.call, {}, index)
	_check(part.func == 4 and part.summon_list == PackedInt32Array([4, 5]) and not part.has("summon_type"),
		"add2 は呼ぶ兵種の候補の番号にする")
	_check(Classic.native_part({"func": "summon", "add": "cs_imp", "special": "on"}, {}, index).summon_type == 5 and
		Classic.native_part({"func": "summon", "add": "cs_imp", "special": "on"}, {}, index).special == 1, "add は1つの兵種、special の on は 1")
	_check(not Classic.native_part({"func": "summon", "add": "nobody"}, {}, index).has("summon_type"), "無い兵種は渡さない")
	_check(not Classic.native_part({"func": "missile", "add": "poi"}, {}, index).has("summon_type"), "summon でない部品の add は状態のまま")
	_check(Classic.field("summon_level")[3] <= Classic.WORKING_STAGE, "summon_level は戦闘で効く")


static func call_skill() -> Dictionary:
	return {"name": "試しの呼び出し", "kind": "classic", "entry": "call",
		"parts": {"call": {"func": "summon", "add2": "cs_wisp, cs_imp", "next_order": true, "rush": 2, "summon_level": 50,
			"check": 320}}}


func _make_sim() -> Sim:
	var units: Dictionary = data.units.duplicate(true)
	units["cs_caller"] = data.units.archer.merged({"name": "原作式の呼び手", "hp": 1000, "atk": 0, "speed": 0.0, "summon_max": 4}, true)
	units["cs_wisp"] = data.units.soldier.merged({"name": "呼ばれた灯", "speed": 0.0, "growth": {"hp": 10}}, true)
	units["cs_imp"] = data.units.soldier.merged({"name": "呼ばれた小鬼", "speed": 0.0}, true)
	units["cs_foe"] = data.units.soldier.merged({"name": "的", "hp": 100000, "atk": 0, "def": 0, "speed": 0.0}, true)
	var map := Map.new()
	map.setup(Map.blank_dict(28, 24), data.terrains, data.rules, data.objects)
	var skill := call_skill()
	var squads := [
		{"team": 0, "leader": "cs_caller", "x": 6, "y": 8, "facing": [1, 0], "hold": true, "troops": [], "leader_level": 10,
			"leader_skill": skill, "leader_classic": Classic.resolve(skill, "cs_call", {"cs_call": skill})},
		{"team": 1, "leader": "cs_foe", "x": 12, "y": 8, "facing": [-1, 0], "hold": true, "troops": []},
	]
	var stage := {"_owners": ["cs_a", "cs_b"], "_attack_team": 0, "squads": squads, "_growth_rules": Growth.rules_with(NO_LEVEL)}
	var rules: Dictionary = data.rules.duplicate(true)
	rules["time_limit_sec"] = 300
	var sim := Sim.new()
	sim.setup(map, stage, units, rules, 53, [], EffectData.effects_v2(data.effects), data.move_types)
	sim.set_auto(0, false)
	sim.set_auto(1, false)
	return sim


func _children(sim: Sim, caller: int) -> Array[int]:
	var out: Array[int] = []
	for unit in sim.n:
		if unit < sim.summon_sources.size() and sim.summon_sources[unit] == caller:
			out.append(unit)
	return out


func _battle() -> void:
	var sim := _make_sim()
	_check(sim.classic_enabled and sim.prepare_checkpoint(), "召喚の技を登録し、途中保存の準備ができる（%s）" % sim.checkpoint_problem)
	var caller: int = sim.squad_leader[sim.stage_squad_ids[0]]
	var saved := PackedByteArray()
	for i in 90:
		sim.step()
		if saved.is_empty() and not _children(sim, caller).is_empty():
			saved = sim.capture_checkpoint()
	var kids := _children(sim, caller)
	_check(kids.size() == 4, "rush 2 体ずつ、summon_max 4 に届くまで呼ぶ（%d 体）" % kids.size())
	if kids.size() >= 2:
		_check(sim.type_ids[sim.utype[kids[0]]] == "cs_wisp" and sim.type_ids[sim.utype[kids[1]]] == "cs_imp",
			"next_order なら候補を順に呼ぶ")
		_check(sim.team[kids[0]] == 0, "呼んだユニットは呼び手の味方")
		var near := (sim.pos[kids[0]] as Vector2).distance_to(sim.pos[caller])
		var far := (sim.pos[kids[0]] as Vector2).distance_to(sim.pos[sim.squad_leader[sim.stage_squad_ids[1]]])
		_check(near <= 3.5 and far >= 2.5, "呼んだユニットは呼び手の周り（range 既定 96px＝3 マス先）に出て、的のそばには出ない（呼び手から %.1f、的から %.1f、#2114）" % [near, far])
		var expect: float = Growth.stats_at(sim.types[sim.utype[kids[0]]], 5, {}, sim._classic_growth_rules).hp
		_check(expect > float(sim.types[sim.utype[kids[0]]].hp), "（試験の前提）レベル 5 の体力は素の体力より多い")
		_check(is_equal_approx(sim.max_hp[kids[0]], expect), "強さはレベル 5（呼び手のレベル 10 × 50%%。最大体力 %.1f、期待 %.1f）" %
			[sim.max_hp[kids[0]], expect])
		_check(sim._unit_level(kids[0]) == 5, "呼ばれたユニットのレベルを覚える（さらに呼ぶときの元、#2526）：%d" % sim._unit_level(kids[0]))
	var core: PackedByteArray = sim.native.capture_checkpoint()
	_check(core.size() > 8 and core[4] == 35, "原作式の技のある途中保存は版35")
	var reload := _make_sim()
	reload.prepare_checkpoint()
	_check(not saved.is_empty() and reload.restore_checkpoint(saved), "版35を読み戻せる（%s）" % reload.checkpoint_problem)
	_check(_children(reload, caller).size() == 2, "読み戻した後も呼んだユニットがいる")
	var back := _children(reload, caller)
	_check(not back.is_empty() and reload._unit_level(back[0]) == 5, "読み戻した後も呼ばれたユニットのレベルが残る（#2526）")
	_check(Sim._checkpoint_unit_levels_valid({3: 5}, 4) and not Sim._checkpoint_unit_levels_valid({4: 5}, 4)
		and not Sim._checkpoint_unit_levels_valid({1: 0}, 4) and not Sim._checkpoint_unit_levels_valid({1: 2.5}, 4)
		and not Sim._checkpoint_unit_levels_valid([], 4), "保存されたレベルの表を確かめる（#2526）")
	var probe := Sim.new()
	probe.summon_sources = PackedInt32Array([-1, -1, 0, 0])
	probe._unit_levels = {0: 10, 1: 3, 2: 5, 3: 7}
	probe._restore_summoned_levels({2: 4})
	_check(probe._unit_levels == {0: 10, 1: 3, 2: 4}, "読み戻すと呼ばれたユニットの分だけ入れ替わり、後から呼ばれた分は消える（#2526）：%s" % probe._unit_levels)
