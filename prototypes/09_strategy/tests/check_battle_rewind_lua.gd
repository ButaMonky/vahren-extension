# 戦闘の巻き戻し 段階②（#1427、docs/codex/tasks/BATTLE-REWIND.md §4.2・§4.3・§6 ②）を、画面なしで確かめる。
#   命中時の Lua と補助の技のかけたときの Lua の battle_rewind(seconds)・battle_rewind_ready()・battle_rewind_left()、
#   呼べない場所（発動条件・周期・Luaで選ぶ）、誤った値、§4.3 の「時間を戻すキャラ」の技データ、作者向けの一覧。
# 使い方：godot --headless --path . --script res://tests/check_battle_rewind_lua.gd
extends SceneTree

const Loader := preload("res://scripts/data_loader.gd")
const Map := preload("res://scripts/battle_map.gd")
const Sim := preload("res://scripts/battle_sim.gd")
const Growth := preload("res://scripts/growth.gd")
const Skill := preload("res://scripts/combat_skill.gd")
const EffectData := preload("res://scripts/effect_data.gd")
const HitLua := preload("res://scripts/skill_hit_lua.gd")
const CastLua := preload("res://scripts/skill_cast_lua.gd")
const PeriodLua := preload("res://scripts/effect_period_lua.gd")
const PickLua := preload("res://scripts/target_pick_lua.gd")
const Reference := preload("res://scripts/strategy/lua_author_reference.gd")
const NO_LEVEL := {"exp": 100000000, "exp_mul": 1.0, "level_max": 7}
const LATE := "if battle_tick() >= 150 then battle_rewind(2) end"
# §4.3 の例（target は今の combat_skill.gd に合わせて「自分だけ」＝近い順に1人）。試験の作品データとしてそのまま読む。
const EXAMPLE_JSON := """{
  "battle_skills": {
    "time_rewind": {
      "name": "時の巻き戻し",
      "kind": "ally_buff",
      "reach": 1,
      "target": {"base": "self", "shape": "circle", "pick": "nearest", "count": 1},
      "cooldown": 40,
      "cast_lua": "return caster_hp() / caster_max_hp() < 0.3",
      "on_hit_lua": "if battle_rewind_ready() >= 5 then battle_rewind(5) end"
    }
  }
}"""
const TEST_EFFECTS := {
	"t_short": {"name": "短い印", "color": "#99ccff", "stack": "refresh", "max_stacks": 1, "duration_sec": 1, "def_add": 0.5},
	"t_pulse": {"name": "時の脈", "color": "#cccccc", "stack": "refresh", "max_stacks": 1, "duration_sec": 5,
		"period_sec": 1, "hp_per_period": -1.0, "period_lua": "battle_rewind(1)\nreturn 0"},
}


# 巻き戻しの要求の数を数えるための差し替え（同じ刻みに何回要求が来たか）。
class CountingSim extends "res://scripts/battle_sim.gd":
	var rewind_requests := 0

	func request_rewind(seconds: int, source_unit := -1) -> bool:
		rewind_requests += 1
		return super(seconds, source_unit)


var passed := 0
var failed := 0
var data := {}
var effects := {}


func _initialize() -> void:
	if _check(ClassDB.class_has_method("BattleNative", "capture_checkpoint") and ClassDB.class_exists("LuaAPI"),
			"戦闘コアに途中保存と Lua がある"):
		data = Loader.load_all()
		effects = EffectData.effects_v2(data.effects)
		effects.merge(TEST_EFFECTS.duplicate(true), true)
		_hit_rewind()
		_buff_rewind_once()
		_read_values()
		_forbidden_places()
		_bad_values()
		_example_skill()
		_reference()
	print("巻き戻しの Lua　成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed > 0))


func _check(ok: bool, message: String) -> bool:
	if ok:
		passed += 1
	else:
		failed += 1
		print("失敗：", message)
	return ok


func _types(extra := {}) -> Dictionary:
	var units: Dictionary = data.units.duplicate(true)
	units["rw_dummy"] = data.units.soldier.merged({"name": "的", "hp": 100000, "atk": 0, "speed": 0.0}, true)
	units["rw_archer"] = data.units.archer.merged({"name": "時の弓", "hp": 1000, "speed": 0.0,
		"homing_shot": {"speed": 3.0, "distance": 8.0}}, true)
	units.merge(extra, true)
	return units


# 部隊の並び [兵種, 陣営, x, y, 隊長の技（無ければ {}）]。自動の作戦は止め、全員その場に留まる。
func _battle(rows: Array, units: Dictionary, rewind_rules := {}, sim: Sim = null) -> Sim:
	var map := Map.new()
	map.setup(Map.blank_dict(28, 24), data.terrains, data.rules, data.objects)
	var squads: Array = []
	var owners: Array = []
	for i in rows.size():
		var row: Array = rows[i]
		var squad := {"team": row[1], "leader": row[0], "x": row[2], "y": row[3], "facing": [1, 0], "hold": true, "troops": []}
		if row.size() > 4 and not (row[4] as Dictionary).is_empty():
			squad["leader_skill"] = row[4]
		squads.append(squad)
		owners.append("rw_person_%d" % i)
	var stage := {"_owners": owners, "_attack_team": 0, "squads": squads, "_growth_rules": Growth.rules_with(NO_LEVEL)}
	var rules: Dictionary = data.rules.duplicate(true)
	rules["time_limit_sec"] = 300
	if not rewind_rules.is_empty():
		rules["battle_rewind"] = rewind_rules
	if sim == null:
		sim = Sim.new()
	sim.setup(map, stage, units, rules, 43, [], effects, data.move_types)
	sim.set_auto(0, false)
	sim.set_auto(1, false)
	return sim


func _leader(sim: Sim, slot: int) -> int:
	return sim.squad_leader[sim.stage_squad_ids[slot]]


# 弓（0）が的（1）を撃つ戦場。弓の命中時の Lua を差し替える。
func _archer_battle(lua: String, rewind_rules := {}, sim: Sim = null) -> Sim:
	var units := _types({"rw_archer": _types().rw_archer.merged({"on_hit_lua": lua}, true)})
	return _battle([["rw_archer", 0, 5.5, 5.5], ["rw_dummy", 1, 8.5, 5.5]], units, rewind_rules, sim)


# 1 刻み進め、その刻みの巻き戻しの知らせを返す。
func _step_notes(sim: Sim) -> Array:
	sim.view_events.clear()
	sim.step()
	return sim.view_events.filter(func(ev: Dictionary) -> bool: return ev.type == "rewind")


# ②1：命中時の Lua の battle_rewind(2) で、その刻みの最後に2秒戻る。何度当たっても回数と待ち時間で止まる。
func _hit_rewind() -> void:
	var sim := _archer_battle(LATE)
	if not _check(sim._rewind != null and not sim._skill_hit_programs.is_empty(),
			"命中時の Lua に battle_rewind( がある戦闘は記録を作る（rules に battle_rewind が無くても）"):
		return
	var archer := _leader(sim, 0)
	var notes: Array = []
	var before := -1
	while notes.is_empty() and sim.tick < 600 and sim.winner == -1:
		before = sim.native_tick
		notes = _step_notes(sim)
	var back := before + 1 - sim.native_tick
	_check(notes.size() == 1 and notes[0].seconds == 2 and notes[0].source == archer and sim._rewind.used == 1,
		"命中の刻みの最後に1回戻り、知らせに秒数と当てたユニット（%s）" % [notes])
	_check(sim.tick >= 150 and back >= 60 and back < 90 and sim._rewound_ticks == back,
		"2秒以上・3秒未満だけ戻り、物語の時計は戻らない（戻した刻み %d、物語 %d）" % [back, sim.tick])
	var total := 1
	for i in 1200:
		total += _step_notes(sim).size()
	_check(total == 3 and sim._rewind.used == 3 and sim.rewind_left() == 0,
		"当たるたびに要求しても、1戦闘3回で止まる（%d 回）" % total)


# ②1・2：補助の技のかけたときの Lua からも戻る。5人にかかっても戻るのは1回だけ。
func _buff_rewind_once() -> void:
	var skill := {"name": "時の歌", "kind": "ally_buff", "reach": 4, "cooldown": 2, "status": "t_short",
		"target": {"shape": "circle"}, "on_hit_lua": LATE}
	_check(Skill.valid(skill, effects), "試験の補助の技が正しい")
	var sim := CountingSim.new()
	_battle([["rw_dummy", 0, 5.5, 5.5, skill], ["rw_dummy", 0, 6.5, 5.5], ["rw_dummy", 0, 5.5, 6.5],
		["rw_dummy", 0, 4.5, 5.5], ["rw_dummy", 0, 5.5, 4.5], ["rw_dummy", 1, 20.5, 20.5]], _types(), {}, sim)
	if not _check(sim._rewind != null, "かけたときの Lua に battle_rewind( がある戦闘も記録を作る"):
		return
	var notes: Array = []
	var before := -1
	while notes.is_empty() and sim.tick < 600 and sim.winner == -1:
		before = sim.native_tick
		sim.rewind_requests = 0
		notes = _step_notes(sim)
	var back := before + 1 - sim.native_tick
	_check(notes.size() == 1 and sim.rewind_requests == 5 and sim._rewind.used == 1 and back >= 60 and back < 90,
		"5人にかかって5回要求しても、戻るのは1回だけ（要求 %d、知らせ %d、戻した刻み %d）"
			% [sim.rewind_requests, notes.size(), back])
	_check(notes.size() == 1 and notes[0].source == _leader(sim, 0), "知らせの source は技を使った人")


# ②3：battle_rewind_ready()・battle_rewind_left() は §4.1 の関数と同じ値。
func _read_values() -> void:
	var sim := _archer_battle("if false then battle_rewind(1) end")
	var hit := HitLua.new()
	_check(hit.compile("read", "exp_add(0, battle_rewind_ready())\nexp_add(0, battle_rewind_left())").is_empty(),
		"読む関数を使った本文を組み立てられる")
	var archer := _leader(sim, 0)
	var target := _leader(sim, 1)
	var same := func() -> bool:
		var result := hit.evaluate("read", 0.0, sim.tick, [], archer, target, sim._hit_lua_read)
		var rows: Array = result.get("exp", [])
		return String(result.problem).is_empty() and rows.size() == 2 \
			and int(rows[0][2]) == sim.rewind_available_seconds() and int(rows[1][2]) == sim.rewind_left()
	var labels := []
	if not same.call():
		labels.append("開始時")
	for i in 200:
		sim.step()
	if not same.call() or sim.rewind_available_seconds() <= 0:
		labels.append("6秒後（%d）" % sim.rewind_available_seconds())
	sim.request_rewind(2)
	sim.step()
	if not same.call() or sim.rewind_available_seconds() != 0 or sim.rewind_left() != 2:
		labels.append("戻した直後（待ち中・残り2）")
	_check(labels.is_empty(), "ready・left が戦闘側の値と同じ %s" % [labels])
	var none := hit.evaluate("read", 0.0, 0, [], 0, 1)
	_check(none.get("exp", []).size() == 2 and int(none.exp[0][2]) == 0 and int(none.exp[1][2]) == 0,
		"戦闘につながっていないとき（エディターの下見）は 0")


# ②4：発動条件・周期・Luaで選ぶでは battle_rewind が無い（Lua のエラー）。戦闘は止まらず、警告は本文ごとに1回。
func _forbidden_places() -> void:
	var cast := CastLua.new()
	cast.compile("c", "battle_rewind(1)\nreturn true")
	var cast_result := cast.evaluate("c", 3, 10.0, 10.0, null, null)
	var period := PeriodLua.new()
	period.compile(0, "battle_rewind(1)\nreturn 0")
	var period_result := period.evaluate(0, 10.0, 10.0, 1, 3)
	var pick := PickLua.new()
	pick.compile("p", "battle_rewind(1)\nreturn {}")
	var pick_result := pick.evaluate("p", 0, 1, [])
	for row: Array in [["発動条件", cast_result], ["周期", period_result], ["Luaで選ぶ", pick_result]]:
		var problem := String(row[1].get("problem", ""))
		_check(problem.contains("battle_rewind"), "%sの Lua では battle_rewind が無いエラー（%s）" % [row[0], problem.left(120)])
	for fn: String in ["battle_rewind_ready", "battle_rewind_left"]:
		cast.compile(fn, "return %s() > 0" % fn)
		_check(String(cast.evaluate(fn, 3, 10.0, 10.0, null, null).problem).contains(fn), "発動条件では %s も無い" % fn)
	# 戦闘の中：発動条件の Lua・Luaで選ぶ・周期の Lua に書いても、戦闘は進み、警告の記録は1つずつ。
	var buff := {"name": "迷う歌", "kind": "ally_buff", "reach": 4, "cooldown": 1, "status": "t_short",
		"target": {"shape": "circle", "pick": "lua", "pick_lua": "battle_rewind(1)\nreturn {}"}}
	var units := _types({"rw_archer": _types().rw_archer.merged({"cast_lua": "battle_rewind(1)\nreturn true"}, true)})
	var sim := _battle([["rw_archer", 0, 5.5, 5.5], ["rw_dummy", 1, 8.5, 5.5], ["rw_dummy", 0, 4.5, 5.5, buff]], units)
	var pulse: int = sim.effect_ids.find("t_pulse")
	sim.native.apply_effect(_leader(sim, 1), pulse, 1)
	for i in 120:
		sim.step()
	_check(sim.native_tick == 120 and sim.winner == -1 and sim._rewind == null and sim._rewound_ticks == 0,
		"戦闘は止まらず、巻き戻しも起きない")
	_check(sim._cast_lua_runtime_issues.size() == 1 and sim._target_pick_problems.size() == 1
		and sim._period_lua_issues.has(pulse) and sim._period_lua_issues.size() == 1,
		"発動条件・Luaで選ぶ・周期の誤りは本文ごとに1回だけ記録して警告")


# ②5：battle_rewind("abc")・battle_rewind(0) はエラーで戻らない。小数は切り捨て、2つ目以降は無視。
func _bad_values() -> void:
	var hit := HitLua.new()
	var cases := {"abc": 'battle_rewind("abc")', "zero": "battle_rewind(0)", "minus": "battle_rewind(-2)",
		"nan": "battle_rewind(0/0)", "none": "battle_rewind()"}
	for key: String in cases:
		hit.compile(key, cases[key])
		var result := hit.evaluate(key, 0.0, 0, [])
		_check(not String(result.problem).is_empty() and not result.has("rewind"), "%s は Lua のエラーで、要求は出ない" % cases[key])
	hit.compile("half", "battle_rewind(2.7)\nbattle_rewind(4)")
	var half := hit.evaluate("half", 0.0, 0, [])
	_check(String(half.problem).is_empty() and half.get("rewind", {}) == {"seconds": 2}, "小数は切り捨て、1回の実行で最初の1つだけ")
	hit.compile("plain", "local x = 1")
	_check(not hit.evaluate("plain", 0.0, 0, []).has("rewind"), "使わない本文の戻り値には rewind の欄が無い（今までと同じ形）")
	# 戦闘の中：誤った値は戻らず、警告の記録は1回だけで戦闘は続く。
	var sim := _archer_battle('battle_rewind("abc")')
	for i in 300:
		sim.step()
	_check(sim._rewind != null and sim._rewind.used == 0 and sim._rewound_ticks == 0 and sim.native_tick == 300
		and sim._skill_hit_problems.size() == 1, "誤った値の Lua では戻らず、戦闘は続く")


# ②6：§4.3 の例の技データで、体力が3割を切ったときに5秒戻る。
func _example_skill() -> void:
	var doc: Variant = JSON.parse_string(EXAMPLE_JSON)
	var skill: Dictionary = doc.battle_skills.time_rewind
	if not _check(Skill.valid(skill, effects), "§4.3 の例の技データが正しい"):
		return
	var units := _types({"rw_caster": data.units.soldier.merged({"name": "時の番人", "hp": 1000, "atk": 0, "speed": 0.0}, true),
		"rw_archer": _types().rw_archer.merged({"atk": 40, "cooldown": 0.5}, true)})
	var sim := _battle([["rw_caster", 0, 5.5, 5.5, skill], ["rw_archer", 1, 8.5, 5.5]], units)
	if not _check(sim._rewind != null, "例の技を持つ戦闘は記録を作る"):
		return
	var caster := _leader(sim, 0)
	var notes: Array = []
	var hp_before := 0.0
	while notes.is_empty() and sim.alive[caster] == 1 and sim.tick < 3000:
		hp_before = sim.hp[caster]
		notes = _step_notes(sim)
	var max_hp: float = sim.native.get_max_hp()[caster]
	_check(notes.size() == 1 and notes[0].seconds == 5 and notes[0].source == caster,
		"体力が減ると技が出て5秒戻る（%s、物語 %d）" % [notes, sim.tick])
	_check(hp_before < max_hp * 0.3 and sim.hp[caster] > hp_before and sim.alive[caster] == 1,
		"戻した後は5秒前の体力に戻る（前 %.0f → 後 %.0f／最大 %.0f）" % [hp_before, sim.hp[caster], max_hp])


# ②7：作者向けの一覧に3つの関数が命中時の場所で載り、例がそのまま組み立てられる。
func _reference() -> void:
	var hit := HitLua.new()
	for fn: String in ["battle_rewind(", "battle_rewind_ready(", "battle_rewind_left("]:
		var found := false
		for entry: Array in Reference.EXAMPLES:
			if entry[0] == "hit" and String(entry[1]).begins_with(fn):
				found = hit.compile(fn, entry[3]).is_empty()
		_check(found, "一覧の命中時に %s) が載り、例を組み立てられる" % fn)
	var cast_note := false
	for entry: Array in Reference.EXAMPLES:
		if entry[0] == "cast" and String(entry[1]) == "battle_tick()" and String(entry[2]).contains("戻ります"):
			cast_note = true
	_check(cast_note, "発動条件の battle_tick() は巻き戻しで戻ると一覧に書いてある")
