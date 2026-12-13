# 召喚の grant（BATTLE-SUMMON-SKILLS §1.1・§6・§12 S5）を、画面なしで確かめる。
#   技の欄 summon.grant と Lua の summon_unit・summon_person の grant で、呼んだユニットに技を付ける（範囲 battle）。
#   召喚物に付けられるのは常に効く技だけ（攻撃の技は警告して飛ばす）。
# 使い方：godot --headless --path . --script res://tests/check_summon_grant.gd
extends SceneTree

const Loader := preload("res://scripts/data_loader.gd")
const Map := preload("res://scripts/battle_map.gd")
const Sim := preload("res://scripts/battle_sim.gd")
const Skill := preload("res://scripts/combat_skill.gd")
const EffectData := preload("res://scripts/effect_data.gd")
const SkillHitLua := preload("res://scripts/skill_hit_lua.gd")

var passed := 0
var failed := 0
var data := {}
var effects := {}


func _initialize() -> void:
	if _check(ClassDB.class_has_method("BattleNative", "summon_units") and ClassDB.class_exists("LuaAPI"),
			"戦闘コアに summon_units と Lua がある"):
		data = Loader.load_all()
		effects = EffectData.effects_v2(data.effects)
		_check_fields()
		_check_skill_grant()
		_check_lua_grant()
	print("召喚の grant　成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed > 0))


func _check(ok: bool, message: String) -> bool:
	if ok:
		passed += 1
	else:
		failed += 1
		print("失敗：", message)
	return ok


func _summon(grant: Variant = null) -> Dictionary:
	var skill := {"name": "呼ぶ", "kind": "summon_wave", "unit": "sgr_a", "count": 2, "alive_cap": 4, "reach": 6.0, "windup": 0.1,
		"summon": {}}
	if grant != null:
		skill.summon["grant"] = grant
	return skill


func _catalog() -> Dictionary:
	var timed := Skill.on_hit_effect_ids(effects)
	return {
		"sgr_guard": {"name": "守り", "kind": "passive", "statuses": [{"id": timed[0]}]},
		"sgr_watch": {"name": "見張り", "kind": "passive", "hooks": [{"on": "攻撃を受けた", "lua": "local x = 1"}]},
		"sgr_fire": Skill.homing_shot("火球").merged({"range": 6.0}, true),
	}


func _units() -> Dictionary:
	var units: Dictionary = data.units.duplicate(true)
	units["sgr_caller"] = data.units.soldier.merged({"name": "呼び手", "hp": 5000, "atk": 0, "speed": 0.0}, true)
	units["sgr_dummy"] = data.units.soldier.merged({"name": "的", "hp": 100000, "atk": 0, "speed": 0.0}, true)
	units["sgr_a"] = data.units.soldier.merged({"name": "呼ばれる", "hp": 100, "atk": 5, "speed": 0.0}, true)
	return units


# 0：呼び手（陣営0、技 skill）、1：的（陣営1、4マス先）。
func _battle(skill: Variant) -> Sim:
	var map := Map.new()
	map.setup(Map.blank_dict(28, 24), data.terrains, data.rules, data.objects)
	var caster := {"team": 0, "leader": "sgr_caller", "x": 6.5, "y": 6.5, "facing": [1, 0], "hold": true, "troops": []}
	if skill is Dictionary:
		caster["leader_skill"] = skill
	var squads := [caster,
		{"team": 1, "leader": "sgr_dummy", "x": 10.5, "y": 6.5, "facing": [-1, 0], "hold": true, "troops": []}]
	var stage := {"_owners": ["sgr_hero", ""], "_attack_team": 0, "squads": squads, "_battle_transform_skills": _catalog()}
	var rules: Dictionary = data.rules.duplicate(true)
	rules["time_limit_sec"] = 600
	var sim := Sim.new()
	sim.setup(map, stage, _units(), rules, 53, [], effects, data.move_types)
	sim.set_auto(0, false)
	sim.set_auto(1, false)
	return sim


func _leader(sim: Sim, slot: int) -> int:
	return sim.squad_leader[sim.stage_squad_ids[slot]]


func _passives(sim: Sim, unit: int) -> Array:
	return sim.unit_skills.skills_of(sim, unit).passives


func _until_summoned(sim: Sim, limit := 240) -> Array[int]:
	var guard := 0
	while sim.summons.rows.is_empty() and guard < limit and sim.winner == -1:
		sim.step()
		guard += 1
	var out: Array[int] = []
	for row: Dictionary in sim.summons.rows:
		out.append(int(row.unit))
	return out


func _has_effect(sim: Sim, unit: int, effect: String) -> bool:
	var index := sim.effect_ids.find(effect)
	var list: PackedInt32Array = sim.native.get_unit_effects(unit)
	for row in range(0, list.size(), 3):
		if list[row] == index and list[row + 1] > 0:
			return true
	return false


func _check_fields() -> void:
	_check(Skill.summon_problem(_summon(["sgr_guard"])).is_empty() and Skill.summon_problem(_summon([])).is_empty(),
		"grant は技IDの配列")
	_check(not Skill.summon_problem(_summon("sgr_guard")).is_empty(), "配列でない grant は誤り")
	_check(not Skill.summon_problem(_summon(["a", "b", "c", "d", "e"])).is_empty(), "5件の grant は誤り（4件まで）")
	_check(not Skill.summon_problem(_summon(["a", "a"])).is_empty() and not Skill.summon_problem(_summon([""])).is_empty(),
		"重なる技ID・空の技ID は誤り")
	_check(Skill.summon_options(_summon(["sgr_guard"])).get("grant") == ["sgr_guard"], "係が読む形に grant が入る")


# 技の欄：呼んだ全員に常に効く技が付き、状態がかかる。攻撃の技は付けず、ほかの技は付く。
func _check_skill_grant() -> void:
	var sim := _battle(_summon(["sgr_fire", "sgr_guard", "no_such"]))
	var units := _until_summoned(sim)
	if not _check(units.size() == 2, "2体出る（%s）" % [units]):
		return
	var status := String(_catalog().sgr_guard.statuses[0].id)
	_check(units.all(func(u: int) -> bool: return _passives(sim, u) == ["sgr_guard"] and _has_effect(sim, u, status)),
		"呼んだ全員に常に効く技が付き、状態がかかる")
	_check(units.all(func(u: int) -> bool: return String(sim.unit_skills.skills_of(sim, u).attack) == ""),
		"攻撃の技（召喚物には付けられない）と作品に無い技は飛ばす")
	var plain := _battle(_summon())
	var others := _until_summoned(plain)
	_check(not others.is_empty() and _passives(plain, others[0]).is_empty(), "grant の無い召喚は今のまま")


# Lua：summon_unit・summon_person の grant。
func _check_lua_grant() -> void:
	var sim := _battle(null)
	var caster := _leader(sim, 0)
	var runner := SkillHitLua.new()
	var problem := runner.compile("t", "local c = summon_unit{unit = \"sgr_a\", count = 2, grant = {\"sgr_watch\", \"sgr_guard\"}}\n"
		+ "unit_heal(hit_attacker(), #c)")
	_check(problem.is_empty(), "summon_unit に grant を書ける（%s）" % problem)
	var result := runner.evaluate("t", 0.0, sim.tick, [], caster, -1, sim._hit_lua_read, sim._lua_context("hit", {}, sim.utype[caster]))
	var units: Array[int] = []
	for row: Dictionary in sim.summons.rows:
		units.append(int(row.unit))
	_check(String(result.problem).is_empty() and units.size() == 2
		and units.all(func(u: int) -> bool: return _passives(sim, u) == ["sgr_watch", "sgr_guard"]),
		"Lua の summon_unit で呼んだ全員に並べた順で付く（%s）" % [result.problem])
	runner.compile("u", "summon_unit{unit = \"sgr_a\", grant = {\"a\", \"b\", \"c\", \"d\", \"e\"}}")
	var bad := runner.evaluate("u", 0.0, sim.tick, [], caster, -1, sim._hit_lua_read, sim._lua_context("hit", {}, sim.utype[caster]))
	_check(String(bad.problem).contains("grant"), "5件の grant は Lua の誤り")
	runner.compile("v", "summon_person{person = \"sgr_hero\", place = \"near\", near = hit_attacker(), grant = {\"sgr_guard\"}}")
	var before := sim.summons.rows.size()
	var person := runner.evaluate("v", 0.0, sim.tick, [], caster, -1, sim._hit_lua_read, sim._lua_context("hit", {}, sim.utype[caster]))
	_check(String(person.problem).is_empty(), "summon_person に grant を書ける（%s）" % [person.problem])
	if sim.summons.rows.size() > before:
		var copy := int(sim.summons.rows.back().unit)
		_check(_passives(sim, copy) == ["sgr_guard"], "写しにも grant の技が付く")
