# 召喚の限度数 ⑨ の forever（BATTLE-SUMMON-SKILLS §1.4・§12 S6 の 5・§15-8、段階 S6b、#1779）を、画面なしで確かめる。
#   uses × caster × forever × 2 の技を、2つの戦闘で1回ずつ使うと3つ目の戦闘では使えない。battle の行は戦闘ごとに 0 から。
#   人材でない使い手の forever の行は見ない。summon_count{span = "forever"}。戦闘の途中保存。
#   戦略：戦果を人材・勢力・作品全体へ足し、保存→読み込みで残り、古い保存（数えの無いもの）も読め、崩れた枠は捨てる。
#   戦場の作りは tests/check_summon_options.gd を使う。
# 使い方：godot --headless --path . --script res://tests/check_summon_limits_forever.gd
extends "res://tests/check_summon_options.gd"

const Forever := preload("res://scripts/summon_forever.gd")
const Strategy := preload("res://scripts/strategy/strategy_data.gd")
const Battle := preload("res://scripts/strategy/strategy_battle.gd")
const SkillHitLua := preload("res://scripts/skill_hit_lua.gd")
const EV_SUMMON_DUE := 9
const SIDES := {"0": "fa", "1": "fb"}


func _initialize() -> void:
	if _check(ClassDB.class_has_method("BattleNative", "summon_units"), "戦闘コアに summon_units がある"):
		data = Loader.load_all()
		effects = EffectData.effects_v2(data.effects)
		_check_fields()
		_check_three_battles()
		_check_not_person()
		_check_count_lua()
		_check_checkpoint()
		_check_strategy()
	print("ずっと数える召喚の限度数　成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed > 0))


# 1回の戦闘で1回まで（battle）、ずっとで2回まで（forever）。
func _limited() -> Dictionary:
	return _skill({"seconds": 1, "limits": [{"what": "uses", "by": "caster", "max": 1},
		{"what": "uses", "by": "caster", "span": "forever", "max": 2}]}, "sm_a", 1, 24)


func _check_fields() -> void:
	_check(Skill.valid(_limited()), "uses × caster × forever の行は正しい")
	var options := Skill.summon_options(_limited())
	_check(options.limits[2] == {"what": "uses", "by": "caster", "span": "forever", "max": 2}
		and not options.limits[1].has("span"), "summon_options は forever の行だけ span を残す")
	_check(Forever.clean({"uses": {"caster": 2, "skill:a": 1.0, "side": 3, "squad": -1, "skill:": 2}, "alive": {"caster": 1}}, "person")
		== {"uses": {"caster": 2, "skill:a": 1}}, "人材の数えの表は caster・squad・skill:技ID の正の整数だけ残す")
	_check(Forever.added({"uses": {"side": 1}}, {"uses": {"side": 2}, "spawned": {"side": 3}}, "faction")
		== {"uses": {"side": 3}, "spawned": {"side": 3}}, "数えを足す")


func _forever_battle(skill: Dictionary, forever: Dictionary, owner := "sm_hero") -> Sim:
	var map := Map.new()
	map.setup(Map.blank_dict(28, 24), data.terrains, data.rules, data.objects)
	var caster := {"team": 0, "leader": "sm_caller", "x": CASTER.x, "y": CASTER.y, "facing": [1, 0], "hold": true,
		"troops": [], "leader_skill": skill, "leader_skill_id": "sm_call", "leader_level": 1}
	var squads := [caster,
		{"team": 1, "leader": "sm_dummy", "x": DUMMY.x, "y": DUMMY.y, "facing": [-1, 0], "hold": true, "troops": []},
		{"team": 0, "leader": "sm_dummy", "x": FRIEND.x, "y": FRIEND.y, "facing": [1, 0], "hold": true, "troops": []},
		{"team": 1, "leader": "sm_dummy", "x": FOE.x, "y": FOE.y, "facing": [-1, 0], "hold": true, "troops": []}]
	var value := forever.duplicate(true)
	value["sides_factions"] = SIDES
	var stage := {"_owners": [owner, "", "sm_friend", ""], "_attack_team": 0, "squads": squads, "_summon_forever": value}
	var rules: Dictionary = data.rules.duplicate(true)
	rules["time_limit_sec"] = 600
	var sim := Sim.new()
	sim.want_events = true
	sim.setup(map, stage, _units(), rules, 51, [], effects, data.move_types)
	sim.set_auto(0, false)
	sim.set_auto(1, false)
	return sim


func _uses(sim: Sim, steps := 600) -> int:
	var due := 0
	var caster := _leader(sim, 0)
	for i in steps:
		sim.step()
		var ev: PackedFloat32Array = sim.native.get_events()
		for k in range(0, ev.size(), 5):
			if int(ev[k]) == EV_SUMMON_DUE and int(ev[k + 1]) == caster:
				due += 1
	return due


# 戦果の形（forever_result）を、次の戦闘のステージの形（persons・sides・field）へ足す。
func _carry(stage: Dictionary, result: Dictionary) -> Dictionary:
	var out := stage.duplicate(true)
	for id: String in result.get("persons", {}):
		out.get_or_add("persons", {})[id] = Forever.added(out.get("persons", {}).get(id, {}), result.persons[id], "person")
	for faction: String in result.get("factions", {}):
		var team := "0" if faction == "fa" else "1"
		out.get_or_add("sides", {})[team] = Forever.added(out.get("sides", {}).get(team, {}), result.factions[faction], "faction")
	if result.has("field"):
		out["field"] = Forever.added(out.get("field", {}), result.field, "field")
	return out


func _check_three_battles() -> void:
	var carried := {}
	var uses: Array = []
	var results: Array = []
	for i in 3:
		var sim := _forever_battle(_limited(), carried)
		uses.append(_uses(sim))
		var result: Dictionary = sim.summons.forever_result(SIDES)
		results.append(result)
		carried = _carry(carried, result)
	_check(uses == [1, 1, 0], "1戦目・2戦目は1回ずつ、3戦目は forever の上限で使えない（%s）" % str(uses))
	_check(results[0].get("persons", {}).get("sm_hero", {}) == {"uses": {"caster": 1, "squad": 1, "skill:sm_call": 1},
		"spawned": {"caster": 1, "squad": 1, "skill:sm_call": 1}}, "戦果は人材ごと（caster・squad・技ごと）に返す（%s）" % str(results[0]))
	_check(results[0].get("factions", {}) == {"fa": {"uses": {"side": 1}, "spawned": {"side": 1}}}
		and results[0].get("field", {}) == {"uses": {"field": 1}, "spawned": {"field": 1}}, "陣営は勢力ID、戦場は作品全体へ返す")
	_check(results[2].is_empty() and carried.persons.sm_hero.uses.caster == 2, "使えない戦闘では何も増えない")


# 人材でない使い手（owners の無い部隊）は forever の上限 0 の行でも使える。人材なら使えない。
func _check_not_person() -> void:
	var zero := _skill({"seconds": 1, "limits": [{"what": "uses", "by": "caster", "max": 1},
		{"what": "uses", "by": "caster", "span": "forever", "max": 0}]}, "sm_a", 1, 24)
	var person := _forever_battle(zero, {})
	var nobody := _forever_battle(zero, {}, "")
	_check(_uses(person, 300) == 0 and _uses(nobody, 300) == 1, "人材でない使い手の forever の行は見ない")
	_check(nobody.summons.forever_added.is_empty() and nobody.summons.forever_result(SIDES).is_empty(),
		"人材でない使い手の召喚は forever に数えない")


func _lua(sim: Sim, unit: int, source: String) -> Dictionary:
	var runner := SkillHitLua.new()
	var problem := runner.compile("t", source)
	if not problem.is_empty():
		return {"problem": problem}
	return runner.evaluate("t", 0.0, sim.tick, [], unit, -1, sim._hit_lua_read, sim._lua_context("hit", {}, sim.utype[unit]))


func _check_count_lua() -> void:
	var sim := _forever_battle(_limited(), {"persons": {"sm_hero": {"uses": {"caster": 5}}}, "field": {"spawned": {"field": 7}}})
	_uses(sim, 300)
	var caster := _leader(sim, 0)
	var read := _lua(sim, caster, """
local a = summon_count{what = "uses", by = "caster", span = "forever"}
local b = summon_count{what = "uses", by = "caster"}
local c = summon_count{what = "spawned", by = "field", span = "forever"}
local d = summon_count{what = "uses", by = "caster", span = "forever", unit = %d}
if a ~= 5 or b ~= 0 or c ~= 7 or d ~= 0 then unit_hp("数が違う " .. a .. " " .. b .. " " .. c .. " " .. d) end
""" % _leader(sim, 1))
	_check(String(read.problem).is_empty(), "summon_count の forever は戦闘の前までの数え＋この戦闘の分。人材でない人は 0（%s）" % read.problem)
	var bad := _lua(sim, caster, "summon_count{what = \"uses\", by = \"caster\", span = \"always\"}")
	_check(String(bad.problem).contains("battle か forever"), "知らない span は誤り")


func _check_checkpoint() -> void:
	var sim := _forever_battle(_limited(), {})
	var resumed := _forever_battle(_limited(), {})
	_check(sim.prepare_checkpoint() and resumed.prepare_checkpoint(), "途中保存を準備する")
	_uses(sim, 300)
	var state = sim.capture_checkpoint()
	_check(resumed.restore_checkpoint(state) and resumed.summons.forever_added == sim.summons.forever_added
		and resumed.summons.forever_result(SIDES) == sim.summons.forever_result(SIDES),
		"途中保存から再開しても、この戦闘で増えた forever の数えが残る（%s）" % resumed.checkpoint_problem)
	_check(_uses(resumed, 300) == 0, "再開後も battle の行（1戦闘1回）が効く")


func _check_strategy() -> void:
	var doc: Dictionary = Loader.load_json("res://data/strategy/rebuilt_pass.json")
	var core = Strategy.make_core(doc)
	core.new_game(951)
	var attack: Dictionary = core.make_attack(["mio"], "pass")
	var result := {"winner": "defend", "survivors": {}, "summon_forever": {
		"persons": {"mio": {"uses": {"caster": 1, "skill:x": 2}}, "nobody": {"uses": {"caster": 9}}},
		"factions": {attack.attacker: {"uses": {"side": 1}}, "nowhere": {"uses": {"side": 4}}},
		"field": {"spawned": {"field": 3}}}}
	core.apply_battle(attack, result)
	core.apply_battle(attack, result)
	_check(core.persons.mio.get("summon_forever") == {"uses": {"caster": 2, "skill:x": 4}}
		and core.faction(attack.attacker).get("summon_forever") == {"uses": {"side": 2}}
		and core.summon_forever == {"spawned": {"field": 6}}, "戦果の forever を人材・勢力・作品全体へ足す")
	var stage := Battle.build_stage(core, core.make_attack(["mio"], "pass"), "attack")
	var value: Dictionary = stage.get("_summon_forever", {})
	_check(value.get("persons", {}).get("mio") == core.persons.mio.summon_forever
		and value.get("sides", {}).get(str(stage._attack_team)) == {"uses": {"side": 2}}
		and value.get("field") == {"spawned": {"field": 6}}
		and value.get("sides_factions", {}).get(str(stage._attack_team)) == attack.attacker, "次の出撃のステージへ数えを渡す")
	var saved: Dictionary = JSON.parse_string(JSON.stringify(core.to_dict()))
	var reopened = Strategy.make_core(doc)
	_check(reopened.from_dict(saved).is_empty() and reopened.persons.mio.get("summon_forever") == {"uses": {"caster": 2, "skill:x": 4}}
		and reopened.faction(attack.attacker).get("summon_forever") == {"uses": {"side": 2}}
		and reopened.summon_forever == {"spawned": {"field": 6}}, "戦略の保存→読み込みで数えが残る")
	var old_save: Dictionary = saved.duplicate(true)
	old_save.erase("summon_forever")
	for row: Dictionary in old_save.persons:
		row.erase("summon_forever")
	for row: Dictionary in old_save.factions:
		row.erase("summon_forever")
	var older = Strategy.make_core(doc)
	_check(older.from_dict(old_save).is_empty() and not older.persons.mio.has("summon_forever") and older.summon_forever.is_empty(),
		"古い保存（数えの無いもの）も読める")
	var broken: Dictionary = saved.duplicate(true)
	broken.summon_forever = {"spawned": {"field": -2, "side": 1}}
	for row: Dictionary in broken.persons:
		if row.id == "mio":
			row.summon_forever = {"uses": {"caster": "多い", "squad": 1}}
	var cleaned = Strategy.make_core(doc)
	_check(cleaned.from_dict(broken).is_empty() and cleaned.persons.mio.get("summon_forever") == {"uses": {"squad": 1}}
		and cleaned.summon_forever.is_empty(), "崩れた枠は読み込みで捨てる")
