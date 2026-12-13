# 召喚の限度数 ⑨（BATTLE-SUMMON-SKILLS §1.4・§9.1・§12 S2 の 10〜12、段階 S2b）を、画面なしで確かめる。
#   A：技の欄 limits（uses・spawned・alive × skill・caster・squad・side・field、能力から決める上限、2行）。
#   B：summon_count（発動条件の Lua・命中時の Lua）。C：状態の summon_limit・Lua の summon_limit_add。
#   途中保存の summon_counts・summon_limit_adds と、巻き戻しで足し引きが戻らないこと。
#   戦場の作りは tests/check_summon_options.gd を使う。
# 使い方：godot --headless --path . --script res://tests/check_summon_limits.gd
extends "res://tests/check_summon_options.gd"

const SkillHitLua := preload("res://scripts/skill_hit_lua.gd")
const EV_SUMMON_DUE := 9


func _initialize() -> void:
	if _check(ClassDB.class_has_method("BattleNative", "summon_units"), "戦闘コアに summon_units がある"):
		data = Loader.load_all()
		effects = EffectData.effects_v2(data.effects)
		effects["sm_more"] = EffectData.EFFECT_DEFAULTS.merged({"name": "呼び足し", "duration_sec": 20.0, "stack": "add",
			"max_stacks": 4, "summon_limit": [{"add": 2}]}, true)
		_check_fields()
		_check_uses()
		_check_spawned()
		_check_alive_scopes()
		_check_stat_max()
		_check_two_rows()
		_check_lua_ignores()
		_check_count_lua()
		_check_status_add()
		_check_lua_add()
		_check_saved()
	print("召喚の限度数　成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed > 0))


func _limited(limits: Array, count := 1, cap := 24, extra := {}) -> Dictionary:
	return _skill({"limits": limits}.merged(extra), "sm_a", count, cap)


# steps 刻み進め、使い手の EV_SUMMON_DUE（溜めが終わった知らせ）を数える。
func _run_steps(sim: Sim, steps: int) -> int:
	var due := 0
	var caster := _leader(sim, 0)
	for i in steps:
		sim.step()
		var ev: PackedFloat32Array = sim.native.get_events()
		for k in range(0, ev.size(), 5):
			if int(ev[k]) == EV_SUMMON_DUE and int(ev[k + 1]) == caster:
				due += 1
	return due


func _from(sim: Sim, caster: int) -> int:
	return sim.summons.rows.filter(func(row: Dictionary) -> bool: return int(row.source) == caster).size()


# 命中時の Lua を unit を hit_attacker として動かし、要求も適用する。
func _lua(sim: Sim, unit: int, source: String) -> Dictionary:
	var runner := SkillHitLua.new()
	var problem := runner.compile("t", source)
	if not problem.is_empty():
		return {"problem": problem}
	var result := runner.evaluate("t", 0.0, sim.tick, [], unit, -1, sim._hit_lua_read, sim._lua_context("hit", {}, sim.utype[unit]))
	if String(result.problem).is_empty():
		sim._apply_lua_result(result, unit, -1, sim.utype[unit], [])
	return result


func _check_fields() -> void:
	_check(Skill.valid(_limited([{"what": "uses", "by": "caster", "max": 3}, {"what": "alive", "by": "side",
		"max": {"stat": "level", "percent": 10, "add": 1}}])), "limits の正しい例")
	_check(Skill.valid(_limited([{"what": "spawned", "by": "skill", "span": "forever", "max": 20}]))
		and not Skill.valid(_limited([{"what": "alive", "by": "skill", "span": "forever", "max": 2}]))
		and not Skill.valid(_limited([{"what": "uses", "by": "skill", "span": "always", "max": 2}])),
		"forever は uses・spawned と組める（S6b、#1779）。alive と forever・知らない span は誤り")
	_check(not Skill.valid(_limited([{"what": "uses", "by": "team", "max": 3}])) and not Skill.valid(_limited([{"what": "uses", "by": "caster", "max": -1}]))
		and not Skill.valid(_limited([{"what": "uses", "by": "caster", "max": {"stat": "mp"}}]))
		and not Skill.valid(_limited([{"what": "uses", "by": "caster", "max": 1, "per": 2}])), "limits の誤り")
	var nine: Array = []
	for i in 9:
		nine.append({"what": "uses", "by": "caster", "max": 3})
	_check(not Skill.valid(_limited(nine)), "limits は8行まで")
	_check(EffectData.summon_limit_problem([{"add": 2, "what": "alive"}]).is_empty()
		and not EffectData.summon_limit_problem([{"add": 200}]).is_empty() and not EffectData.summon_limit_problem([{"add": 1, "who": 1}]).is_empty(),
		"状態の summon_limit の検査")
	var options := Skill.summon_options(_limited([{"what": "uses", "by": "caster", "max": 3}], 1, 4))
	_check(options.limits == [{"what": "alive", "by": "skill", "max": 4}, {"what": "uses", "by": "caster", "max": 3}],
		"alive_cap は先頭の行「この技で同時に居られる数」として読む")


# uses × caster × 3：4回目は溜め（知らせ）も起きない。
func _check_uses() -> void:
	var sim := _battle(_limited([{"what": "uses", "by": "caster", "max": 3}], 1, 24, {"seconds": 1}))
	var caster := _leader(sim, 0)
	var due := _run_steps(sim, 600)
	_check(due == 3 and _from(sim, caster) == 3 and sim.summons.count(sim, "uses", "caster", caster, "") == 3,
		"uses 3 回で止まり、4回目は溜めない（知らせ %d・行 %d）" % [due, _from(sim, caster)])
	var plain := _battle(_skill({"seconds": 1}, "sm_a", 1, 1))
	_check(_run_steps(plain, 600) > 3, "limits の無い技は回数で止まらない（同時の数だけ）")


# spawned × skill × 5：2体ずつ出る技は 2・2・1 で止まる。
func _check_spawned() -> void:
	var sim := _battle(_limited([{"what": "spawned", "by": "skill", "max": 5}], 2, 6, {"seconds": 1}))
	var caster := _leader(sim, 0)
	_run_steps(sim, 900)
	var key := sim.summon_skill_key(sim.utype[caster])
	_check(_from(sim, caster) == 5 and sim.summons.count(sim, "spawned", "skill", caster, key) == 5
		and sim.summons.count(sim, "uses", "skill", caster, key) == 3, "spawned の残りで出る数を切る（%d）" % _from(sim, caster))


# alive の by：味方の別の部隊・相手の陣営が呼んだ分を、side・squad・field で数える。
func _check_alive_scopes() -> void:
	var cases := [["side", 2, 0], ["side", 3, 1], ["squad", 2, 2], ["field", 4, 0]]
	for row: Array in cases:
		var sim := _battle(_limited([{"what": "alive", "by": row[0], "max": row[1]}], 2, 6))
		_lua(sim, _leader(sim, 2), "summon_unit{unit = \"sm_a\", count = 2, place = \"point\", x = 3.5, y = 15.5}")
		_lua(sim, _leader(sim, 3), "summon_unit{unit = \"sm_a\", count = 2, place = \"point\", x = 20.5, y = 15.5}")
		_run_steps(sim, 120)
		var made := _from(sim, _leader(sim, 0))
		_check(made == row[2], "alive × %s・上限 %d で使い手は %d 体（%d）" % [row[0], row[1], row[2], made])


func _check_stat_max() -> void:
	var sim := _battle(_limited([{"what": "alive", "by": "caster", "max": {"stat": "level", "percent": 10, "add": 1}}]), {"level": 30})
	_run_steps(sim, 300)
	_check(_from(sim, _leader(sim, 0)) == 4, "上限を能力から（Lv30 × 10％ ＋ 1 ＝ 4）（%d）" % _from(sim, _leader(sim, 0)))
	var atk := _battle(_limited([{"what": "alive", "by": "caster", "max": {"stat": "atk", "percent": 100, "add": 2}}]))
	_check(atk.summons.limit_of(atk, _leader(atk, 0), {"what": "alive", "max": {"stat": "atk", "percent": 100, "add": 2}}, "") == 2,
		"上限を攻撃から（攻撃 0 ＋ 2）")


func _check_two_rows() -> void:
	var sim := _battle(_limited([{"what": "alive", "by": "caster", "max": 5}, {"what": "uses", "by": "caster", "max": 2}]))
	_run_steps(sim, 300)
	_check(_from(sim, _leader(sim, 0)) == 2, "2行は両方を満たすときだけ（%d）" % _from(sim, _leader(sim, 0)))


# Lua の summon_unit は A を見ないが、その Lua の技の分として数えに入る。
func _check_lua_ignores() -> void:
	var sim := _battle(_limited([{"what": "alive", "by": "caster", "max": 1}]))
	var caster := _leader(sim, 0)
	var result := _lua(sim, caster, "summon_unit{unit = \"sm_a\", count = 3}")
	var key := sim.summon_skill_key(sim.utype[caster])
	_check(String(result.problem).is_empty() and _from(sim, caster) == 3, "Lua の summon_unit は A の行を見ない")
	_check(sim.summons.count(sim, "spawned", "skill", caster, key) == 3 and sim.summons.count(sim, "uses", "caster", caster, "") == 1,
		"Lua の召喚も数えに入る（その技の分）")
	_check(_run_steps(sim, 120) == 0 and _from(sim, caster) == 3, "数えに入った分で技は使えない")


func _check_count_lua() -> void:
	var sim := _battle(_skill({"limits": []}.merged({}), "sm_a", 1, 6).merged({"cast_lua": "return summon_count{what = \"alive\", by = \"skill\"} < 2"}))
	var caster := _leader(sim, 0)
	_run_steps(sim, 300)
	_check(_from(sim, caster) == 2, "発動条件の Lua で summon_count を読む（%d）" % _from(sim, caster))
	_lua(sim, _leader(sim, 2), "summon_unit{unit = \"sm_a\", count = 2}")
	var read := _lua(sim, caster, """
local a = summon_count{what = "alive", by = "skill"}
local b = summon_count{what = "alive", by = "side"}
local c = summon_count{what = "uses", by = "caster"}
local d = summon_count{what = "spawned", by = "field"}
summon_limit_add(hit_attacker(), 0, {what = "alive"})
if a ~= 2 or b ~= 4 or c ~= 2 or d ~= 4 then unit_hp("数が違う " .. a .. " " .. b .. " " .. c .. " " .. d) end
""")
	_check(String(read.problem).is_empty(), "命中時の Lua の summon_count は A と同じ数（%s）" % read.problem)
	_check(sim.summons.count(sim, "alive", "skill", caster, sim.summon_skill_key(sim.utype[caster])) == 2, "A と同じ数")
	var wrong := _lua(sim, caster, "summon_count{what = \"alive\", by = \"skill\", span = \"forever\"}")
	_check(String(wrong.problem).contains("alive は forever と組めません"), "summon_count の alive と forever は誤り（%s）" % wrong.problem)
	_check(not sim._evaluate_skill_cast_lua(sim.utype[caster], sim.native_tick, 1.0, 1.0, null, null),
		"使い手の番号が来ない（古い戦闘ライブラリ）ときは欄 summon の技を使わない")


# C：状態 sm_more（add 2）を重ね数 2 でかけると +4、切れると戻る。
func _check_status_add() -> void:
	var sim := _battle(_limited([{"what": "alive", "by": "caster", "max": 1}]))
	var caster := _leader(sim, 0)
	var row := {"what": "alive", "max": 1}
	sim.native.apply_effect(caster, sim.effect_ids.find("sm_more"), 2)
	_check(sim.summons.limit_of(sim, caster, row, "") == 5, "状態の summon_limit で上限が +4")
	_run_steps(sim, 450)
	_check(_from(sim, caster) == 5, "上がった上限まで出る（%d）" % _from(sim, caster))
	_run_steps(sim, 200)
	_check(sim.summons.limit_of(sim, caster, row, "") == 1, "状態が切れると戻る")
	var other := sim.summons.limit_of(sim, caster, {"what": "uses", "max": 1}, "")
	sim.native.apply_effect(caster, sim.effect_ids.find("sm_more"), 1)
	_check(other == 1 and sim.summons.limit_of(sim, caster, {"what": "uses", "max": 1}, "") == 3, "what の無い行はどの数えにも足す")


func _check_lua_add() -> void:
	var sim := _battle(_limited([{"what": "alive", "by": "caster", "max": 2}]))
	var caster := _leader(sim, 0)
	var row := {"what": "alive", "max": 2}
	_lua(sim, caster, "summon_limit_add(hit_attacker(), -1)")
	_check(sim.summons.limit_of(sim, caster, row, "") == 1, "summon_limit_add(u, -1) で下がる")
	_lua(sim, caster, "summon_limit_add(hit_attacker(), -5, {what = \"alive\"})")
	_check(sim.summons.limit_of(sim, caster, row, "") == 0, "0 未満にはならない")
	_lua(sim, caster, "summon_limit_add(hit_attacker(), 3, {what = \"uses\"})")
	_check(sim.summons.limit_of(sim, caster, row, "") == 0 and sim.summons.limit_of(sim, caster, {"what": "uses", "max": 0}, "") == 2,
		"what を絞った足し引きはその数えだけ（alive は -6、uses は -1 ＋ 3）")
	var bad := _lua(sim, caster, "summon_limit_add(hit_attacker(), 100)")
	_check(String(bad.problem).contains("-99〜99"), "n は -99〜99")
	# 巻き戻しでは戻らない。
	var rewind := _battle(_limited([{"what": "alive", "by": "caster", "max": 2}]))
	rewind._start_rewind()
	rewind.step()
	var holder := _leader(rewind, 2)
	_check(rewind.request_rewind_save(holder), "巻き戻しの保存を頼む")
	rewind.step()
	_lua(rewind, _leader(rewind, 0), "summon_limit_add(hit_attacker(), 4)")
	rewind.native.adjust_unit_hp(holder, -1e7)
	var guard := 0
	while rewind._rewound_ticks == 0 and guard < 30:
		rewind.step()
		guard += 1
	_check(rewind._rewound_ticks > 0 and rewind.summons.limit_of(rewind, _leader(rewind, 0), row, "") == 6,
		"巻き戻しで Lua の足し引きは戻らない")


func _check_saved() -> void:
	var skill := _limited([{"what": "uses", "by": "caster", "max": 3}], 1, 24, {"seconds": 1})
	var sim := _battle(skill)
	_check(sim.prepare_checkpoint(), "途中保存を準備する")
	_run_steps(sim, 70)
	_lua(sim, _leader(sim, 0), "summon_limit_add(hit_attacker(), -1, {what = \"alive\", skill = \"x\"})")
	var bytes := sim.capture_checkpoint()
	var payload := _payload(bytes)
	_check(payload.has("summon_counts") and payload.summon_limit_adds == [[_leader(sim, 0), -1, "alive", "x"]], "数えと足し引きを保存する")
	var loaded := _battle(skill)
	_check(loaded.prepare_checkpoint() and loaded.restore_checkpoint(bytes), "読み込む " + loaded.checkpoint_problem)
	_check(loaded.summons.counts == sim.summons.counts and loaded.summons.limit_adds == sim.summons.limit_adds, "数えと足し引きが戻る")
	var a := _run_steps(sim, 600)
	var b := _run_steps(loaded, 600)
	_check(a == b and _from(loaded, _leader(loaded, 0)) == 3, "読み込んだ戦闘も残りの回数で止まる（%d・%d）" % [a, b])
	for broken: Variant in [[["uses", "team", 0, 1]], [["uses", "caster", 9999, 1]], [["uses", "skill", [0], 1]], [["alive", "field", 0, 1]]]:
		var changed := payload.duplicate(true)
		changed.summon_counts = broken
		var bad := _battle(skill)
		_check(bad.prepare_checkpoint() and not bad.restore_checkpoint(_resign(bad, changed)), "誤った数えは読まない %s" % [broken])
	var adds := payload.duplicate(true)
	adds.summon_limit_adds = [[0, 500, "", ""]]
	var bad2 := _battle(skill)
	_check(bad2.prepare_checkpoint() and not bad2.restore_checkpoint(_resign(bad2, adds)), "範囲外の足し引きは読まない")
