# Lua の summon_unit{...}（BATTLE-SUMMON-SKILLS §6・§12 S2 の 8、段階 S2a）を、画面なしで確かめる。
#   出た番号を出た順に返す・1回の実行で4回／24体まで・後で Lua が誤りで止まっても出た召喚物は残る・
#   place（caster・point・near）・follow・side・誤りの知らせ・戻る直前の Lua では使えない・乱数の小関数と同じ結果。
#   戦場の作りは tests/check_summon_options.gd を使う。
# 使い方：godot --headless --path . --script res://tests/check_summon_unit_lua.gd
extends "res://tests/check_summon_options.gd"

const SkillHitLua := preload("res://scripts/skill_hit_lua.gd")

var _log: Array = []


func _initialize() -> void:
	if _check(ClassDB.class_has_method("BattleNative", "summon_units"), "戦闘コアに summon_units がある"):
		data = Loader.load_all()
		effects = EffectData.effects_v2(data.effects)
		_check_ids()
		_check_limits()
		_check_error_keeps()
		_check_places()
		_check_follow_side()
		_check_problems()
		_check_rewind_place()
		_check_random()
	print("Lua の summon_unit　成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed > 0))


# Lua を1回動かす。unit_hp(u) で読んだ番号を _log に残す（Lua の戻り値を外から見る）。
func _run(sim: Sim, source: String, place := "hit") -> Dictionary:
	var runner := SkillHitLua.new()
	var problem := runner.compile("t", source)
	if not problem.is_empty():
		return {"problem": problem}
	_log = []
	var read := func(kind: String, unit: int, extra: Variant) -> Variant:
		if kind == "unit_hp":
			_log.append(unit)
		return sim._hit_lua_read(kind, unit, extra)
	return runner.evaluate("t", 0.0, sim.tick, [], _leader(sim, 0), -1, read, sim._lua_context(place))


func _ids(sim: Sim) -> Array:
	return _log.map(func(u: int) -> String: return sim.type_ids[sim.utype[u]] if u < sim.n else "")


func _check_ids() -> void:
	var sim := _battle(_skill(null))
	var result := _run(sim, """
local ids = summon_unit{unit = {"sm_a", "sm_b"}, count = 2}
for _, u in ipairs(ids) do unit_hp(u) end
""")
	_check(String(result.problem).is_empty() and _ids(sim) == ["sm_a", "sm_a", "sm_b", "sm_b"],
		"出た番号を出た順に返す（%s %s）" % [result.problem, _ids(sim)])
	_check(_log.all(func(u: int) -> bool: return sim.alive[u] == 1 and sim.summon_sources[u] == _leader(sim, 0) and sim.team[u] == 0),
		"呼び手の味方として、その場で出る")
	var row: Dictionary = sim.summons.rows[0]
	_check(int(row.type) == -1 and row.vanish_with_caster and int(row.until) == -1, "Lua の召喚物も行を覚える（型は -1）")
	var editor := SkillHitLua.new()
	editor.compile("t", "summon_unit{unit = \"sm_a\"}")
	_check(String(editor.evaluate("t", 0.0, 0, []).problem).is_empty(), "戦闘につながっていない下見では何もしない")


func _check_limits() -> void:
	var sim := _battle(_skill(null))
	var result := _run(sim, """
for i = 1, 4 do unit_hp(summon_unit{unit = "sm_a"}[1]) end
summon_unit{unit = "sm_a"}
""")
	_check(String(result.problem).contains("4回") and _log.size() == 4 and sim.summons.rows.size() == 4,
		"5回目は誤りで、4回までに出たものは残る（%s）" % result.problem)
	var many := _battle(_skill(null))
	var over := _run(many, """
local a = summon_unit{unit = {"sm_a", "sm_b"}, count = 8}
local b = summon_unit{unit = {"sm_a", "sm_b"}, count = 8}
unit_hp(#a)
unit_hp(#b)
""")
	_check(String(over.problem).is_empty() and _log == [16, 8] and many.summons.rows.size() == 24,
		"1回の実行で24体まで（%s %s）" % [over.problem, _log])


func _check_error_keeps() -> void:
	var sim := _battle(_skill(null))
	var before := sim.n
	var result := _run(sim, """
summon_unit{unit = "sm_a", count = 2}
unit_hp("x")
""")
	_check(not String(result.problem).is_empty() and sim.n == before + 2 and sim.alive[before] == 1,
		"後で Lua が誤りで止まっても出た召喚物は残る")


func _check_places() -> void:
	var sim := _battle(_skill(null))
	_run(sim, "unit_hp(summon_unit{unit = \"sm_a\", place = \"point\", x = 15.5, y = 15.5}[1])")
	_check(_log.size() == 1 and sim.pos[_log[0]].distance_to(Vector2(15.5, 15.5)) < 3.6, "place = \"point\" はそのマスのそば")
	var foe := _leader(sim, 3)
	_run(sim, "unit_hp(summon_unit{unit = \"sm_a\", place = \"near\", near = %d}[1])" % foe)
	_check(_log.size() == 1 and sim.pos[_log[0]].distance_to(FOE) < 3.6, "place = \"near\" はそのユニットのそば")


func _check_follow_side() -> void:
	var sim := _battle(_skill(null))
	var friend := _leader(sim, 2)
	_run(sim, "unit_hp(summon_unit{unit = \"sm_a\", follow = {unit = %d, radius = 2}, seconds = 3}[1])" % friend)
	var row: Dictionary = sim.summons.rows[-1]
	_check(int(row.leash_to) == friend and is_equal_approx(float(row.leash_radius), 2.0) and int(row.until) == sim.native_tick + 90,
		"follow・seconds を覚える")
	_run(sim, "unit_hp(summon_unit{unit = \"sm_a\", side = \"neutral\"}[1])")
	_check(sim.team[_log[0]] == 2 and sim.summons.cpu_squad(sim.squad_of[_log[0]]), "side = \"neutral\" は team 2")
	_run(sim, "unit_hp(summon_unit{unit = \"sm_a\", squad = \"join\"}[1])")
	_check(sim.squad_of[_log[0]] == sim.squad_of[_leader(sim, 0)], "squad = \"join\" は使い手の部隊に入る")


func _check_problems() -> void:
	var cases := {
		"summon_unit{unit = \"sm_a\", pick = \"random\"}": "知らない欄",
		"summon_unit{unit = \"sm_a\", place = \"target\"}": "place",
		"summon_unit{unit = \"sm_a\", squad = \"join\", side = \"enemy\"}": "join",
		"summon_unit{unit = \"sm_a\", count = 0}": "count",
		"summon_unit{unit = {}}": "unit",
		"summon_unit{unit = \"sm_a\", place = \"point\"}": "x・y",
		"summon_unit{unit = \"sm_a\", level = {percent = 20, fixed = 3}}": "level",
		"summon_unit{unit = \"sm_a\", follow = {unit = 0, radius = {1}}}": "表は書けません",
		"summon_unit(\"sm_a\")": "欄の表",
	}
	for source: String in cases:
		var sim := _battle(_skill(null))
		var before := sim.n
		var result := _run(sim, source)
		_check(String(result.problem).contains(cases[source]) and sim.n == before, "誤り：%s（%s）" % [source, result.problem])
	var unknown := _battle(_skill(null))
	var none := _run(unknown, "unit_hp(#summon_unit{unit = \"無い兵種\"})")
	_check(String(none.problem).is_empty() and _log == [0], "無い兵種は出さずに空の配列を返す")


func _check_rewind_place() -> void:
	var sim := _battle(_skill(null))
	var before := sim.n
	var result := _run(sim, "summon_unit{unit = \"sm_a\"}", "rewind")
	_check(String(result.problem).contains("戻る直前") and sim.n == before, "戻る直前の Lua では召喚できない")


func _check_random() -> void:
	var picks: Array = []
	for i in 2:
		var sim := _battle(_skill(null))
		_run(sim, "unit_hp(summon_unit{unit = pick_random({\"sm_a\", \"sm_b\", \"archer\", \"soldier\"}, 1)}[1])")
		picks.append(_ids(sim))
	_check(picks[0].size() == 1 and picks[0] == picks[1], "pick_random で選んだ兵種は同じ種なら同じ（%s）" % [picks])
