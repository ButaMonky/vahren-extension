# Lua の体力の変更 unit_damage・unit_heal（#1468 段階D、docs/codex/tasks/BATTLE-REWIND-PARTS.md §1.5・§2.2、§8 D の 3〜6）を、
#   画面なしで確かめる。固定の量・0 で倒れる・表示の体力の写し・経験値（普通の命中と同じ数え方、同じ陣営なし、召喚物は本人）・
#   同じ刻みの後の命中の Lua・回復は最大で止まり倒れた人は生き返らない・持ち主を倒すと同じ刻みの最後に巻き戻る・誤り・古いライブラリ。
# 使い方：godot --headless --path . --script res://tests/check_lua_unit_hp.gd
extends SceneTree

const Loader := preload("res://scripts/data_loader.gd")
const Map := preload("res://scripts/battle_map.gd")
const Sim := preload("res://scripts/battle_sim.gd")
const Growth := preload("res://scripts/growth.gd")
const EffectData := preload("res://scripts/effect_data.gd")
const HitLua := preload("res://scripts/skill_hit_lua.gd")
const BattleGrowth := preload("res://scripts/battle_growth.gd")
const NO_LEVEL := {"exp": 100000000, "exp_mul": 1.0, "level_max": 7}


# 命中時の Lua が exp_earned_by(…, "N|…") で残した文字を記録する差し替え（Lua の中に記録の関数は置かないため）。
class NoteSim extends "res://scripts/battle_sim.gd":
	var notes: Array = []

	func _hit_lua_read(what: Variant, unit_value: Variant, extra: Variant) -> Variant:
		if String(what) == "exp_earned" and extra is String and String(extra).begins_with("N|"):
			notes.append([native_tick, String(extra)])
			return 0.0
		return super(what, unit_value, extra)


var passed := 0
var failed := 0
var data := {}
var effects := {}


func _initialize() -> void:
	if _check(ClassDB.class_has_method("BattleNative", "adjust_unit_hp") and ClassDB.class_exists("LuaAPI"),
			"戦闘コアに体力の変更（段階A）と Lua がある"):
		data = Loader.load_all()
		effects = EffectData.effects_v2(data.effects)
		_lua_requests()
		_damage()
		_damage_exp()
		_same_side_and_summon()
		_later_hit_lua()
		_heal()
		_holder_rewind()
		_old_library()
	print("Lua の体力　成功 %d、失敗 %d" % [passed, failed])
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
	units["hp_dummy"] = data.units.soldier.merged({"name": "的", "hp": 100000, "atk": 0, "speed": 0.0}, true)
	units["hp_small"] = data.units.soldier.merged({"name": "小さな的", "hp": 300, "atk": 0, "speed": 0.0}, true)
	units["hp_archer"] = data.units.archer.merged({"name": "体力の弓", "hp": 1000, "speed": 0.0,
		"homing_shot": {"speed": 3.0, "distance": 8.0}}, true)
	units.merge(extra, true)
	return units


# 部隊の並び [兵種, 陣営, x, y]。自動の作戦は止め、全員その場に留まる。成長（経験値）は有効。
func _battle(rows: Array, units: Dictionary, sim: Sim = null) -> Sim:
	var map := Map.new()
	map.setup(Map.blank_dict(28, 24), data.terrains, data.rules, data.objects)
	var squads: Array = []
	var owners: Array = []
	for i in rows.size():
		var row: Array = rows[i]
		squads.append({"team": row[1], "leader": row[0], "x": row[2], "y": row[3], "facing": [1, 0], "hold": true, "troops": []})
		owners.append("hp_person_%d" % i)
	var stage := {"_owners": owners, "_attack_team": 0, "squads": squads, "_growth_rules": Growth.rules_with(NO_LEVEL),
		"_growth_on": true}
	var rules: Dictionary = data.rules.duplicate(true)
	rules["time_limit_sec"] = 300
	if sim == null:
		sim = Sim.new()
	sim.setup(map, stage, units, rules, 43, [], effects, data.move_types)
	sim.set_auto(0, false)
	sim.set_auto(1, false)
	return sim


func _leader(sim: Sim, slot: int) -> int:
	return sim.squad_leader[sim.stage_squad_ids[slot]]


# 0 弓（陣営0）、1 大きな的（陣営1）、2 小さな的（陣営1）、3 小さな味方（陣営0）、4・5 見張り（勝敗が決まらないため）。
func _field() -> Sim:
	return _battle([["hp_archer", 0, 5.5, 5.5], ["hp_dummy", 1, 20.5, 5.5], ["hp_small", 1, 20.5, 8.5],
		["hp_small", 0, 5.5, 8.5], ["hp_dummy", 0, 2.5, 20.5], ["hp_dummy", 1, 25.5, 20.5]], _types())


# 戦場の Lua を1回動かして、要求を戦闘側の順番（§2.2）で適用する。問題の文を返す（正常なら空）。
func _run_lua(sim: Sim, source: String, attacker: int, target: int, raised: Array = []) -> String:
	var hit := HitLua.new()
	hit.compile("run", source)
	var result := hit.evaluate("run", 0.0, sim.tick, sim._skill_hit_effects, attacker, target, sim._hit_lua_read,
		sim._lua_context("hit"))
	if String(result.problem).is_empty():
		sim._apply_lua_result(result, attacker, target, sim.utype[attacker], raised)
	return String(result.problem)


# 要求の形・量の範囲・上限（§1.5・§1.0）。
func _lua_requests() -> void:
	var hit := HitLua.new()
	hit.compile("rows", "unit_damage(2, 120)\nunit_heal(3, 0.5)\nunit_damage(2, 0)")
	var rows := hit.evaluate("rows", 0.0, 0, [], 0, 1)
	_check(String(rows.problem).is_empty() and rows.get("hp") == [["damage", 2, 120.0], ["heal", 3, 0.5], ["damage", 2, 0.0]],
		"unit_damage・unit_heal は書いた順の要求になる（%s）" % [rows.get("hp")])
	hit.compile("none", "local x = 1")
	_check(not hit.evaluate("none", 0.0, 0, [], 0, 1).has("hp"), "体力の要求が無ければ欄は無い（今までと同じ形）")
	for source: String in ["unit_damage(1, -1)", "unit_damage(1, 100000)", "unit_heal(1, 0/0)", "unit_heal(1, 1/0)",
			"unit_damage(1, \"5\")", "unit_damage(1)"]:
		hit.compile(source, source)
		var result := hit.evaluate(source, 0.0, 0, [], 0, 1)
		_check(String(result.problem).contains("体力の量は0から99999までの数にしてください") and not result.has("hp"),
			"量の誤りはエラー：%s（%s）" % [source, result.problem])
	hit.compile("unit", "unit_heal(-1, 5)")
	_check(String(hit.evaluate("unit", 0.0, 0, [], 0, 1).problem).contains("ユニット番号"), "ユニット番号の誤りはエラー")
	hit.compile("ok", "for i = 1, 64 do unit_damage(1, 99999) end")
	_check(hit.evaluate("ok", 0.0, 0, [], 0, 1).get("hp", []).size() == 64, "体力の要求は64件まで出せる（99999 まで書ける）")
	hit.compile("over", "for i = 1, 33 do unit_damage(1, 1) unit_heal(1, 1) end")
	var over := hit.evaluate("over", 0.0, 0, [], 0, 1)
	_check(String(over.problem).contains("64件") and not over.has("hp"), "65件目の体力の要求はエラー（%s）" % over.problem)


# §8 D-3：固定の量（守り・耐性を無視）で減り、表示の体力（hp の写し）も変わる。0 で倒れ、倒れた知らせが C++ に出る。
func _damage() -> void:
	var sim := _field()
	sim.step()
	var archer := _leader(sim, 0)
	var big := _leader(sim, 1)
	var small := _leader(sim, 2)
	var before := sim.hp[big]
	var problem := _run_lua(sim, "unit_damage(%d, 120)" % big, archer, big)
	_check(problem.is_empty() and is_equal_approx(sim.native.get_hp()[big], before - 120.0) and sim.hp[big] == sim.native.get_hp()[big]
		and sim.alive[big] == 1, "固定の量 120 だけ減り、表示の体力（hp）も同じ値になる（%s → %s）" % [before, sim.hp[big]])
	_run_lua(sim, "unit_damage(%d, 0)" % big, archer, big)
	_check(is_equal_approx(sim.hp[big], before - 120.0), "量 0 は何もしない")
	_run_lua(sim, "unit_damage(%d, 300)" % small, archer, small)
	_check(sim.alive[small] == 0 and sim.hp[small] == 0.0 and sim.native.get_alive()[small] == 0, "体力が 0 になったら倒れる")
	var ev: PackedFloat32Array = sim.native.get_events()
	var deaths := 0
	for k in range(0, ev.size(), 5):
		if int(ev[k]) == 1 and int(ev[k + 1]) == small:
			deaths += 1
	_check(deaths == 1, "倒れた知らせ（EV_DEATH）が同じ刻みの get_events に1つ残る（倒れる絵が出る）")
	_run_lua(sim, "unit_damage(%d, 50)\nunit_damage(%d, 50)" % [small, 9999], archer, small)
	_check(sim.alive[small] == 0 and sim.hp[small] == 0.0, "倒れた人・範囲外への要求は黙って捨てる")
	sim.step()
	_check(sim.winner == -1 and sim.alive[small] == 0, "次の刻みも倒れたまま（勝敗は次の刻みの C++ の計算で見る）")


# §8 D-3：当てた人に命中と撃破の経験値。普通の命中（C++ の命中・撃破の知らせ）と同じ量。
func _damage_exp() -> void:
	var sim := _field()
	var same := _field()
	var archer := _leader(sim, 0)
	var big := _leader(sim, 1)
	var small := _leader(sim, 2)
	var raised: Array = []
	_run_lua(sim, "unit_damage(%d, 120)\nunit_damage(%d, 300)" % [big, small], archer, big, raised)
	# 比べる側：同じ量の普通の命中と撃破の行を、倒れた後の状態で経験値の係に通す。
	same.alive[small] = 0
	same.growth.count_events(PackedFloat32Array([0, archer, big, 1, 120, 0, archer, small, 1, 300, 1, small, 0, 0, 0]), same)
	var got: Dictionary = sim.growth.units[archer].by
	var want: Dictionary = same.growth.units[archer].by
	_check(float(got.get("hit", 0.0)) > 0.0 and float(got.get("kill", 0.0)) > 0.0 and got == want,
		"当てた人の命中・撃破の経験値は普通の命中と同じ（%s／%s）" % [got, want])
	_check(sim.growth.units[big].by == same.growth.units[big].by and float(sim.growth.units[big].by.get("taken", 0.0)) > 0.0,
		"生き残った相手には被弾の経験値（%s）" % [sim.growth.units[big].by])
	_check(sim.growth.units[small].dead and not sim.growth.units[small].by.has("taken"), "倒れた相手は倒れた印が付き、被弾の経験値は無い")


# §8 D-3：同じ陣営なら経験値なし。召喚物の撃破は呼んだ本人に入る（内訳は summon）。
func _same_side_and_summon() -> void:
	var sim := _field()
	var archer := _leader(sim, 0)
	var friend := _leader(sim, 3)
	var before := sim.hp[friend]
	_run_lua(sim, "unit_damage(%d, 100)" % friend, archer, friend)
	_check(is_equal_approx(sim.hp[friend], before - 100.0) and sim.growth.units[archer].by.is_empty()
		and sim.growth.units[friend].by.is_empty(), "同じ陣営へのダメージは効くが、経験値は動かない")
	_run_lua(sim, "unit_damage(%d, 300)" % friend, archer, friend)
	_check(sim.alive[friend] == 0 and sim.growth.units[archer].by.is_empty(), "同じ陣営を倒しても撃破の経験値は無い")
	# 召喚物の扱い：経験値を持たないユニットを、弓の召喚物とみなす（check_growth_lua と同じ作り方）。
	var other := _field()
	var shooter := _leader(other, 0)
	var summon := _leader(other, 4)
	var small := _leader(other, 2)
	other.growth.units.erase(summon)
	other.summon_sources[summon] = shooter
	_run_lua(other, "unit_damage(%d, 300)" % small, summon, small)
	var by: Dictionary = other.growth.units[shooter].by
	_check(other.alive[small] == 0 and float(by.get("summon", 0.0)) > 0.0 and not by.has("kill") and not by.has("hit"),
		"召喚物が倒した経験値は呼んだ本人に入る（内訳 summon）（%s）" % [by])


# §8 D-3：同じ刻みの後の命中の Lua は、unit_damage で倒れた人を倒れたとして扱う。
func _later_hit_lua() -> void:
	var units := _types({"hp_archer": _types().hp_archer.merged({"on_hit_lua":
		"exp_earned_by(hit_attacker(), \"N|\" .. hit_target() .. \"|\" .. tostring(unit_alive(hit_target())))"}, true)})
	var sim := NoteSim.new()
	_battle([["hp_archer", 0, 5.5, 5.5], ["hp_dummy", 1, 20.5, 5.5], ["hp_small", 1, 20.5, 8.5],
		["hp_small", 0, 5.5, 8.5], ["hp_dummy", 0, 2.5, 20.5], ["hp_dummy", 1, 25.5, 20.5]], units, sim)
	var archer := _leader(sim, 0)
	var small := _leader(sim, 2)
	sim.step()
	var raw := PackedFloat32Array([0, archer, small, Sim.HIT_IMPACT_ONLY | 1, 10])
	sim._apply_skill_hit_lua(raw)
	_check(sim.notes.size() == 1 and String(sim.notes[0][1]) == "N|%d|true" % small, "生きている相手には命中時の Lua が動く（%s）" % [sim.notes])
	sim.notes.clear()
	_run_lua(sim, "unit_damage(%d, 99999)\nexp_earned_by(0, \"N|alive|\" .. tostring(unit_alive(%d)))" % [small, small], archer, small)
	_check(sim.notes.size() == 1 and String(sim.notes[0][1]) == "N|alive|true",
		"同じ Lua の中ではまだ生きている（要求は Lua の後に適用）（%s）" % [sim.notes])
	sim.notes.clear()
	sim._apply_skill_hit_lua(raw)
	var hit := HitLua.new()
	hit.compile("read", "exp_add(0, unit_alive(%d) and 1 or 0)\nexp_add(0, unit_hp(%d) == nil and 1 or 0)" % [small, small])
	var read := hit.evaluate("read", 0.0, sim.tick, [], archer, archer, sim._hit_lua_read, sim._lua_context("hit"))
	var values: Array = read.get("exp", []).map(func(row: Array) -> int: return int(row[2]))
	_check(sim.notes.is_empty() and values == [0, 1], "倒した後の命中の Lua は動かず、読み取りも倒れた人として扱う（%s／%s）" % [sim.notes, values])


# §8 D-4：unit_heal は最大で止まり、倒れた人は生き返らない。回復の経験値は回復の技と同じ（味方だけ）。
func _heal() -> void:
	var sim := _field()
	var archer := _leader(sim, 0)
	var friend := _leader(sim, 3)
	var foe := _leader(sim, 1)
	var full := float(sim.max_hp[friend])
	sim.native.adjust_unit_hp(friend, -200.0)
	sim.hp = sim.native.get_hp()
	_run_lua(sim, "unit_heal(%d, 50)" % friend, archer, friend)
	_check(is_equal_approx(sim.hp[friend], full - 150.0) and sim.hp[friend] == sim.native.get_hp()[friend],
		"回復した量だけ増え、表示の体力も変わる（%s）" % sim.hp[friend])
	var healed := float(sim.growth.units[archer].by.get("heal", 0.0))
	_check(is_equal_approx(healed, 50.0 * float(sim.growth.rules.get("exp_heal", 1.0))), "味方の回復は回復の経験値（実際に増えた量）（%s）" % healed)
	_run_lua(sim, "unit_heal(%d, 99999)" % friend, archer, friend)
	var healed_more := float(sim.growth.units[archer].by.get("heal", 0.0)) - healed
	_check(is_equal_approx(sim.hp[friend], full) and is_equal_approx(healed_more, 150.0 * float(sim.growth.rules.get("exp_heal", 1.0))),
		"最大体力で止まり、経験値は増えた分だけ（%s、%s）" % [sim.hp[friend], healed_more])
	var at_full := float(sim.growth.units[archer].by.get("heal", 0.0))
	_run_lua(sim, "unit_heal(%d, 10)" % friend, archer, friend)
	_check(float(sim.growth.units[archer].by.get("heal", 0.0)) == at_full, "満タンの人の回復は経験値なし")
	sim.native.adjust_unit_hp(foe, -500.0)
	sim.hp = sim.native.get_hp()
	var foe_before := sim.hp[foe]
	_run_lua(sim, "unit_heal(%d, 100)" % foe, archer, foe)
	_check(is_equal_approx(sim.hp[foe], foe_before + 100.0) and float(sim.growth.units[archer].by.get("heal", 0.0)) == at_full,
		"敵も回復できるが、経験値は入らない（回復の技は味方にしかかからないため）")
	sim.native.adjust_unit_hp(friend, -10000000.0)
	sim.step()
	_run_lua(sim, "unit_heal(%d, 500)" % friend, archer, friend)
	_check(sim.alive[friend] == 0 and sim.hp[friend] == 0.0 and sim.native.get_hp()[friend] == 0.0, "倒れた人は生き返らない")


# §8 D-5：持ち主を unit_damage（印の Lua）で倒すと、同じ刻みの最後に巻き戻る。
func _holder_rewind() -> void:
	var rows := [["hp_archer", 0, 5.5, 5.5], ["hp_dummy", 1, 8.5, 5.5], ["hp_small", 0, 15.5, 12.5],
		["hp_dummy", 1, 25.5, 2.5], ["hp_dummy", 0, 2.5, 20.5]]
	var probe := _battle(rows, _types())
	var holder := _leader(probe, 2)
	var archer_def: Dictionary = _types().hp_archer.merged({"on_hit_lua": "if not rewind_saved() then rewind_save(%d) end" % holder,
		"timer_lua": "unit_damage(timer_unit(), 99999)"}, true)
	var sim := _battle(rows, _types({"hp_archer": archer_def}))
	var archer := _leader(sim, 0)
	while sim._rewind != null and not sim._rewind.saves.has(archer) and sim.native_tick < 600 and sim.winner == -1:
		sim.step()
	if not _check(sim._rewind != null and sim._rewind.saves.has(archer), "巻き戻し：保存する"):
		return
	var saved_tick := int(sim._rewind.saves[archer].native_tick)
	for i in 30:
		sim.step()
	sim._timers.put(holder, "boom", sim.native_tick + 1, archer, sim.type_ids[sim.utype[archer]], sim.utype[archer])
	sim.view_events.clear()
	sim.step()
	var rewinds := sim.view_events.filter(func(ev: Dictionary) -> bool: return ev.type == "rewind")
	_check(rewinds.size() == 1 and rewinds[0].holder == holder and sim.native_tick == saved_tick and sim.alive[holder] == 1
		and is_equal_approx(sim.hp[holder], float(sim.max_hp[holder])),
		"印の Lua の unit_damage で持ち主が倒れ、同じ刻みの最後に保存の時へ戻る（%s、刻み %d／保存 %d）" % [rewinds, sim.native_tick, saved_tick])


# §8 D-6：段階A のライブラリが無いとき（has_method の結果を false にして真似る）は体力の要求を捨てて警告1回。
func _old_library() -> void:
	var sim := _field()
	var archer := _leader(sim, 0)
	var big := _leader(sim, 1)
	var before := sim.hp[big]
	sim._native_seal_hp = false
	_run_lua(sim, "unit_damage(%d, 120)\nunit_heal(%d, 5)" % [big, archer], archer, big)
	_check(sim._seal_hp_warned and sim.hp[big] == before and sim.native.get_hp()[big] == before and sim.growth.units[archer].by.is_empty(),
		"古いライブラリでは体力の要求を捨てて警告（体力も経験値も変わらない）")
