# 状態「狙われない」（BATTLE-SUMMON-SKILLS §3・§12 S4、段階 S4）を、画面なしで確かめる。
#   常に効く技の statuses・補助の技の30秒の状態・Lua の status_apply の3通りで、敵に狙われず、切れたら狙われる。
#   敵側の対象選び（select_units）と攻撃の指示にも入らない。味方からは選べる。状態の定義の untargetable は真偽だけ。
# 使い方：godot --headless --path . --script res://tests/check_untargetable_status.gd
extends SceneTree

const Loader := preload("res://scripts/data_loader.gd")
const Map := preload("res://scripts/battle_map.gd")
const Sim := preload("res://scripts/battle_sim.gd")
const EffectData := preload("res://scripts/effect_data.gd")
const SkillHitLua := preload("res://scripts/skill_hit_lua.gd")
const Skill := preload("res://scripts/combat_skill.gd")

const HIDER := Vector2(6.5, 6.5)
const SHOOTER := Vector2(9.5, 6.5)
const MATE := Vector2(6.5, 9.5)

var passed := 0
var failed := 0
var data := {}
var effects := {}


func _initialize() -> void:
	if _check(ClassDB.class_has_method("BattleNative", "summon_units") and ClassDB.class_exists("LuaAPI"),
			"戦闘コアに狙われない状態と Lua がある"):
		data = Loader.load_all()
		effects = EffectData.effects_v2(data.effects)
		effects["t_hide"] = EffectData.EFFECT_DEFAULTS.merged({"name": "隠れ身", "duration_sec": 10.0, "untargetable": true}, true)
		effects["t_hide30"] = EffectData.EFFECT_DEFAULTS.merged({"name": "霧隠れ", "duration_sec": 30.0, "untargetable": true}, true)
		_check_fields()
		_check_plain()
		_check_passive()
		_check_buff_30()
		_check_lua_apply()
	print("狙われない状態　成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed > 0))


func _check(ok: bool, message: String) -> bool:
	if ok:
		passed += 1
	else:
		failed += 1
		print("失敗：", message)
	return ok


func _units() -> Dictionary:
	var units: Dictionary = data.units.duplicate(true)
	units["ut_hider"] = data.units.soldier.merged({"name": "隠れる人", "hp": 100000, "atk": 0, "speed": 0.0}, true)
	units["ut_shooter"] = data.units.archer.merged({"name": "射手", "hp": 100000, "atk": 30, "speed": 0.0}, true)
	return units


# 0：隠れる人（陣営0、技 skill）、1：射手（陣営1、3マス先、自動で狙う）、2：隠れる人の味方（陣営0）。
func _battle(skill := {}) -> Sim:
	var map := Map.new()
	map.setup(Map.blank_dict(24, 20), data.terrains, data.rules, data.objects)
	var hider := {"team": 0, "leader": "ut_hider", "x": HIDER.x, "y": HIDER.y, "facing": [1, 0], "hold": true, "troops": []}
	if not skill.is_empty():
		hider["leader_skill"] = skill
	var squads := [hider,
		{"team": 1, "leader": "ut_shooter", "x": SHOOTER.x, "y": SHOOTER.y, "facing": [-1, 0], "hold": true, "troops": []},
		{"team": 0, "leader": "ut_hider", "x": MATE.x, "y": MATE.y, "facing": [1, 0], "hold": true, "troops": []}]
	var stage := {"_owners": ["", "", ""], "_attack_team": 0, "squads": squads}
	var rules: Dictionary = data.rules.duplicate(true)
	rules["time_limit_sec"] = 600
	var sim := Sim.new()
	sim.setup(map, stage, _units(), rules, 7, [], effects, data.move_types)
	sim.set_auto(0, false)
	sim.set_auto(1, true)
	return sim


func _leader(sim: Sim, slot: int) -> int:
	return sim.squad_leader[sim.stage_squad_ids[slot]]


func _hp(sim: Sim, unit: int) -> float:
	return float(sim.hp[unit])


func _steps(sim: Sim, count: int) -> void:
	for i in count:
		sim.step()


# 射手（陣営1）から見た敵側の対象選びと、隠れる人の味方から見た対象選び。
func _enemy_picks(sim: Sim) -> Array:
	var got: Variant = sim._script_select_units(_leader(sim, 1), {"shape": "all", "side": "enemy"})
	return got if got is Array else []


func _ally_picks(sim: Sim) -> Array:
	var got: Variant = sim._script_select_units(_leader(sim, 2), {"shape": "all", "side": "ally"})
	return got if got is Array else []


# 狙われていないこと：体力が減らない・敵の対象選びに入らない・攻撃の指示を受け付けない・味方からは選べる。
func _hidden_checks(sim: Sim, label: String) -> void:
	var hider := _leader(sim, 0)
	var before := _hp(sim, hider)
	_steps(sim, 150)
	_check(_hp(sim, hider) == before, "%s：射手に狙われず、体力が減らない（%s → %s）" % [label, before, _hp(sim, hider)])
	_check(sim.unit_untargetable(hider, 1) and not sim.unit_untargetable(hider, 0) and not sim.unit_untargetable(_leader(sim, 2), 1),
		"%s：相手の陣営から見たときだけ狙われない" % label)
	_check(not _enemy_picks(sim).has(hider) and _enemy_picks(sim).has(_leader(sim, 2)),
		"%s：敵側の select_units に入らない（味方の %d は入る）" % [label, _leader(sim, 2)])
	_check(_ally_picks(sim).has(hider), "%s：味方側の select_units には入る" % label)
	var logged: int = sim.order_log.size()
	sim.order_attack(sim.stage_squad_ids[1], sim.stage_squad_ids[0])
	_check(sim.order_log.size() == logged, "%s：攻撃の指示を受け付けない" % label)


func _check_fields() -> void:
	_check(EffectData.private_effect_problem({"my_hide": {"name": "隠れ", "untargetable": true}}, {}).is_empty()
		and EffectData.private_effect_problem({"my_hide": {"name": "隠れ"}}, {}).is_empty(), "untargetable は真偽か省略")
	_check(not EffectData.private_effect_problem({"my_hide": {"name": "隠れ", "untargetable": 1}}, {}).is_empty()
		and not EffectData.private_effect_problem({"my_hide": {"name": "隠れ", "untargetable": "yes"}}, {}).is_empty(),
		"untargetable が真偽以外なら誤り")
	_check(not EffectData.EFFECT_DEFAULTS.has("untargetable"), "既定の欄には足さない（省略＝狙われる）")


func _check_plain() -> void:
	var sim := _battle()
	var hider := _leader(sim, 0)
	var before := _hp(sim, hider)
	_steps(sim, 150)
	_check(_hp(sim, hider) < before, "状態なし：射手が狙って体力が減る（%s → %s）" % [before, _hp(sim, hider)])
	_check(not sim.unit_untargetable(hider, 1) and _enemy_picks(sim).has(hider), "状態なし：敵側の対象選びに入る")
	var logged: int = sim.order_log.size()
	sim.order_attack(sim.stage_squad_ids[1], sim.stage_squad_ids[0])
	_check(sim.order_log.size() == logged + 1, "状態なし：攻撃の指示を受け付ける")


func _check_passive() -> void:
	var sim := _battle({"name": "隠れ身", "kind": "passive", "statuses": [{"id": "t_hide"}]})
	_hidden_checks(sim, "常に効く技")
	_steps(sim, int(data.rules.tick_rate) * 12)
	_check(sim.unit_untargetable(_leader(sim, 0), 1), "常に効く技：状態の時間（10秒）が過ぎても切れない")


func _check_buff_30() -> void:
	var skill := {"name": "霧隠れ", "kind": "ally_buff", "reach": 1, "cooldown": 600, "status": "t_hide30",
		"target": {"shape": "circle"}}
	var sim := _battle(skill)
	var hider := _leader(sim, 0)
	var guard := 0
	while not sim.unit_untargetable(hider, 1) and guard < 60:
		sim.step()
		guard += 1
	if not _check(sim.unit_untargetable(hider, 1), "補助の技：自分に30秒の狙われない状態がかかる"):
		return
	_hidden_checks(sim, "補助の技（30秒）")
	var rate := int(data.rules.tick_rate)
	_steps(sim, rate * 30 - 150)
	_check(not sim.unit_untargetable(hider, 1), "補助の技：30秒で切れる")
	var before := _hp(sim, hider)
	_steps(sim, 150)
	_check(_hp(sim, hider) < before and _enemy_picks(sim).has(hider), "補助の技：切れたら狙われる（%s → %s）" % [before, _hp(sim, hider)])


func _check_lua_apply() -> void:
	var sim := _battle()
	var hider := _leader(sim, 0)
	var runner := SkillHitLua.new()
	var problem := runner.compile("t", "status_apply(hit_attacker(), \"t_hide30\")")
	if not _check(problem.is_empty(), "Lua の status_apply を読める %s" % problem):
		return
	var context: Dictionary = sim._lua_context("hit", {}, sim.utype[hider])
	var result := runner.evaluate("t", 0.0, sim.tick, Skill.on_hit_effect_ids(effects), hider, -1, sim._hit_lua_read, context)
	_check(String(result.problem).is_empty(), "Lua を動かせる %s" % result.problem)
	sim._apply_lua_result(result, hider, -1, sim.utype[hider], [])
	sim.step()
	_check(sim.unit_untargetable(hider, 1), "Lua の status_apply で狙われない状態がかかる")
	_hidden_checks(sim, "Lua の status_apply")
	sim._apply_status_requests([["remove", hider, "t_hide30", 1]])
	var before := _hp(sim, hider)
	_steps(sim, 150)
	_check(not sim.unit_untargetable(hider, 1) and _hp(sim, hider) < before, "状態を外したら狙われる")
