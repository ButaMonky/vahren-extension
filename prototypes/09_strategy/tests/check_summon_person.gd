# 人材を呼ぶ（写し。BATTLE-SUMMON-SKILLS §2・§6・§12 S3、段階 S3）を、画面なしで確かめる。
#   1 写しの型・技・レベル　2 unit_person・unit_origin・unit_is_copy　3 select_units の origins・same_origin
#   4 写しは勝ち条件・戦果の本人に数えない　5 配列・一覧に無い人材・24体の上限・データの persons・敵の陣営
#   6 合図「触れた」の同じ人物に写しが入る・途中保存の origins。
#   作者の例（同一人物の反発を grant で写しに付ける）は技の付与（段階 S5）の後に試す。
#   戦場の作りは tests/check_summon_options.gd を使う。
# 使い方：godot --headless --path . --script res://tests/check_summon_person.gd
extends "res://tests/check_summon_options.gd"

const SkillHitLua := preload("res://scripts/skill_hit_lua.gd")
const PersonQuery := preload("res://scripts/person_query.gd")

var _log: Array = []


func _initialize() -> void:
	if _check(ClassDB.class_has_method("BattleNative", "summon_units"), "戦闘コアに summon_units がある"):
		main_script = load("res://scripts/main.gd")
		data = Loader.load_all()
		effects = EffectData.effects_v2(data.effects)
		_check_person_fields()
		_check_copy_form()
		_check_origin_reads()
		_check_select()
		_check_not_person()
		_check_lists()
		_check_data_persons()
		_check_touch()
		_check_paradox()
		_check_saved()
		_check_snapshot_fields()
	print("人材を呼ぶ（写し）　成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed > 0))


# 幽霊を呼ぶ技（写しの技が付いたか見るための技。写しは召喚物なので、この技で呼ぶことはない）。
func _ghost_skill() -> Dictionary:
	return {"name": "幽霊の呼び声", "kind": "summon_wave", "unit": "sm_a", "count": 1, "alive_cap": 1, "reach": 5.0,
		"windup": 0.5, "summon": {}}


# 友（sm_b）は 300 のダメージで倒れないように体力を多くする。
func _units() -> Dictionary:
	var units := super()
	units["sm_b"] = (units["sm_b"] as Dictionary).merged({"hp": 1000}, true)
	return units


func _person_skill(persons: Variant, extra := {}) -> Dictionary:
	var summon := {"persons": persons}
	summon.merge(extra, true)
	return {"name": "写し身の召喚", "kind": "summon_wave", "reach": 6.0, "windup": 0.1, "summon": summon}


# 0：呼び手（人材 sm_hero）、1：的、2：遠くの味方（人材 sm_friend、兵種 sm_b、Lv3）、3：遠くの敵。
#   人材の一覧には出撃していない sm_ghost（兵種 sm_a・Lv5・技 sm_ghost_call）と sm_far も入れる。
func _pbattle(skill: Dictionary, options := {}) -> Sim:
	var map := Map.new()
	map.setup(Map.blank_dict(28, 24), data.terrains, data.rules, data.objects)
	var caster := {"team": 0, "leader": "sm_caller", "x": CASTER.x, "y": CASTER.y, "facing": [1, 0], "hold": true,
		"troops": [], "leader_skill": skill, "leader_skill_id": "sm_call_copy"}
	var friend := {"team": 0, "leader": "sm_b", "x": FRIEND.x, "y": FRIEND.y, "facing": [1, 0], "hold": true, "troops": [],
		"leader_level": 3}
	if options.has("friend_skill"):
		friend["leader_skill"] = options.friend_skill
	var squads := [caster,
		{"team": 1, "leader": "sm_dummy", "x": DUMMY.x, "y": DUMMY.y, "facing": [-1, 0], "hold": true, "troops": []},
		friend,
		{"team": 1, "leader": "sm_dummy", "x": FOE.x, "y": FOE.y, "facing": [-1, 0], "hold": true, "troops": []}]
	var snapshot := [
		{"id": "sm_hero", "name": "呼び手", "leader": "sm_caller", "level": 1},
		{"id": "sm_friend", "name": "友", "leader": "sm_b", "level": 3},
		{"id": "sm_ghost", "name": "幽霊", "leader": "sm_a", "level": 5, "battle_skill": "sm_ghost_call"},
		{"id": "sm_far", "name": "遠く", "leader": "sm_a", "level": 2}]
	var stage := {"_owners": ["sm_hero", "", "sm_friend", ""], "_attack_team": 0, "squads": squads,
		"_person_snapshot": snapshot, "_battle_transform_skills": {"sm_ghost_call": _ghost_skill(), "sm_call_copy": skill}}
	if options.get("growth", false):
		stage["_growth_on"] = true
	var rules: Dictionary = data.rules.duplicate(true)
	rules["time_limit_sec"] = 600
	var sim := Sim.new()
	sim.want_events = true
	sim.setup(map, stage, _units(), rules, 51, [], effects, data.move_types)
	sim.set_auto(0, false)
	sim.set_auto(1, false)
	return sim


# 命中時の Lua を呼び手を hit_attacker として1回動かす。unit_hp(u) で読んだ番号を _log に残す。
func _run(sim: Sim, source: String) -> Dictionary:
	var runner := SkillHitLua.new()
	var problem := runner.compile("t", source)
	if not problem.is_empty():
		return {"problem": problem}
	_log = []
	var read := func(kind: String, unit: int, extra: Variant) -> Variant:
		if kind == "unit_hp":
			_log.append(unit)
		return sim._hit_lua_read(kind, unit, extra)
	return runner.evaluate("t", 0.0, sim.tick, [], _leader(sim, 0), -1, read, sim._lua_context("hit"))


func _copies(sim: Sim) -> Array:
	var units := sim.summons.origins.keys()
	units.sort()
	return units


func _check_person_fields() -> void:
	_check(Skill.valid(_person_skill(["sm_ghost", "sm_friend"])) and Skill.valid(_person_skill("sm_ghost")),
		"summon.persons（人材IDか配列）の技は正しい")
	var counted := _person_skill(["sm_ghost", "sm_friend"])
	counted["count"] = 2
	var wrong := _person_skill(["sm_ghost", "sm_friend"])
	wrong["count"] = 1
	_check(Skill.valid(counted) and not Skill.valid(wrong), "count は書かないか、並べた人数と同じ")
	var with_unit := _person_skill(["sm_ghost"])
	with_unit["unit"] = "sm_a"
	_check(not Skill.valid(with_unit) and not Skill.valid(_person_skill(["sm_ghost"], {"level": {"fixed": 3}})),
		"persons と unit・level は一緒に書かない")
	_check(not Skill.valid(_person_skill([])) and not Skill.valid(_person_skill(["a", "b", "c", "d", "e", "f", "g", "h", "i"]))
		and not Skill.valid(_person_skill([3])), "persons は1〜8件の人材ID")
	var options := Skill.summon_options(_person_skill(["sm_ghost", "sm_friend"]))
	_check(options.persons == ["sm_ghost", "sm_friend"] and options.units.is_empty() and options.limits[0].max == 2,
		"係の形：persons を並べた順、同時の数の既定は人数（%s）" % [options.limits[0]])


# 1：写しはその人材の兵種・技・レベル。戦闘に本人がいれば、その時のレベル。
func _check_copy_form() -> void:
	var sim := _pbattle(_person_skill(["sm_ghost", "sm_friend"]), {"growth": true})
	var copies := _until_summoned(sim)
	_check(copies.size() == 2, "2人の写しが出る（%d）" % copies.size())
	if copies.size() != 2:
		return
	_check(_summoned_ids(sim, copies) == ["sm_a", "sm_b"], "並べた順に、それぞれの人材の兵種で出る（%s）" % [_summoned_ids(sim, copies)])
	var ghost_type: Dictionary = sim.types[sim.utype[copies[0]]]
	_check(ghost_type.get("summon_options", {}).get("skill") == "sm_ghost_call", "写しはその人材の技（battle_skill）を持つ")
	_check(sim.person_level("sm_ghost") == 5 and sim.person_level("sm_friend") == 3, "レベルは一覧の値と、戦闘中の本人の値")
	var def: Dictionary = _units().sm_a
	var expect := Growth.stat_bonus(def, 5, {}, sim._growth_rules_all)
	var got: Variant = sim._unit_stat_growth.get(copies[0], {})
	_check(Growth.is_zero_bonus(expect) or (got is Dictionary and is_equal_approx(float(got.get("hp", 0)), float(expect.hp))),
		"写しの強さは人材のレベル5の分（%s・%s）" % [got, expect])
	var friend := _leader(sim, 2)
	sim.growth.units[friend].level = 6
	_check(sim.person_level("sm_friend") == 6, "本人のレベルが上がれば写しもその値")
	_check(sim.copy_type("sm_ghost") == sim.utype[copies[0]], "同じ人材の写しは同じ型")


# 2：unit_person は本人だけ、unit_origin は本人も写しも、unit_is_copy は写しだけ。
func _check_origin_reads() -> void:
	var sim := _pbattle(_person_skill(["sm_friend"]))
	var copies := _until_summoned(sim)
	if not _check(copies.size() == 1, "写しが出る"):
		return
	var copy: int = copies[0]
	var friend := _leader(sim, 2)
	var result := _run(sim, ("if unit_person(%d) == \"\" and unit_origin(%d) == \"sm_friend\" and unit_is_copy(%d) " +
		"and unit_person(%d) == \"sm_friend\" and unit_origin(%d) == \"sm_friend\" and not unit_is_copy(%d) " +
		"and unit_origin(%d) == \"\" then unit_hp(0) end") % [copy, copy, copy, friend, friend, friend, _leader(sim, 1)])
	_check(String(result.get("problem", "")).is_empty() and _log == [0], "写しと本人の読み方 " + String(result.get("problem", "")))


# 3：select_units の origins は本人と写しの両方、same_origin は同じ人物のそのユニット以外。
func _check_select() -> void:
	var sim := _pbattle(_person_skill(["sm_friend", "sm_friend"]))
	var copies := _until_summoned(sim)
	if not _check(copies.size() == 2, "同じ人材の写しが2人出る"):
		return
	var friend := _leader(sim, 2)
	var all: Array = sim._script_select_units(_leader(sim, 0), {"shape": "all", "side": "both", "origins": ["sm_friend"]})
	all.sort()
	var want := [friend] + copies
	want.sort()
	_check(all == want, "origins で本人と写しの両方（%s）" % [all])
	var same: Array = sim._script_select_units(_leader(sim, 0), {"shape": "all", "side": "both", "same_origin": copies[0]})
	same.sort()
	var others := [friend, copies[1]]
	others.sort()
	_check(same == others, "same_origin は同じ人物のそのユニット以外（%s）" % [same])
	_check(sim._script_select_units(_leader(sim, 0), {"shape": "all", "side": "both", "origins": ["sm_nobody"]}).is_empty(),
		"戦闘に居ない人材の origins は誰にも当たらない")
	var lua := _run(sim, "local list = select_units{shape = \"all\", side = \"both\", origins = {\"sm_friend\"}}\nunit_hp(#list)")
	_check(String(lua.get("problem", "")).is_empty() and _log == [3], "Lua の select_units にも origins がある " + String(lua.get("problem", "")))


# 4：写しは勝ち条件・戦果の本人に数えない。
func _check_not_person() -> void:
	var sim := _pbattle(_person_skill(["sm_friend"]))
	var copies := _until_summoned(sim)
	if copies.is_empty():
		return
	var friend := _leader(sim, 2)
	_check(sim._living_person_unit("sm_friend") == friend and sim._unit_person_id(copies[0]) == "", "写しは本人の隊長ではない")
	sim.native.adjust_unit_hp(friend, -1e7)
	sim.step()
	_check(sim._living_person_unit("sm_friend") == -1 and sim.alive[copies[0]] == 1,
		"本人が倒れたら写しが生きていても「その人材」は倒れた扱い")
	_check(sim.living_origin_unit("sm_friend") == copies[0], "出る場所・つなぐ先の person は本人が居なければ写し")
	_check(sim._battle_person_slots.keys().size() == 2 and not sim._battle_person_slots.has("sm_ghost"),
		"写しは出撃した人材の記録に入らない")


# 5：summon_person の配列・一覧に無い人材・空の配列・24 体の上限・敵の陣営。
func _check_lists() -> void:
	var sim := _pbattle(_skill(null))
	var result := _run(sim, "local ids = summon_person{person = {\"sm_ghost\", \"sm_nobody\", \"sm_far\"}}\n" +
		"for _, u in ipairs(ids) do unit_hp(u) end")
	_check(String(result.get("problem", "")).is_empty() and _log.size() == 2, "一覧に無い人材は飛ばす " + String(result.get("problem", "")))
	if _log.size() == 2:
		_check(sim.unit_origin_id(_log[0]) == "sm_ghost" and sim.unit_origin_id(_log[1]) == "sm_far", "並べた順に出て番号が返る")
	var empty := _run(sim, "local ids = summon_person{person = {}}\nunit_hp(#ids)")
	_check(String(empty.get("problem", "")).is_empty() and _log == [0], "空の配列は何もせず空を返す")
	var bad := _run(sim, "summon_person{person = \"sm_ghost\", count = 2}")
	_check(String(bad.get("problem", "")).contains("count"), "summon_person に count は無い")
	var many := _pbattle(_skill(null))
	var list := "{" + ", ".join(range(30).map(func(_i: int) -> String: return "\"sm_far\"")) + "}"
	var big := _run(many, "local ids = summon_person{person = %s}\nunit_hp(#ids)" % list)
	_check(String(big.get("problem", "")).is_empty() and _log == [24], "1回の実行で24体まで（%s）" % [_log])
	var foe := _pbattle(_skill(null))
	_run(foe, "local ids = summon_person{person = \"sm_friend\", side = \"enemy\"}\nunit_hp(ids[1])")
	_check(_log.size() == 1 and foe.team[_log[0]] == 1 and foe.unit_origin_id(_log[0]) == "sm_friend",
		"side = \"enemy\" で本人の写しが相手の陣営に出る")
	var picked := _pbattle(_skill(null))
	var pick := _run(picked, "local ids = find_persons{ids = {\"sm_ghost\", \"sm_far\"}}\n" +
		"local got = summon_person{person = pick_random(ids, 1)}\nunit_hp(got[1])")
	_check(String(pick.get("problem", "")).is_empty() and _log.size() == 1, "find_persons・pick_random の配列をそのまま渡せる " + String(pick.get("problem", "")))


# 5：データの persons は並べた全員を出す。
func _check_data_persons() -> void:
	var sim := _pbattle(_person_skill(["sm_far", "sm_ghost", "sm_far"]))
	var copies := _until_summoned(sim)
	_check(copies.map(func(u: int) -> String: return sim.unit_origin_id(u)) == ["sm_far", "sm_ghost", "sm_far"],
		"データの persons は並べた全員（重なりは重なった数）を順に出す")
	var unknown := _pbattle(_person_skill(["sm_nobody", "sm_far"]))
	var some := _until_summoned(unknown)
	_check(some.size() == 1 and unknown.unit_origin_id(some[0]) == "sm_far", "一覧に無い人材は出さない")


# 6：合図「触れた」の same_origin・origin に写しが入る。
func _check_touch() -> void:
	var sim := _pbattle(_person_skill(["sm_friend"]))
	var copies := _until_summoned(sim)
	if copies.is_empty():
		return
	var friend := _leader(sim, 2)
	# 候補には自分も入る（触れたかを測る所で自分を外す）。
	var same: Array = sim._hook_touch_candidates(copies[0], {"same_origin": true}, {})
	_check(same.has(friend) and same.size() == 2, "写しから見た同じ人物に本人が入る（%s）" % [same])
	var both: Array = sim._hook_touch_candidates(_leader(sim, 0), {"origin": "sm_friend"}, {})
	both.sort()
	var want := [friend, copies[0]]
	want.sort()
	_check(both == want and sim.origin_of(copies[0]) == "sm_friend", "origin で本人と写しの両方")


# 6：作者の例（並行世界の同一人物）を、本人の常に効く技で：写しが本人に1マスまで近づいた刻みの次に、写しが倒れ、本人に 300。
#   写しは本人のそばに出て、出た時から近いので、本人の側の合図（相手が写しのときだけ）で動く。途中保存から再開しても同じ。
func _check_paradox() -> void:
	var paradox := {"name": "同一人物の反発", "kind": "passive",
		"hooks": [{"on": "touch", "same_origin": true, "distance": 1, "times": 1,
			"lua": "if unit_is_copy(hook_other()) then\n    unit_damage(hook_other(), 99999)\n    unit_damage(hook_unit(), 300)\nend"}]}
	if not _check(Skill.valid(paradox), "同一人物の反発の技は正しい"):
		return
	var skill := _person_skill(["sm_friend"], {"place": "person", "place_person": "sm_friend"})
	var sim := _pbattle(skill, {"friend_skill": paradox})
	_check(sim.prepare_checkpoint(), "途中保存を準備する " + sim.checkpoint_problem)
	var friend := _leader(sim, 2)
	var before: float = sim.hp[friend]
	var copies := _until_summoned(sim)
	if not _check(copies.size() == 1, "本人のそばに写しが出る"):
		return
	var bytes := sim.capture_checkpoint()
	var loaded := _pbattle(skill, {"friend_skill": paradox})
	_check(loaded.prepare_checkpoint() and loaded.restore_checkpoint(bytes), "写しが出た所から読み込む " + loaded.checkpoint_problem)
	for i in 40:
		sim.step()
		loaded.step()
	_check(sim.alive[copies[0]] == 0 and is_equal_approx(before - sim.hp[friend], 300.0),
		"写しが倒れ、本人に 300（%s → %s）" % [before, sim.hp[friend]])
	_check(loaded.alive[copies[0]] == 0 and is_equal_approx(loaded.hp[friend], sim.hp[friend]), "読み込んだ戦闘でも同じ")


# 途中保存：写しの元の人材を保存し、読み込みで C++ の origin も入れ直す。
func _check_saved() -> void:
	var skill := _person_skill(["sm_friend"])
	var sim := _pbattle(skill)
	_check(sim.prepare_checkpoint(), "途中保存を準備する " + sim.checkpoint_problem)
	var copies := _until_summoned(sim)
	if copies.is_empty():
		return
	sim.step()
	var bytes := sim.capture_checkpoint()
	var payload := _payload(bytes)
	_check(payload.get("origins") == [[copies[0], "sm_friend"]], "写しの元の人材を保存する（%s）" % [payload.get("origins")])
	var loaded := _pbattle(skill)
	_check(loaded.prepare_checkpoint() and loaded.restore_checkpoint(bytes), "読み込む " + loaded.checkpoint_problem)
	_check(loaded.unit_origin_id(copies[0]) == "sm_friend", "読み込んだ後も写し")
	var same: Array = loaded._script_select_units(_leader(loaded, 0), {"shape": "all", "side": "both", "same_origin": copies[0]})
	_check(same == [_leader(loaded, 2)], "読み込んだ後も C++ の同じ人物の絞り込みが効く（%s）" % [same])
	var broken := payload.duplicate(true)
	broken.origins = [[copies[0], ""]]
	var bad := _pbattle(skill)
	_check(bad.prepare_checkpoint() and not bad.restore_checkpoint(_resign(bad, broken)), "形の違う写しの記録は読まない")
	var old := payload.duplicate(true)
	old.erase("origins")
	var older := _pbattle(skill)
	_check(older.prepare_checkpoint() and older.restore_checkpoint(_resign(older, old)), "origins の無い保存も読める")


# 写しの欄（成長の上書き・装備・見た目）は、人材を呼ぶ技か summon_person がある作品だけ足す。
func _check_snapshot_fields() -> void:
	_check(PersonQuery.needs_copies({"a": _person_skill(["x"])}) and PersonQuery.needs_copies({"b": {"hit_lua": "summon_person{person = \"x\"}"}})
		and not PersonQuery.needs_copies({"c": _skill({})}), "人材を呼ぶ技・summon_person の Lua があるか")
	var rows: Variant = PersonQuery.check_snapshot([{"id": "x", "growth": {"hp": 1}, "equipment": [{"slot": "weapon"}], "leader_motion": "m"}])
	_check(rows is Array and not (PersonQuery.check_snapshot([{"id": "x", "equipment": "sword"}]) is Array), "写しの欄の型を確かめる")
