# 戦闘の巻き戻しの Lua（#1447、docs/codex/tasks/BATTLE-REWIND.md §4.2・§4.3・§6 ②）を、画面なしで確かめる。
#   命中時の Lua と補助の技のかけたときの Lua の rewind_save()・rewind_saved()、呼べない場所（発動条件・周期・Luaで選ぶ）、
#   やめた battle_rewind(seconds) が無いこと、§4.3 の「時間を戻すキャラ」の技データ、作者向けの一覧。
#   #1468 段階C（BATTLE-REWIND-PARTS.md §8 C の 2〜8）：rewind_save(u)・rewind_holder()、戻る直前の Lua（rewind_lua）、
#   select_units の base = "unit"、技の欄 rewind_lua。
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

	func request_rewind_save(caster: int, holder := -1, skill_type := -1) -> bool:
		save_requests += 1
		return super(caster, holder, skill_type)


# Lua が exp_earned_by(…, "R|…") / (…, "T|…") で残した文字を、その時の C++ の刻みと一緒に記録する差し替え。
class NoteSim extends "res://scripts/battle_sim.gd":
	var notes: Array = []

	func _hit_lua_read(what: Variant, unit_value: Variant, extra: Variant) -> Variant:
		if String(what) == "exp_earned" and extra is String and (String(extra).begins_with("R|") or String(extra).begins_with("T|")):
			notes.append([native_tick, String(extra)])
			return 0.0
		return super(what, unit_value, extra)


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
		_rewind_skill_data()
		_holder_values()
		_rewind_place_values()
		_select_base_unit()
		if _check(ClassDB.class_has_method("BattleNative", "adjust_unit_hp"), "戦闘コアに体力の変更（段階A）がある"):
			_rewind_lua_flow()
			_rewind_lua_error()
			_rewind_lua_failed_restore()
			_rewind_lua_not_run()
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



# ---------- #1468 段階C：持ち主と使い手・戻る直前の Lua（BATTLE-REWIND-PARTS.md §8 C） ----------

# 戻る直前の Lua の記録：倒れた持ち主・使い手・倒れた刻み・戻り先・持ち主の生死・今の刻み・hit_attacker・hit_target。
const REWIND_RECORD := "local fallen = rewind_holder()\n" \
	+ "exp_earned_by(0, \"R|\" .. fallen .. \"|\" .. rewind_caster() .. \"|\" .. rewind_fallen_tick() .. \"|\" .. rewind_to_tick()" \
	+ " .. \"|\" .. tostring(unit_alive(fallen)) .. \"|\" .. timer_now() .. \"|\" .. hit_attacker() .. \"|\" .. hit_target()" \
	+ " .. \"|\" .. hit_damage())\n"
const REWIND_BOMB := "local foes = select_units{base = \"unit\", base_unit = fallen, shape = \"circle\", radius = 4, side = \"enemy\", count = 8}\n" \
	+ "for _, foe in ipairs(foes) do\n    timer_set(foe, \"show\", rewind_to_tick() + 1)\n    timer_set(foe, \"boom\", rewind_fallen_tick())\nend\n"
const TIMER_RECORD := "exp_earned_by(0, \"T|\" .. timer_name() .. \"|\" .. timer_unit() .. \"|\" .. timer_source())"


# 記録の文字を「|」で分ける（数は Lua の整数・小数のどちらでも読めるように整数へ直す）。
static func _fields(text: String) -> Array:
	var parts := text.split("|")
	var out: Array = [parts[0]]
	for i in range(1, parts.size()):
		out.append(int(float(parts[i])) if parts[i].is_valid_float() else parts[i])
	return out


# 技の欄 rewind_lua の検査と、型への写し（on_hit_lua と同じ技・同じ検査）。
func _rewind_skill_data() -> void:
	var shot := Skill.area_burst("戻りの範囲").merged({"rewind_lua": "local x = rewind_holder()"}, true)
	_check(Skill.valid(shot, effects), "命中する技に rewind_lua を書ける")
	_check(not Skill.valid(Skill.ally_heal("回復").merged({"rewind_lua": "local z = 1"}, true), effects),
		"命中時の Lua を書けない技（回復）には rewind_lua を書けない")
	var buff := {"name": "憑りつき", "kind": "ally_buff", "reach": 4, "cooldown": 2, "status": "t_short", "target": {"shape": "circle"},
		"on_hit_lua": "rewind_save(hit_target())", "rewind_lua": "local y = 2"}
	_check(Skill.valid(buff, effects), "補助の技にも rewind_lua を書ける")
	_check(not Skill.valid(shot.merged({"rewind_lua": "  \n"}, true), effects), "空白だけの rewind_lua は無効")
	_check(not Skill.valid(shot.merged({"rewind_lua": 3}, true), effects), "文字でない rewind_lua は無効")
	_check(not Skill.valid(shot.merged({"rewind_lua": "-- " + "a".repeat(HitLua.SOURCE_LIMIT)}, true), effects),
		"64KiB を超える rewind_lua は無効")
	_check(Skill.apply({"rewind_lua": "古い本文"}, shot).get("rewind_lua") == shot.rewind_lua, "型への写しで rewind_lua を写す")
	var plain := shot.duplicate()
	plain.erase("rewind_lua")
	_check(not Skill.apply({"rewind_lua": "古い本文"}, plain).has("rewind_lua"), "rewind_lua の無い技は型の欄を消す")
	# 保存の係を作るかの判定：印の Lua の rewind_save( は数え、戻る直前の Lua の中だけのものは数えない。
	var by_timer := _types({"rw_archer": _types().rw_archer.merged({"on_hit_lua": "local a = 1", "timer_lua": "rewind_save()"}, true)})
	_check(_battle([["rw_archer", 0, 5.5, 5.5], ["rw_dummy", 1, 8.5, 5.5]], by_timer)._rewind != null,
		"印の Lua に rewind_save( があれば保存の係を作る")
	var by_rewind := _types({"rw_archer": _types().rw_archer.merged({"on_hit_lua": "local a = 1", "rewind_lua": "rewind_save()"}, true)})
	var only := _battle([["rw_archer", 0, 5.5, 5.5], ["rw_dummy", 1, 8.5, 5.5]], by_rewind)
	_check(only._rewind == null and only._skill_hit_programs.has(Vector2i(only.utype[_leader(only, 0)], Sim.REWIND_LUA_CHANNEL)),
		"戻る直前の Lua はチャンネル %d に登録し、その中の rewind_save( だけでは保存の係を作らない" % Sim.REWIND_LUA_CHANNEL)


# rewind_save(u)・rewind_holder()（命中時）：別の陣営は false、同じ陣営の味方は true で持ち主になる。番号の誤りはエラー。
func _holder_values() -> void:
	var sim := _battle([["rw_archer", 0, 5.5, 5.5], ["rw_dummy", 1, 8.5, 5.5], ["rw_dummy", 0, 4.5, 5.5]], _types(), {}, null)
	sim._start_rewind()
	var archer := _leader(sim, 0)
	var foe := _leader(sim, 1)
	var ally := _leader(sim, 2)
	var hit := HitLua.new()
	var source := ("local a = rewind_save(%d)\nlocal b = rewind_holder()\nlocal c = rewind_save(%d)\nlocal d = rewind_holder()\n" \
		+ "exp_add(0, a and 1 or 0)\nexp_add(0, b == nil and 1 or 0)\nexp_add(0, c and 1 or 0)\nexp_add(0, d)\n" \
		+ "exp_add(0, rewind_caster() == nil and rewind_fallen_tick() == nil and rewind_to_tick() == nil and 1 or 0)\n" \
		+ "exp_add(0, rewind_saved() and 1 or 0)") % [foe, ally]
	_check(hit.compile("holder", source).is_empty(), "rewind_save(u)・rewind_holder() の本文を組み立てられる")
	var first := hit.evaluate("holder", 0.0, sim.tick, [], archer, foe, sim._hit_lua_read, {"place": "hit", "now": 0, "rate": 30})
	_check(_values(first) == [0, 1, 1, ally, 1, 1] and first.get("rewind") == {"save": true, "holder": ally},
		"別の陣営は false、味方は true で持ち主、戻の値は nil（%s、%s）" % [_values(first), first.get("rewind")])
	_check(sim.request_rewind_save(archer, ally, sim.utype[archer]), "戦闘側も同じ要求を受け付ける")
	hit.compile("later", "exp_add(0, rewind_holder())")
	_check(_values(hit.evaluate("later", 0.0, sim.tick, [], archer, foe, sim._hit_lua_read)) == [ally],
		"写す予定の保存の持ち主を rewind_holder() で読める")
	sim.step()
	_check(_values(hit.evaluate("later", 0.0, sim.tick, [], archer, foe, sim._hit_lua_read)) == [ally]
		and int(sim._rewind.saves[archer].skill_type) == sim.utype[archer], "写した後も読め、保存に技の型が入る")
	for bad: String in ["rewind_save(-1)", "rewind_save(1.5)", "rewind_save(\"a\")"]:
		hit.compile(bad, bad)
		var result := hit.evaluate(bad, 0.0, sim.tick, [], archer, foe, sim._hit_lua_read)
		_check(String(result.problem).contains("ユニット番号は0以上の整数") and not result.has("rewind"), "番号の誤りはエラー：%s" % bad)
	hit.compile("plain_save", "rewind_save()")
	_check(hit.evaluate("plain_save", 0.0, 0, [], archer, foe, sim._hit_lua_read).get("rewind") == {"save": true},
		"引数なしの rewind_save() の要求は今と同じ形")


# 戻る直前の場所：rewind_save は false、値は文脈から、印の下限は戻り先の刻み、印の Lua の値は nil。
func _rewind_place_values() -> void:
	var hit := HitLua.new()
	var context := {"place": "rewind", "now": 50, "rate": 30, "floor": 10, "rewind_holder": 2, "rewind_caster": 0,
		"rewind_fallen_tick": 50, "rewind_to_tick": 10}
	var sim := _archer_battle("local a = 1")
	sim._start_rewind()
	var source := "local s = rewind_save(2)\nlocal t = rewind_save()\nexp_add(0, (s or t) and 1 or 0)\nexp_add(0, rewind_holder())\n" \
		+ "exp_add(0, rewind_caster())\nexp_add(0, rewind_fallen_tick())\nexp_add(0, rewind_to_tick())\nexp_add(0, hit_attacker())\n" \
		+ "exp_add(0, hit_target())\nexp_add(0, hit_damage())\nexp_add(0, timer_unit() == nil and timer_name() == nil and 1 or 0)\n" \
		+ "exp_add(0, timer_now())"
	hit.compile("place", source, "戻る直前のLua")
	var result := hit.evaluate("place", 0.0, 99, [], 0, 2, sim._hit_lua_read, context)
	_check(_values(result) == [0, 2, 0, 50, 10, 0, 2, 0, 1, 50] and not result.has("rewind"),
		"戻の中は rewind_save が false で、値が正しい（%s）" % [_values(result)])
	for row: Array in [["timer_set(1, \"a\", 10)", false], ["timer_set(1, \"a\", 11)", true], ["timer_set(1, \"a\", 50)", true]]:
		hit.compile(row[0], row[0])
		var got := hit.evaluate(row[0], 0.0, 99, [], 0, 2, sim._hit_lua_read, context)
		_check(String(got.problem).is_empty() == row[1], "印の下限は戻り先の刻み：%s（%s）" % [row[0], got.problem])
	hit.compile("hit_floor", "timer_set(1, \"a\", 50)")
	_check(not String(hit.evaluate("hit_floor", 0.0, 99, [], 0, 2, sim._hit_lua_read, {"place": "hit", "now": 50, "rate": 30}).problem).is_empty(),
		"命中時は今の刻み以下を指定できない（戻だけ下限が違う）")


# select_units の base = "unit"：base_unit の人を中心に、その人から見た敵を選ぶ。欠け・範囲外・ほかの base での指定はエラー。
func _select_base_unit() -> void:
	var sim := _battle([["rw_archer", 0, 5.5, 5.5], ["rw_dummy", 1, 8.5, 5.5], ["rw_dummy", 0, 20.5, 20.5],
		["rw_dummy", 1, 21.5, 20.5], ["rw_dummy", 1, 25.5, 2.5]], _types())
	var archer := _leader(sim, 0)
	var far := _leader(sim, 2)
	var near_far := _leader(sim, 3)
	var hit := HitLua.new()
	hit.compile("pick", "for _, u in ipairs(select_units{base = \"unit\", base_unit = %d, shape = \"circle\", radius = 4, side = \"enemy\"}) do exp_add(0, u) end" % far)
	var picked := _values(hit.evaluate("pick", 0.0, 0, [], archer, archer, sim._hit_lua_read))
	_check(picked == [near_far], "base_unit の人（陣営0）の場所を中心に、その人から見た敵だけを選ぶ（%s）" % [picked])
	hit.compile("ally", "for _, u in ipairs(select_units{base = \"unit\", base_unit = %d, shape = \"circle\", radius = 4, side = \"ally\", include_self = true}) do exp_add(0, u) end" % near_far)
	picked = _values(hit.evaluate("ally", 0.0, 0, [], archer, archer, sim._hit_lua_read))
	_check(picked == [near_far], "味方と include_self も base_unit の人から見た向き（%s）" % [picked])
	for row: Array in [["select_units{base = \"unit\"}", "base_unit"], ["select_units{base = \"unit\", base_unit = %d}" % sim.n, "いません"],
			["select_units{base = \"unit\", base_unit = -1}", "ユニット番号"], ["select_units{base = \"unit\", base_unit = 0.5}", "ユニット番号"],
			["select_units{base = \"self\", base_unit = 0}", "base = \"unit\" のときだけ"], ["select_units{base_unit = 0}", "base = \"unit\" のときだけ"]]:
		hit.compile(row[0], row[0])
		var problem := String(hit.evaluate(row[0], 0.0, 0, [], archer, archer, sim._hit_lua_read).problem)
		_check(problem.contains(row[1]), "誤りはエラー：%s（%s）" % [row[0], problem.left(120)])
	_check(sim._script_select_units(archer, {"base": "unit", "base_unit": far, "shape": "circle", "radius": 4, "side": "enemy"}) == [near_far],
		"戦闘側の select_units も同じ")


# 時戻しの爆弾と同じ形の戦場（データは試験の中で作る）：弓（使い手）が当てたとき、離れた味方（持ち主）に保存を結ぶ。
#   rows：0 弓、1 弓が撃つ的、2 持ち主の味方、3・4 持ち主のまわり（半径4以内）の敵、5 遠くの敵、6 遠くの味方の見張り。
func _flow_battle(rewind_lua: String, extra_rows := []) -> NoteSim:
	var rows := [["rw_archer", 0, 5.5, 5.5], ["rw_dummy", 1, 8.5, 5.5], ["rw_dummy", 0, 15.5, 12.5],
		["rw_dummy", 1, 17.5, 12.5], ["rw_dummy", 1, 15.5, 14.5], ["rw_dummy", 1, 25.5, 2.5], ["rw_dummy", 0, 2.5, 20.5]]
	rows.append_array(extra_rows)
	var probe := _battle(rows, _types())
	var holder := _leader(probe, 2)
	var archer: Dictionary = _types().rw_archer.merged({"on_hit_lua": "if not rewind_saved() then rewind_save(%d) end" % holder,
		"timer_lua": TIMER_RECORD}, true)
	if not rewind_lua.is_empty():
		archer["rewind_lua"] = rewind_lua
	var sim := NoteSim.new()
	_battle(rows, _types({"rw_archer": archer}), {}, sim)
	return sim


# 保存ができるまで進め、使い手の番号を返す（できなければ -1）。
func _until_saved(sim: Sim) -> int:
	var archer := _leader(sim, 0)
	while not sim._rewind.saves.has(archer) and sim.native_tick < 600 and sim.winner == -1:
		sim.step()
	return archer if sim._rewind.saves.has(archer) else -1


func _rewind_notes(sim: NoteSim) -> Array:
	return sim.notes.filter(func(note: Array) -> bool: return String(note[1]).begins_with("R|"))


# 戻る直前の Lua：戻る前の状態で動き、値が正しい。印は戻った後に残り、倒れた刻みの印はその刻みへ来たとき動く。
#   状態・経験値の要求は捨てて警告は1回。使い手はもう保存できない。
func _rewind_lua_flow() -> void:
	var sim := _flow_battle(REWIND_RECORD + REWIND_BOMB + "status_apply(fallen, \"t_short\")\nexp_add(rewind_caster(), 5)")
	if not _check(sim._rewind != null, "流れ：保存の係がある"):
		return
	var archer := _until_saved(sim)
	var holder := _leader(sim, 2)
	var foes := [_leader(sim, 3), _leader(sim, 4)]
	if not _check(archer >= 0 and int(sim._rewind.saves[archer].holder) == holder, "流れ：弓が当てて、味方を持ち主に保存する"):
		return
	var saved_tick := int(sim._rewind.saves[archer].native_tick)
	var program: String = sim._skill_hit_programs.get(Vector2i(sim.utype[archer], Sim.REWIND_LUA_CHANNEL), "")
	for i in 60:
		sim.step()
	var fallen_tick := sim.native_tick + 1
	sim.native.adjust_unit_hp(holder, -10000000.0)
	var notes := _step_notes(sim)
	var records := _rewind_notes(sim)
	_check(notes.size() == 1 and notes[0].source == archer and sim.native_tick == saved_tick and sim.alive[holder] == 1,
		"持ち主が倒れた刻みの最後に保存の時へ戻る（%s、刻み %d／保存 %d）" % [notes, sim.native_tick, saved_tick])
	var fields: Array = _fields(String(records[0][1])) if records.size() == 1 else []
	_check(records.size() == 1 and fields == ["R", holder, archer, fallen_tick, saved_tick, "false", fallen_tick, archer, holder, 0],
		"戻る直前の Lua は戻る前の状態（持ち主は倒れている）で1回動き、値が正しい（%s）" % [fields])
	var rows := sim._timers.list.map(func(row: Dictionary) -> Array: return [int(row.unit), String(row.name), int(row.at), int(row.source), String(row.skill)])
	var expected: Array = []
	for foe: int in foes:
		expected.append([foe, "show", saved_tick + 1, archer, sim.type_ids[sim.utype[archer]]])
		expected.append([foe, "boom", fallen_tick, archer, sim.type_ids[sim.utype[archer]]])
	_check(rows == expected, "まわりの敵だけに印が2つずつ、戻った後に残る（%s）" % [rows])
	_check(sim._skill_hit_problems.has("rewind-drop:" + program) and not sim._skill_hit_problems.has("rewind:" + program),
		"状態・経験値の要求は捨てて警告を1回（印は使う）")
	_check(not sim.rewind_can_save(archer, holder) and sim._rewind.saves.is_empty() and sim._rewind.used.has(archer),
		"戻った使い手はもう保存できない")
	sim.notes.clear()
	sim.step()
	var shows := sim.notes.map(func(note: Array) -> Array: return [int(note[0])] + _fields(String(note[1])))
	_check(shows == [[saved_tick + 1, "T", "show", foes[0], archer], [saved_tick + 1, "T", "show", foes[1], archer]],
		"戻った次の刻みに「show」の印の Lua が動く（%s）" % [shows])
	sim.notes.clear()
	while sim.native_tick < fallen_tick - 1 and sim.winner == -1:
		sim.step()
	_check(sim.notes.is_empty() and sim._timers.size() == 2, "倒れた刻みの前は「boom」は動かない")
	sim.step()
	var booms := sim.notes.map(func(note: Array) -> Array: return [int(note[0])] + _fields(String(note[1])))
	_check(booms == [[fallen_tick, "T", "boom", foes[0], archer], [fallen_tick, "T", "boom", foes[1], archer]]
		and sim._timers.is_empty(), "前の時間で倒れた刻みに「boom」が1回ずつ動き、印は残らない（%s）" % [booms])
	var captures := sim.rewind_capture_calls
	for i in 90:
		sim.step()
	_check(sim._rewind.saves.is_empty() and sim.rewind_capture_calls == captures, "その後に当てても保存しない（1戦闘1回）")
	sim.native.adjust_unit_hp(holder, -10000000.0)
	_check(_step_notes(sim).is_empty() and sim.alive[holder] == 0 and _rewind_notes(sim).is_empty(),
		"持ち主がもう一度倒れても戻らず、戻る直前の Lua も動かない")


# 戻る直前の Lua がエラーでも巻き戻しは行い、要求は全部捨てる。
func _rewind_lua_error() -> void:
	var sim := _flow_battle(REWIND_RECORD + REWIND_BOMB + "error(\"止まる\")")
	var archer := _until_saved(sim)
	if not _check(archer >= 0, "誤りの試験：保存する"):
		return
	var program: String = sim._skill_hit_programs.get(Vector2i(sim.utype[archer], Sim.REWIND_LUA_CHANNEL), "")
	var saved_tick := int(sim._rewind.saves[archer].native_tick)
	sim.native.adjust_unit_hp(_leader(sim, 2), -10000000.0)
	var notes := _step_notes(sim)
	_check(notes.size() == 1 and sim.native_tick == saved_tick and _rewind_notes(sim).size() == 1 and sim._timers.is_empty()
		and sim._skill_hit_problems.has("rewind:" + program), "誤りで止まっても戻り、印の要求は全部捨てて警告（%s）" % [notes])


# 復元に失敗したら、戻る直前の Lua の要求は適用しない。
func _rewind_lua_failed_restore() -> void:
	var sim := _flow_battle(REWIND_RECORD + REWIND_BOMB)
	var archer := _until_saved(sim)
	if not _check(archer >= 0, "復元の失敗の試験：保存する"):
		return
	sim._rewind.saves[archer].core = PackedByteArray([1, 2, 3])
	var before := sim.native_tick
	sim.native.adjust_unit_hp(_leader(sim, 2), -10000000.0)
	var notes := _step_notes(sim)
	_check(notes.is_empty() and sim.native_tick == before + 1 and sim._timers.is_empty() and sim._rewind.saves.is_empty(),
		"戻れなかったので印は付かず、保存は捨てる（%s）" % [notes])


# 勝敗が決まった刻み・区切りと同じ刻みでは、戻る直前の Lua は動かない。
func _rewind_lua_not_run() -> void:
	var cut := _flow_battle(REWIND_RECORD + REWIND_BOMB)
	if _check(_until_saved(cut) >= 0, "区切りの試験：保存する"):
		cut._rewind_units -= 1
		cut.native.adjust_unit_hp(_leader(cut, 2), -10000000.0)
		_check(_step_notes(cut).is_empty() and _rewind_notes(cut).is_empty() and cut._timers.is_empty(),
			"区切りと同じ刻みに持ち主が倒れたら、戻らず戻る直前の Lua も動かない")
	var won := _flow_battle(REWIND_RECORD + REWIND_BOMB)
	if _check(_until_saved(won) >= 0, "勝敗の試験：保存する"):
		won.queue_battle_result("attack")
		won.native.adjust_unit_hp(_leader(won, 2), -10000000.0)
		_check(_step_notes(won).is_empty() and won.winner != -1 and _rewind_notes(won).is_empty() and won._timers.is_empty(),
			"勝敗が決まった刻みには戻らず、戻る直前の Lua も動かない（勝者 %d）" % won.winner)
