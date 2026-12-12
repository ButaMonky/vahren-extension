# 巻き戻しでも消えない時限の印（#1468 段階B、docs/codex/tasks/BATTLE-REWIND-PARTS.md §1.3・§2.1・§3・§5、§8 B）を、
#   画面なしで確かめる。timer_set・timer_set_after・timer_clear・timer_left・timer_now、印の Lua（技の timer_lua）、
#   1刻みの上限・順番、誤り、対象の生死、勝敗、途中保存（版8）と古い保存の読み込み、技のデータの timer_lua。
#   人材の技（leader_skill）に付けた timer_lua と、印の型番号 type の保存・検査・互換（#1489）。
# 使い方：godot --headless --path . --script res://tests/check_battle_timers.gd
extends SceneTree

const Loader := preload("res://scripts/data_loader.gd")
const Map := preload("res://scripts/battle_map.gd")
const Sim := preload("res://scripts/battle_sim.gd")
const Growth := preload("res://scripts/growth.gd")
const Skill := preload("res://scripts/combat_skill.gd")
const EffectData := preload("res://scripts/effect_data.gd")
const HitLua := preload("res://scripts/skill_hit_lua.gd")
const Timers := preload("res://scripts/battle_timers.gd")
const NO_LEVEL := {"exp": 100000000, "exp_mul": 1.0, "level_max": 7}
# 印の Lua の記録：exp_earned_by(0, "T|...") の文字を戦闘側で拾う（Lua の中に記録の関数は置かないため）。
const RECORD_LUA := "exp_earned_by(0, \"T|\" .. timer_name() .. \"|\" .. timer_unit() .. \"|\" .. timer_source() .. \"|\"" \
	+ " .. hit_attacker() .. \"|\" .. hit_target() .. \"|\" .. timer_now())"


# 印の Lua が exp_earned_by(…, "T|…") で残した文字を、その時の C++ の刻みと一緒に記録する差し替え。
class RecordingSim extends "res://scripts/battle_sim.gd":
	var notes: Array = []

	func _hit_lua_read(what: Variant, unit_value: Variant, extra: Variant) -> Variant:
		if String(what) == "exp_earned" and extra is String and String(extra).begins_with("T|"):
			notes.append([native_tick, String(extra).substr(2)])
			return 0.0
		return super(what, unit_value, extra)


var passed := 0
var failed := 0
var data := {}
var effects := {}


func _initialize() -> void:
	if _check(ClassDB.class_has_method("BattleNative", "capture_checkpoint") and ClassDB.class_exists("LuaAPI")
			and ClassDB.class_has_method("BattleNative", "adjust_unit_hp"), "戦闘コアに途中保存・体力の変更と Lua がある"):
		data = Loader.load_all()
		effects = EffectData.effects_v2(data.effects)
		_skill_data()
		_fire_once()
		_order_and_limit()
		_errors()
		_living()
		_winner_and_no_lua()
		_chain()
		_file_save()
		_same_at_save()
		_no_timer_same()
		_leader_skill_timer()
	print("時限の印　成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed > 0))


func _check(ok: bool, message: String) -> bool:
	if ok:
		passed += 1
	else:
		failed += 1
		print("失敗：", message)
	return ok


# 弓（隊長0、陣営0）が的（1、陣営1）を撃つ戦場。2・3 は陣営0、4・5 は陣営1 の的（勝敗が決まらないための見張り）。
#   leader_skill を渡すと、弓の隊長にその人材の技を持たせる（型は元の兵種と同じIDで別の番号になる）。
func _battle(on_hit: String, timer_lua: String, sim: Sim = null, leader_skill := {}) -> Sim:
	var units: Dictionary = data.units.duplicate(true)
	units["rt_dummy"] = data.units.soldier.merged({"name": "的", "hp": 100000, "atk": 0, "speed": 0.0}, true)
	var archer: Dictionary = data.units.archer.merged({"name": "印の弓", "hp": 1000, "speed": 0.0, "atk": 1,
		"homing_shot": {"speed": 3.0, "distance": 8.0}, "on_hit_lua": on_hit}, true)
	if not timer_lua.is_empty():
		archer["timer_lua"] = timer_lua
	units["rt_archer"] = archer
	var rows := [["rt_archer", 0, 5.5, 5.5], ["rt_dummy", 1, 8.5, 5.5], ["rt_dummy", 0, 2.5, 20.5],
		["rt_dummy", 0, 3.5, 20.5], ["rt_dummy", 1, 24.5, 20.5], ["rt_dummy", 1, 25.5, 20.5]]
	var map := Map.new()
	map.setup(Map.blank_dict(28, 24), data.terrains, data.rules, data.objects)
	var squads: Array = []
	var owners: Array = []
	for i in rows.size():
		var row: Array = rows[i]
		squads.append({"team": row[1], "leader": row[0], "x": row[2], "y": row[3], "facing": [1, 0], "hold": true, "troops": []})
		owners.append("rt_person_%d" % i)
	if not leader_skill.is_empty():
		squads[0]["leader_skill"] = leader_skill.duplicate(true)
	var stage := {"_owners": owners, "_attack_team": 0, "squads": squads, "_growth_rules": Growth.rules_with(NO_LEVEL)}
	var rules: Dictionary = data.rules.duplicate(true)
	rules["time_limit_sec"] = 300
	if sim == null:
		sim = RecordingSim.new()
	sim.setup(map, stage, units, rules, 43, [], effects, data.move_types)
	sim.set_auto(0, false)
	sim.set_auto(1, false)
	return sim


func _leader(sim: Sim, slot: int) -> int:
	return sim.squad_leader[sim.stage_squad_ids[slot]]


func _skill_id(sim: Sim, unit: int) -> String:
	return sim.type_ids[sim.utype[unit]]


func _steps(sim: Sim, count: int) -> void:
	for i in count:
		sim.step()


func _advance_to(sim: Sim, native_tick: int) -> void:
	while sim.native_tick < native_tick and sim.winner == -1 and sim.tick < 20000:
		sim.step()


# 記録の文字を「|」で分ける（数は Lua の整数・小数のどちらでも読めるように整数へ直す）。
static func _fields(text: String) -> Array:
	var parts := text.split("|")
	var out: Array = [parts[0]]
	for i in range(1, parts.size()):
		out.append(int(float(parts[i])) if parts[i].is_valid_float() else parts[i])
	return out


func _names(notes: Array) -> Array:
	var out: Array = []
	for note: Array in notes:
		out.append(String(note[1]).split("|")[0])
	return out


# §5：技の欄 timer_lua の検査と、型への写し。
func _skill_data() -> void:
	var shot := Skill.area_burst("印の範囲").merged({"timer_lua": "unit_hp(timer_unit())"}, true)
	_check(Skill.valid(shot, effects), "命中する技に timer_lua を書ける")
	_check(not Skill.valid(Skill.ally_heal("回復").merged({"timer_lua": "local z = 1"}, true), effects),
		"命中時の Lua を書けない技（回復）には timer_lua を書けない")
	var buff := {"name": "印の歌", "kind": "ally_buff", "reach": 4, "cooldown": 2, "status": "",
		"on_hit_lua": "local x = 1", "timer_lua": "local y = 2"}
	_check(Skill.valid(buff, effects), "補助の技にも timer_lua を書ける")
	_check(not Skill.valid(shot.merged({"timer_lua": "  \n"}, true), effects), "空白だけの timer_lua は無効")
	_check(not Skill.valid(shot.merged({"timer_lua": 3}, true), effects), "文字でない timer_lua は無効")
	_check(not Skill.valid(shot.merged({"timer_lua": "-- " + "a".repeat(HitLua.SOURCE_LIMIT)}, true), effects),
		"64KiB を超える timer_lua は無効")
	var applied := Skill.apply({"timer_lua": "古い本文"}, shot)
	_check(applied.get("timer_lua") == shot.timer_lua, "型への写しで timer_lua を写す")
	var plain := shot.duplicate()
	plain.erase("timer_lua")
	_check(not Skill.apply({"timer_lua": "古い本文"}, plain).has("timer_lua"), "timer_lua の無い技は型の欄を消す")


# §8 B-1：命中時に timer_set_after(hit_target(), "fuse", 1) → 30刻み後に印の Lua が1回だけ動き、値が §1.0 のとおり。
func _fire_once() -> void:
	var hour := 3600 * int(data.rules.tick_rate)
	var on_hit := "local t = hit_target()\nif timer_left(t, \"done\") == nil then\n" \
		+ "    timer_set_after(t, \"fuse\", 1)\n    timer_set(t, \"done\", timer_now() + %d)\n" % hour \
		+ "    exp_earned_by(t, \"T|set|\" .. timer_now())\nend"
	var sim: RecordingSim = _battle(on_hit, "if timer_name() == \"fuse\" then " + RECORD_LUA + " end")
	var archer := _leader(sim, 0)
	var dummy := _leader(sim, 1)
	while sim.notes.is_empty() and sim.native_tick < 900 and sim.winner == -1:
		sim.step()
	if not _check(sim.notes.size() == 1 and String(sim.notes[0][1]).begins_with("set|"), "命中で印を付ける（%s）" % [sim.notes]):
		return
	var set_tick := int(sim.notes[0][0])
	_check(_fields(sim.notes[0][1])[1] == set_tick and sim._timers.size() == 2
		and sim._timers.left(dummy, "fuse", sim.native_tick) == 30,
		"timer_now() は C++ の刻みで、1秒後＝30刻み後の印が付く（残り %s）" % [sim._timers.left(dummy, "fuse", sim.native_tick)])
	_steps(sim, 10)
	var reader := HitLua.new()
	reader.compile("left", "exp_add(0, timer_left(%d, \"fuse\"))\nexp_add(0, timer_left(%d, \"none\") == nil and 1 or 0)\n" % [dummy, dummy]
		+ "exp_add(0, timer_now())\nexp_add(0, timer_unit() == nil and 1 or 0)")
	var read := reader.evaluate("left", 0.0, sim.tick, [], archer, dummy, sim._hit_lua_read, sim._lua_context("hit"))
	var values: Array = []
	for row: Array in read.get("exp", []):
		values.append(int(row[2]))
	_check(values == [20, 1, sim.native_tick, 1], "timer_left は残りの刻み数、無ければ nil。命中時の timer_unit() は nil（%s）" % [values])
	_steps(sim, 300)
	var fired := sim.notes.filter(func(note: Array) -> bool: return String(note[1]).begins_with("fuse|"))
	if not _check(fired.size() == 1, "印の Lua は1回だけ動く（%d 回）" % fired.size()):
		return
	var fields := _fields(fired[0][1])
	_check(int(fired[0][0]) == set_tick + 30 and fields[5] == set_tick + 30, "30刻み後の刻みに動く（%d、付けた刻み %d）" % [fired[0][0], set_tick])
	_check(fields.slice(1, 5) == [dummy, archer, archer, dummy],
		"timer_unit・timer_source・hit_attacker・hit_target が §1.0 の値（%s）" % [fields])
	_check(sim._timers.find(dummy, "fuse") < 0 and sim._timers.find(dummy, "done") >= 0, "動いた印は外れ、まだの印は残る")


# §8 B-2：同じ刻みの印は at → seq の順。1刻み64件を超えた分は次の刻み。同じ (u, name) は上書き。timer_clear で動かない。
func _order_and_limit() -> void:
	var sim: RecordingSim = _battle("local x = 1", "exp_earned_by(0, \"T|\" .. timer_name() .. \"|\" .. timer_now())")
	var archer := _leader(sim, 0)
	var dummy := _leader(sim, 1)
	var skill := _skill_id(sim, archer)
	_steps(sim, 3)
	var now := sim.native_tick
	sim._timers.put(dummy, "late", now + 2, archer, skill, sim.utype[archer])
	var expected: Array = []
	for i in 70:
		var label := "n%02d" % i
		sim._timers.put(dummy, label, now + 1, archer, skill, sim.utype[archer])
		expected.append(label)
	sim._timers.put(dummy, "dup", now + 9, archer, skill, sim.utype[archer])
	var first_seq: int = sim._timers.list[sim._timers.find(dummy, "dup")].seq
	sim._timers.put(dummy, "dup", now + 5, archer, skill, sim.utype[archer])
	var dup: Dictionary = sim._timers.list[sim._timers.find(dummy, "dup")]
	_check(sim._timers.size() == 72 and int(dup.at) == now + 5 and int(dup.seq) > first_seq,
		"同じ (u, name) は上書きし、通し番号も新しくなる")
	sim._timers.put(dummy, "gone", now + 2, archer, skill, sim.utype[archer])
	var clear := HitLua.new()
	clear.compile("clear", "timer_clear(hit_target(), \"gone\")\ntimer_clear(hit_target(), \"never\")")
	var result := clear.evaluate("clear", 0.0, sim.tick, [], archer, dummy, sim._hit_lua_read, sim._lua_context("hit"))
	_check(result.get("timers") == [["clear", dummy, "gone"], ["clear", dummy, "never"]], "timer_clear は要求になる（%s）" % [result.get("timers")])
	sim._apply_timer_requests(result.timers, archer, sim.utype[archer])
	_check(sim._timers.find(dummy, "gone") < 0 and sim._timers.size() == 72, "timer_clear で外れる（無い印は何もしない）")
	sim.notes.clear()
	sim.step()
	_check(sim.native_tick == now + 1 and _names(sim.notes) == expected.slice(0, 64),
		"1刻みに64件まで、付けた順に動く（%d 件）" % sim.notes.size())
	sim.notes.clear()
	sim.step()
	var second: Array = expected.slice(64)
	second.append("late")
	_check(_names(sim.notes) == second, "残りは次の刻みに回り、at の小さい印が先（%s）" % [_names(sim.notes)])
	sim.notes.clear()
	_steps(sim, 4)
	_check(_names(sim.notes) == ["dup"] and int(sim.notes[0][0]) == now + 5 and sim._timers.is_empty(),
		"上書きした印は新しい刻みに1回だけ動き、外した印は動かない（%s）" % [sim.notes])


# §8 B-3：範囲外の刻み・名前・秒はエラー。戦闘は止まらず警告は1回。257件目は捨てて警告1回。
func _errors() -> void:
	var hit := HitLua.new()
	var context := {"place": "hit", "now": 100, "rate": 30}
	var cases := [
		["timer_set(1, \"\", 150)", "印の名前"],
		["timer_set(1, \"%s\", 150)" % "a".repeat(65), "印の名前"],
		["timer_set(1, 5, 150)", "印の名前"],
		["timer_set(1, \"a\", 100)", "今より後"],
		["timer_set(1, \"a\", 99)", "今より後"],
		["timer_set(1, \"a\", %d)" % (100 + 108001), "今より後"],
		["timer_set(1, \"a\", 150.5)", "整数"],
		["timer_set(1, \"a\", 1/0)", "整数"],
		["timer_set(-1, \"a\", 150)", "ユニット番号"],
		["timer_set_after(1, \"a\", 0)", "秒"],
		["timer_set_after(1, \"a\", -2)", "秒"],
		["timer_set_after(1, \"a\", 3601)", "秒"],
		["timer_set_after(1, \"a\", 0/0)", "秒"],
		["timer_clear(1, \"\")", "印の名前"],
		["timer_left(1, nil)", "印の名前"],
		["for i = 1, 65 do timer_set(1, \"n\" .. i, 150) end", "64件"],
	]
	for i in cases.size():
		var key := "bad%d" % i
		var problem := hit.compile(key, cases[i][0])
		var result := hit.evaluate(key, 0.0, 0, [], 0, 1, Callable(), context)
		_check(problem.is_empty() and String(result.problem).contains(cases[i][1]) and not result.has("timers"),
			"誤り「%s」→「%s」（%s）" % [cases[i][0].left(40), cases[i][1], result.problem])
	hit.compile("ok", "timer_set(1, \"a\", %d)\ntimer_set_after(1, \"b\", 0.01)\ntimer_set_after(1, \"c\", 1)\n" % (100 + 108000)
		+ "timer_set_after(1, \"d\", 0.1)\ntimer_set_after(2, \"e\", 3600)\nfor i = 1, 59 do timer_clear(1, \"x\") end")
	var ok := hit.evaluate("ok", 0.0, 0, [], 0, 1, Callable(), context)
	var rows: Array = ok.get("timers", [])
	_check(String(ok.problem).is_empty() and rows.size() == 64 and rows.slice(0, 5) == [["set", 1, "a", 100 + 108000],
		["set", 1, "b", 101], ["set", 1, "c", 130], ["set", 1, "d", 103], ["set", 2, "e", 100 + 108000]],
		"1時間ちょうどまで付けられ、秒は切り上げ（最低1刻み）。64件までは受け付ける（%s）" % [rows.slice(0, 5)])
	var preview := hit.evaluate("ok", 0.0, 0, [], 0, 1)
	_check(String(preview.problem).is_empty() and not preview.has("timers"),
		"戦闘につながっていないとき（エディターの下見）は印の要求を出さない")
	# 戦闘の中の誤り：戦闘は止まらず、同じ本文の警告は1回だけ（_skill_hit_problems に1件）。
	var sim: RecordingSim = _battle("timer_set(hit_target(), \"\", 5)", RECORD_LUA)
	_steps(sim, 240)
	var hit_problems := sim._skill_hit_problems.size()
	_check(sim.native_tick == 240 and sim.winner == -1 and sim._timers.is_empty() and hit_problems == 1,
		"誤りの Lua でも戦闘は止まらず、印は付かず、警告は1回（%d 件）" % hit_problems)
	# 257件目は捨てて、警告は1戦闘1回。
	var full := Timers.new()
	var accepted := 0
	for i in 257:
		accepted += int(full.put(1, "f%d" % i, 10, 0, "s", 0))
	var again := full.put(2, "more", 10, 0, "s", 0)
	var replace := full.put(1, "f0", 20, 0, "s", 0)
	_check(accepted == 256 and not again and replace and full.size() == 256 and full._warned_full,
		"1戦闘で256件まで。超えた印は捨て、満杯でも付け直しはできる")


# §8 B-4：印の時刻に対象が倒れていれば動かない（外れる）。付けた人が倒れていても動く。
func _living() -> void:
	var sim: RecordingSim = _battle("local x = 1", RECORD_LUA)
	var archer := _leader(sim, 0)
	var skill := _skill_id(sim, archer)
	var guard := _leader(sim, 2)
	var victim := _leader(sim, 4)
	var keeper := _leader(sim, 5)
	_steps(sim, 3)
	var now := sim.native_tick
	sim._timers.put(victim, "boom", now + 3, archer, skill, sim.utype[archer])
	sim._timers.put(keeper, "boom", now + 3, guard, skill, sim.utype[archer])
	sim.native.adjust_unit_hp(victim, -1000000.0)
	sim.native.adjust_unit_hp(guard, -1000000.0)
	sim.notes.clear()
	_steps(sim, 4)
	_check(sim.alive[victim] == 0 and sim.alive[guard] == 0 and sim.winner == -1, "対象と付けた人が倒れた（勝敗は決まらない）")
	_check(sim.notes.size() == 1 and _fields(sim.notes[0][1]).slice(0, 3) == ["boom", keeper, guard] and sim._timers.is_empty(),
		"倒れた人の印は動かずに外れ、付けた人が倒れた印は動く（%s）" % [sim.notes])
	# 倒れた人への timer_set の要求は黙って捨てる。
	sim._apply_timer_requests([["set", victim, "late", sim.native_tick + 5], ["set", 999, "x", sim.native_tick + 5]],
		archer, sim.utype[archer])
	_check(sim._timers.is_empty(), "倒れた人・範囲外への印は付けない")


# §8 B-5：勝敗が決まった刻みでは動かない。timer_lua が無い技の印は外れるだけ。
func _winner_and_no_lua() -> void:
	var sim: RecordingSim = _battle("local x = 1", RECORD_LUA)
	var archer := _leader(sim, 0)
	var dummy := _leader(sim, 1)
	_steps(sim, 3)
	var now := sim.native_tick
	sim._timers.put(dummy, "plain", now + 1, archer, _skill_id(sim, dummy), sim.utype[dummy])
	sim.notes.clear()
	sim.step()
	_check(sim.notes.is_empty() and sim._timers.is_empty(), "印の Lua の無い技の印は、時刻が来たら外れるだけ")
	sim._timers.put(dummy, "end", sim.native_tick + 1, archer, _skill_id(sim, archer), sim.utype[archer])
	sim._scripted_winner = 0
	sim.step()
	_check(sim.winner != -1 and sim.notes.is_empty() and sim._timers.size() == 1,
		"勝敗が決まった刻みでは印の Lua は動かない（勝者 %d）" % sim.winner)
	sim.step()
	_check(sim.notes.is_empty(), "勝敗の後の刻みでも動かない")


# §8 B-6：印の Lua の中の timer_set は早くても次の刻み（今の刻みはエラー）。
func _chain() -> void:
	var lua := "exp_earned_by(0, \"T|\" .. timer_name() .. \"|\" .. timer_now())\n" \
		+ "if timer_name() == \"first\" then timer_set(timer_unit(), \"second\", timer_now() + 1) end\n" \
		+ "if timer_name() == \"bad\" then timer_set(timer_unit(), \"third\", timer_now()) end"
	var sim: RecordingSim = _battle("local x = 1", lua)
	var archer := _leader(sim, 0)
	var dummy := _leader(sim, 1)
	_steps(sim, 3)
	var now := sim.native_tick
	sim._timers.put(dummy, "first", now + 1, archer, _skill_id(sim, archer), sim.utype[archer])
	sim._timers.put(dummy, "bad", now + 1, archer, _skill_id(sim, archer), sim.utype[archer])
	sim.notes.clear()
	sim.step()
	_check(_names(sim.notes) == ["first", "bad"] and sim._timers.size() == 1 and sim._timers.find(dummy, "third") < 0,
		"同じ刻みに連鎖しない（今の刻みの印はエラーで付かない）（%s）" % [sim.notes])
	sim.notes.clear()
	sim.step()
	_check(sim.notes.size() == 1 and String(sim.notes[0][1]) == "second|%d" % (now + 2), "印の Lua で付けた印は次の刻みに動く（%s）" % [sim.notes])


# §8 B-7：印のある戦闘は版8で、読み込むと同じ C++ の刻みに1回だけ動く。印の無い戦闘は今の版。壊れた欄は拒否。
func _file_save() -> void:
	var plain: RecordingSim = _battle("local x = 1", RECORD_LUA)
	var sim: RecordingSim = _battle("local x = 1", RECORD_LUA)
	if not _check(plain.prepare_checkpoint() and sim.prepare_checkpoint(), "途中保存の準備"):
		return
	_steps(plain, 20)
	var plain_bytes := plain.capture_checkpoint()
	var plain_state: Dictionary = bytes_to_var(plain_bytes.slice(0, plain_bytes.size() - 32))
	_check(plain_state.version < 8 and not plain_state.has("timers") and not plain_state.has("timer_seq"),
		"印の無い戦闘は今の版のまま（版 %d）" % plain_state.version)
	var old_reader: RecordingSim = _battle("local x = 1", RECORD_LUA)
	_check(old_reader.prepare_checkpoint() and old_reader.restore_checkpoint(plain_bytes) and old_reader.native_tick == 20
		and old_reader._timers.is_empty(), "今の版の保存を読める（%s）" % old_reader.checkpoint_problem)
	var archer := _leader(sim, 0)
	var dummy := _leader(sim, 1)
	var skill := _skill_id(sim, archer)
	_steps(sim, 20)
	sim._timers.put(dummy, "warm", 25, archer, skill, sim.utype[archer])
	sim._timers.put(dummy, "boom", 60, archer, skill, sim.utype[archer])
	sim._timers.put(_leader(sim, 4), "boom", 60, archer, skill, sim.utype[archer])
	_steps(sim, 10)
	_check(_names(sim.notes) == ["warm"], "保存の前に1つ動いた")
	var bytes := sim.capture_checkpoint()
	var state: Dictionary = bytes_to_var(bytes.slice(0, bytes.size() - 32))
	_check(state.version == 8 and state.timers.size() == 2 and state.timer_seq == 3 and int(state.timers[0].seq) == 1,
		"印のある戦闘は版8で、印と通し番号を入れる（%s）" % [state.get("timers")])
	var loaded: RecordingSim = _battle("local x = 1", RECORD_LUA)
	if not _check(loaded.prepare_checkpoint() and loaded.restore_checkpoint(bytes) and loaded.native_tick == 30
			and loaded._timers.list == sim._timers.list and loaded._timers.seq == 3,
			"版8を読むと印が戻る（%s）" % loaded.checkpoint_problem):
		return
	sim.notes.clear()
	_advance_to(sim, 80)
	_advance_to(loaded, 80)
	_check(sim.notes.size() == 2 and loaded.notes == sim.notes and int(loaded.notes[0][0]) == 60,
		"読み込んだ戦闘でも同じ C++ の刻みに1回だけ動く（%s／%s）" % [loaded.notes, sim.notes])
	var bad_cases := {
		"範囲外のユニット": func(s: Dictionary) -> void: s.timers[0].unit = 999,
		"範囲外の付けた人": func(s: Dictionary) -> void: s.timers[0].source = -1,
		"通し番号の重なり": func(s: Dictionary) -> void: s.timers[1].seq = s.timers[0].seq,
		"通し番号が次の番号以上": func(s: Dictionary) -> void: s.timer_seq = 2,
		"0以下の刻み": func(s: Dictionary) -> void: s.timers[0].at = 0,
		"知らない技": func(s: Dictionary) -> void: s.timers[0].skill = "unknown_skill",
		"空の名前": func(s: Dictionary) -> void: s.timers[0].name = "",
		"同じ印の重なり": func(s: Dictionary) -> void: s.timers[1].unit = s.timers[0].unit,
		"版8でないのに印": func(s: Dictionary) -> void: s.version = 7,
		"通し番号の欠け": func(s: Dictionary) -> void: s.erase("timer_seq"),
		"257件": _too_many,
	}
	for label: String in bad_cases:
		var damaged: Dictionary = state.duplicate(true)
		(bad_cases[label] as Callable).call(damaged)
		var bad := var_to_bytes(damaged)
		bad.append_array(Sim._checkpoint_hash(bad))
		var other: RecordingSim = _battle("local x = 1", RECORD_LUA)
		other.prepare_checkpoint()
		_check(not other.restore_checkpoint(bad) and other.native_tick == 0 and other._timers.is_empty(),
			"壊れた印の欄（%s）は拒否（%s）" % [label, other.checkpoint_problem])


# 同じ at の印を65件付け、64件動いた刻みの後に保存→読み込み→次の刻みで残り1件が動く（合計65件が1回ずつ）。
func _same_at_save() -> void:
	var sim: RecordingSim = _battle("local x = 1", RECORD_LUA)
	if not _check(sim.prepare_checkpoint(), "同じ時刻の印：途中保存の準備"):
		return
	var archer := _leader(sim, 0)
	var dummy := _leader(sim, 1)
	var skill := _skill_id(sim, archer)
	_steps(sim, 3)
	var at := sim.native_tick + 1
	for i in 65:
		sim._timers.put(dummy, "s%02d" % i, at, archer, skill, sim.utype[archer])
	sim.step()
	var first := sim.notes.size()
	_check(sim.native_tick == at and first == 64 and sim._timers.size() == 1, "1刻み目は64件で、1件が過ぎたまま残る（%d 件）" % first)
	var bytes := sim.capture_checkpoint()
	var loaded: RecordingSim = _battle("local x = 1", RECORD_LUA)
	if not _check(loaded.prepare_checkpoint() and loaded.restore_checkpoint(bytes) and loaded._timers.size() == 1,
			"at が保存時の刻み以下の印が残る保存も読める（%s）" % loaded.checkpoint_problem):
		return
	loaded.step()
	var seen := {}
	for note: Array in sim.notes + loaded.notes:
		seen[String(note[1]).split("|")[0]] = int(seen.get(String(note[1]).split("|")[0], 0)) + 1
	_check(loaded.notes.size() == 1 and seen.size() == 65 and not seen.values().has(2) and loaded._timers.is_empty(),
		"読み込み後の次の刻みで残りが動き、65件がちょうど1回ずつ動く（%d 件）" % seen.size())


# 257件の印の欄を作る（壊れた保存の試験）。
func _too_many(state: Dictionary) -> void:
	var rows: Array = []
	for i in 257:
		rows.append({"unit": 1, "name": "m%d" % i, "at": 100, "source": 0, "skill": state.timers[0].skill, "seq": i})
	state.timers = rows
	state.timer_seq = 257


# §8 B-8：印が無い戦闘は、timer_lua を書いた技があっても計算の結果が同じ（照合値は check_strategy で確かめる）。
func _no_timer_same() -> void:
	var with_lua: RecordingSim = _battle("local x = 1", RECORD_LUA)
	var without: RecordingSim = _battle("local x = 1", "")
	_steps(with_lua, 200)
	_steps(without, 200)
	_check(with_lua._timers.is_empty() and with_lua.checksum() == without.checksum()
		and with_lua.native.get_hp() == without.native.get_hp(), "印が無ければ timer_lua の有無で戦闘の結果は変わらない")


# #1489：人材の技（leader_skill）に付けた timer_lua が動く。途中保存→読み込みでも動く。
#   印は型番号 type を持ち、type が skill と食い違う保存は拒否。type の無い版8の行は skill から補って読める。
func _leader_skill_timer() -> void:
	var on_hit := "local t = hit_target()\nif timer_left(t, \"done\") == nil then\n" \
		+ "    timer_set_after(t, \"fuse\", 1)\n    timer_set(t, \"done\", timer_now() + %d)\nend" % (3600 * int(data.rules.tick_rate))
	var skill := Skill.homing_shot("印の人材技").merged({"on_hit_lua": on_hit,
		"timer_lua": "if timer_name() == \"fuse\" then " + RECORD_LUA + " end"}, true)
	var sim: RecordingSim = _battle("local x = 1", "", null, skill)
	if not _check(sim.prepare_checkpoint(), "人材の技の印：途中保存の準備"):
		return
	var archer := _leader(sim, 0)
	var dummy := _leader(sim, 1)
	var type_number: int = sim.utype[archer]
	_check(sim.type_ids[type_number] == "rt_archer" and sim.type_ids.find("rt_archer") != type_number,
		"人材の技の型は元の兵種と同じIDで別の番号（%d／%d）" % [type_number, sim.type_ids.find("rt_archer")])
	while sim._timers.find(dummy, "fuse") < 0 and sim.native_tick < 900 and sim.winner == -1:
		sim.step()
	var index := sim._timers.find(dummy, "fuse")
	if not _check(index >= 0, "人材の技の命中で印が付く"):
		return
	var row: Dictionary = sim._timers.list[index]
	_check(int(row.type) == type_number and String(row.skill) == "rt_archer",
		"印は人材の技の型番号を持つ（%s）" % [row])
	var bytes := sim.capture_checkpoint()
	var state: Dictionary = bytes_to_var(bytes.slice(0, bytes.size() - 32))
	_check(state.version == 8 and state.timers.all(func(saved: Dictionary) -> bool: return saved.has("type")),
		"版8の印の行に type を書く（%s）" % [state.get("timers")])
	var fuse_at := int(row.at)
	sim.notes.clear()
	_advance_to(sim, fuse_at + 5)
	var fired := sim.notes.filter(func(note: Array) -> bool: return String(note[1]).begins_with("fuse|"))
	_check(fired.size() == 1 and int(fired[0][0]) == fuse_at,
		"人材の技に付けた timer_lua が時刻に1回動く（%s）" % [sim.notes])
	var loaded: RecordingSim = _battle("local x = 1", "", null, skill)
	if not _check(loaded.prepare_checkpoint() and loaded.restore_checkpoint(bytes)
			and loaded._timers.list == _rows_before(state), "人材の技の印のある保存を読める（%s）" % loaded.checkpoint_problem):
		return
	_advance_to(loaded, fuse_at + 5)
	var loaded_fired := loaded.notes.filter(func(note: Array) -> bool: return String(note[1]).begins_with("fuse|"))
	_check(loaded_fired.size() == 1 and int(loaded_fired[0][0]) == fuse_at,
		"読み込んだ戦闘でも人材の技の timer_lua が同じ刻みに動く（%s）" % [loaded.notes])
	# type が skill と食い違う・範囲外・整数でない保存は拒否。
	var other_type: int = sim.utype[dummy]
	var bad_cases := {
		"別の型の番号": func(s: Dictionary) -> void: s.timers[0].type = other_type,
		"範囲外の番号": func(s: Dictionary) -> void: s.timers[0].type = sim.type_ids.size(),
		"負の番号": func(s: Dictionary) -> void: s.timers[0].type = -1,
		"整数でない番号": func(s: Dictionary) -> void: s.timers[0].type = float(type_number),
		"余計な欄": func(s: Dictionary) -> void: s.timers[0].extra = 1,
	}
	for label: String in bad_cases:
		var damaged: Dictionary = state.duplicate(true)
		(bad_cases[label] as Callable).call(damaged)
		var bad := var_to_bytes(damaged)
		bad.append_array(Sim._checkpoint_hash(bad))
		var reader: RecordingSim = _battle("local x = 1", "", null, skill)
		reader.prepare_checkpoint()
		_check(not reader.restore_checkpoint(bad) and reader.native_tick == 0 and reader._timers.is_empty(),
			"type が skill と食い違う印の欄（%s）は拒否（%s）" % [label, reader.checkpoint_problem])
	_old_rows_without_type()


# 保存した印の行（seq の順）を、読み込み後の list と比べられる形にする。
func _rows_before(state: Dictionary) -> Array:
	var rows: Array = []
	for saved: Dictionary in state.timers:
		rows.append(saved.duplicate())
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a.seq) < int(b.seq))
	return rows


# type の無い版8の行（#1489 より前の保存）も読め、skill の型番号で補って時刻に動く。
func _old_rows_without_type() -> void:
	var sim: RecordingSim = _battle("local x = 1", RECORD_LUA)
	if not _check(sim.prepare_checkpoint(), "type の無い行：途中保存の準備"):
		return
	var archer := _leader(sim, 0)
	var dummy := _leader(sim, 1)
	_steps(sim, 20)
	sim._timers.put(dummy, "boom", 40, archer, _skill_id(sim, archer), sim.utype[archer])
	var bytes := sim.capture_checkpoint()
	var state: Dictionary = bytes_to_var(bytes.slice(0, bytes.size() - 32))
	for saved: Dictionary in state.timers:
		saved.erase("type")
	var old := var_to_bytes(state)
	old.append_array(Sim._checkpoint_hash(old))
	var loaded: RecordingSim = _battle("local x = 1", RECORD_LUA)
	if not _check(loaded.prepare_checkpoint() and loaded.restore_checkpoint(old) and loaded._timers.size() == 1
			and int(loaded._timers.list[0].type) == sim.utype[archer],
			"type の無い版8の行も読め、skill の型番号で補う（%s）" % loaded.checkpoint_problem):
		return
	_advance_to(loaded, 45)
	_check(_names(loaded.notes) == ["boom"] and int(loaded.notes[0][0]) == 40, "補った印も時刻に動く（%s）" % [loaded.notes])
