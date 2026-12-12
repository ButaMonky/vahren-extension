# 戦闘の巻き戻しの Lua（#1447、docs/codex/tasks/BATTLE-REWIND.md §4.2・§4.3・§6 ②）を、画面なしで確かめる。
#   命中時の Lua と補助の技のかけたときの Lua の rewind_save()・rewind_saved()、呼べない場所（発動条件・周期・Luaで選ぶ）、
#   やめた battle_rewind(seconds) が無いこと、§4.3 の「時間を戻すキャラ」の技データ、作者向けの一覧。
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
# §4.3 の例（技を使ったときに保存し、倒れたら1回だけ戻る）。試験の作品データとしてそのまま読む。
const EXAMPLE_JSON := """{
  "battle_skills": {
    "time_rewind": {
      "name": "時の巻き戻し",
      "kind": "ally_buff",
      "reach": 1,
      "target": {"base": "self", "shape": "circle", "pick": "nearest", "count": 1},
      "cooldown": 40,
      "on_hit_lua": "if not rewind_saved() then rewind_save() end"
    }
  }
}"""
const TEST_EFFECTS := {
	"t_short": {"name": "短い印", "color": "#99ccff", "stack": "refresh", "max_stacks": 1, "duration_sec": 1, "def_add": 0.5},
	"t_pulse": {"name": "時の脈", "color": "#cccccc", "stack": "refresh", "max_stacks": 1, "duration_sec": 5,
		"period_sec": 1, "hp_per_period": -1.0, "period_lua": "rewind_save()\nreturn 0"},
}


# 保存の要求の数を数えるための差し替え（同じ刻みに何回要求が来たか）。
class CountingSim extends "res://scripts/battle_sim.gd":
	var save_requests := 0

	func request_rewind_save(unit: int) -> bool:
		save_requests += 1
		return super(unit)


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
		_hit_save()
		_buff_save_once()
		_read_values()
		_forbidden_places()
		_failed_lua()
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


# 命中時の Lua の rewind_save()：使い手は当てた人（hit_attacker）。使い手が倒れたら1回だけ保存の時へ戻る。
func _hit_save() -> void:
	var units := _types({"rw_archer": _types().rw_archer.merged({"hp": 300, "on_hit_lua": "rewind_save()"}, true),
		"rw_killer": _types().rw_archer.merged({"name": "狙い手", "atk": 30, "cooldown": 0.5, "range": 6}, true)})
	# 味方の見張り（3）を遠くに置く（弓が倒れても勝敗が決まらないように。勝敗が決まった刻みでは戻らない）。
	var sim := _battle([["rw_archer", 0, 5.5, 5.5], ["rw_dummy", 1, 8.5, 5.5], ["rw_killer", 1, 9.5, 5.5],
		["rw_dummy", 0, 2.5, 20.5]], units)
	if not _check(sim._rewind != null and not sim._skill_hit_programs.is_empty(),
			"命中時の Lua に rewind_save( がある戦闘は保存の係を作る（rules に battle_rewind が無くても）"):
		return
	var archer := _leader(sim, 0)
	while not sim._rewind.saves.has(archer) and sim.native_tick < 600 and sim.winner == -1:
		sim.step()
	_check(sim._rewind.saves.has(archer) and sim._rewind.saves.size() == 1, "当てた人（弓）の保存ができる（刻み %d）" % sim.native_tick)
	var notes: Array = []
	var saved_tick := -1
	while notes.is_empty() and sim.tick < 3000 and sim.winner == -1:
		if sim._rewind.saves.has(archer):
			saved_tick = int(sim._rewind.saves[archer].native_tick)
		notes = _step_notes(sim)
	_check(notes.size() == 1 and notes[0].source == archer and sim.native_tick == saved_tick and sim.alive[archer] == 1,
		"当たるたびに上書きし、倒れたら最後の保存の時へ戻る（%s、刻み %d／保存 %d）" % [notes, sim.native_tick, saved_tick])
	var total := 1
	for i in 1500:
		total += _step_notes(sim).size()
	_check(total == 1 and sim.alive[archer] == 0 and not sim.rewind_saved(archer),
		"戻った人はもう保存できず、二度目に倒れても戻らない（%d 回）" % total)


# 補助の技のかけたときの Lua からも保存する。5人にかかって5回呼ばれても、写すのは1回だけ。
func _buff_save_once() -> void:
	var skill := {"name": "時の歌", "kind": "ally_buff", "reach": 4, "cooldown": 2, "status": "t_short",
		"target": {"shape": "circle"}, "on_hit_lua": "rewind_save()"}
	_check(Skill.valid(skill, effects), "試験の補助の技が正しい")
	var sim := CountingSim.new()
	_battle([["rw_dummy", 0, 5.5, 5.5, skill], ["rw_dummy", 0, 6.5, 5.5], ["rw_dummy", 0, 5.5, 6.5],
		["rw_dummy", 0, 4.5, 5.5], ["rw_dummy", 0, 5.5, 4.5], ["rw_dummy", 1, 20.5, 20.5]], _types(), {}, sim)
	if not _check(sim._rewind != null, "かけたときの Lua に rewind_save( がある戦闘も保存の係を作る"):
		return
	var caster := _leader(sim, 0)
	while sim.save_requests == 0 and sim.tick < 600 and sim.winner == -1:
		sim.step()
	_check(sim.save_requests == 5 and sim.rewind_capture_calls == 1 and sim._rewind.saves.keys() == [caster],
		"5人にかかって5回要求しても、保存は技を使った人の1件だけ（要求 %d、写した回数 %d、%s）"
			% [sim.save_requests, sim.rewind_capture_calls, sim._rewind.saves.keys()])


# rewind_save() の戻り値と rewind_saved() の値。戦闘につながっていないとき（エディターの下見）は false。
func _read_values() -> void:
	var sim := _archer_battle("if false then rewind_save() end")
	var hit := HitLua.new()
	var source := "local a = rewind_saved()\nlocal b = rewind_save()\nlocal c = rewind_saved()\n" \
		+ "exp_add(0, a and 1 or 0)\nexp_add(0, b and 1 or 0)\nexp_add(0, c and 1 or 0)"
	_check(hit.compile("read", source).is_empty(), "rewind_save・rewind_saved を使った本文を組み立てられる")
	var archer := _leader(sim, 0)
	var target := _leader(sim, 1)
	var first := hit.evaluate("read", 0.0, sim.tick, [], archer, target, sim._hit_lua_read)
	_check(_values(first) == [0, 1, 1] and first.get("rewind") == {"save": true},
		"保存の前は false、保存できたら true、その後の rewind_saved() は true（%s）" % [_values(first)])
	sim.request_rewind_save(archer)
	sim.step()
	var later := hit.evaluate("read", 0.0, sim.tick, [], archer, target, sim._hit_lua_read)
	_check(_values(later) == [1, 1, 1], "保存を持っていれば rewind_saved() は true（%s）" % [_values(later)])
	sim._rewind.used[archer] = true
	var spent := hit.evaluate("read", 0.0, sim.tick, [], archer, target, sim._hit_lua_read)
	_check(_values(spent)[1] == 0 and not spent.has("rewind"), "もう戻った人の rewind_save() は false で、要求は出ない")
	var none := hit.evaluate("read", 0.0, 0, [], 0, 1)
	_check(_values(none) == [0, 0, 0] and not none.has("rewind"), "戦闘につながっていないとき（エディターの下見）は false")
	hit.compile("plain", "local x = 1")
	_check(not hit.evaluate("plain", 0.0, 0, []).has("rewind"), "使わない本文の戻り値には rewind の欄が無い（今までと同じ形）")


# exp_add の要求の値を並べる（試験で Lua の真偽を 0・1 で受け取るため）。
func _values(result: Dictionary) -> Array:
	var rows: Array = result.get("exp", [])
	return rows.map(func(row: Array) -> int: return int(row[2]))


# 発動条件・周期・Luaで選ぶでは rewind_save が無い（Lua のエラー）。やめた battle_rewind は命中時にも無い。戦闘は止まらない。
func _forbidden_places() -> void:
	var cast := CastLua.new()
	cast.compile("c", "rewind_save()\nreturn true")
	var cast_result := cast.evaluate("c", 3, 10.0, 10.0, null, null)
	var period := PeriodLua.new()
	period.compile(0, "rewind_save()\nreturn 0")
	var period_result := period.evaluate(0, 10.0, 10.0, 1, 3)
	var pick := PickLua.new()
	pick.compile("p", "rewind_save()\nreturn {}")
	var pick_result := pick.evaluate("p", 0, 1, [])
	for row: Array in [["発動条件", cast_result], ["周期", period_result], ["Luaで選ぶ", pick_result]]:
		var problem := String(row[1].get("problem", ""))
		_check(problem.contains("rewind_save"), "%sの Lua では rewind_save が無いエラー（%s）" % [row[0], problem.left(120)])
	cast.compile("saved", "return rewind_saved()")
	_check(String(cast.evaluate("saved", 3, 10.0, 10.0, null, null).problem).contains("rewind_saved"), "発動条件では rewind_saved も無い")
	var hit := HitLua.new()
	for fn: String in ["battle_rewind(2)", "return battle_rewind_ready()", "return battle_rewind_left()"]:
		hit.compile(fn, fn)
		var result := hit.evaluate(fn, 0.0, 0, [])
		_check(String(result.problem).contains("battle_rewind") and not result.has("rewind"), "やめた関数は無い：%s" % fn)
	# 戦闘の中：発動条件の Lua・Luaで選ぶ・周期の Lua に書いても、戦闘は進み、警告の記録は1つずつ。
	var buff := {"name": "迷う歌", "kind": "ally_buff", "reach": 4, "cooldown": 1, "status": "t_short",
		"target": {"shape": "circle", "pick": "lua", "pick_lua": "rewind_save()\nreturn {}"}}
	var units := _types({"rw_archer": _types().rw_archer.merged({"cast_lua": "rewind_save()\nreturn true"}, true)})
	var sim := _battle([["rw_archer", 0, 5.5, 5.5], ["rw_dummy", 1, 8.5, 5.5], ["rw_dummy", 0, 4.5, 5.5, buff]], units)
	var pulse: int = sim.effect_ids.find("t_pulse")
	sim.native.apply_effect(_leader(sim, 1), pulse, 1)
	for i in 120:
		sim.step()
	_check(sim.native_tick == 120 and sim.winner == -1 and sim._rewind == null and sim._rewound_ticks == 0,
		"戦闘は止まらず、保存の係も作らない")
	_check(sim._cast_lua_runtime_issues.size() == 1 and sim._target_pick_problems.size() == 1
		and sim._period_lua_issues.has(pulse) and sim._period_lua_issues.size() == 1,
		"発動条件・Luaで選ぶ・周期の誤りは本文ごとに1回だけ記録して警告")


# rewind_save() の後に Lua がエラーで止まったら、保存の要求は出ない。戦闘は続く。
func _failed_lua() -> void:
	var hit := HitLua.new()
	hit.compile("boom", "rewind_save()\nerror(\"止まる\")")
	var sim := _archer_battle("rewind_save()\nerror(\"止まる\")")
	var result := hit.evaluate("boom", 0.0, 0, [], _leader(sim, 0), _leader(sim, 1), sim._hit_lua_read)
	_check(not String(result.problem).is_empty() and not result.has("rewind"), "エラーで止まった Lua の保存は要求にならない")
	for i in 300:
		sim.step()
	_check(sim._rewind != null and sim._rewind.saves.is_empty() and sim.rewind_capture_calls == 0 and sim.native_tick == 300
		and sim._skill_hit_problems.size() == 1, "戦闘の中でも保存せず、警告は1回だけで戦闘は続く")


# §4.3 の例の技データ：技を使った時に保存し、倒れたら1回だけその時へ戻る。
func _example_skill() -> void:
	var doc: Variant = JSON.parse_string(EXAMPLE_JSON)
	var skill: Dictionary = doc.battle_skills.time_rewind
	if not _check(Skill.valid(skill, effects), "§4.3 の例の技データが正しい"):
		return
	var units := _types({"rw_caster": data.units.soldier.merged({"name": "時の番人", "hp": 1000, "atk": 0, "speed": 0.0}, true),
		"rw_archer": _types().rw_archer.merged({"atk": 40, "cooldown": 0.5}, true)})
	var sim := _battle([["rw_caster", 0, 5.5, 5.5, skill], ["rw_archer", 1, 8.5, 5.5], ["rw_dummy", 0, 2.5, 20.5]], units)
	if not _check(sim._rewind != null, "例の技を持つ戦闘は保存の係を作る"):
		return
	var caster := _leader(sim, 0)
	while not sim._rewind.saves.has(caster) and sim.tick < 600 and sim.winner == -1:
		sim.step()
	if not _check(sim._rewind.saves.has(caster), "技を使うと保存する（物語 %d）" % sim.tick):
		return
	var saved: Dictionary = sim._rewind.saves[caster]
	var saved_hp: float = sim.native.get_hp()[caster] if sim.native_tick == int(saved.native_tick) else -1.0
	var notes: Array = []
	while notes.is_empty() and sim.tick < 3000 and sim.winner == -1:
		notes = _step_notes(sim)
	_check(notes.size() == 1 and notes[0].source == caster and sim.native_tick == int(saved.native_tick),
		"倒れたら保存の時へ戻る（%s、物語 %d）" % [notes, sim.tick])
	_check(sim.alive[caster] == 1 and sim.hp[caster] == saved_hp, "保存の時の体力で生き返る（%.0f）" % sim.hp[caster])


# 作者向けの一覧に2つの関数が命中時の場所で載り、例がそのまま組み立てられる。やめた関数は載っていない。
func _reference() -> void:
	var hit := HitLua.new()
	for fn: String in ["rewind_save(", "rewind_saved("]:
		var found := false
		for entry: Array in Reference.EXAMPLES:
			if entry[0] == "hit" and String(entry[1]).begins_with(fn):
				found = hit.compile(fn, entry[3]).is_empty()
		_check(found, "一覧の命中時に %s) が載り、例を組み立てられる" % fn)
	var retired := false
	for entry: Array in Reference.EXAMPLES:
		if String(entry[1]).begins_with("battle_rewind"):
			retired = true
	_check(not retired, "やめた battle_rewind の関数は一覧に無い")
	var cast_note := false
	for entry: Array in Reference.EXAMPLES:
		if entry[0] == "cast" and String(entry[1]) == "battle_tick()" and String(entry[2]).contains("戻ります"):
			cast_note = true
	_check(cast_note, "発動条件の battle_tick() は巻き戻しで戻ると一覧に書いてある")
