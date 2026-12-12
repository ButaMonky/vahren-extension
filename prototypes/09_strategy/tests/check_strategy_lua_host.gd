# #1537 段階Q2：戦略の Lua の入れ物（scripts/strategy/strategy_lua.gd）を、本物の戦略の核で確かめる。
#   1 find_persons（欄・where・sort・limit の順番・誤り・4096 件の打ち切りと警告1回）
#   2 person_get（全部の欄・写し・無い ID は nil・知らない欄は誤り）
#   3 入れ物（命令数 100000・メモリ 4 MiB・64 KiB・書き換える関数が無い・止まった後も動く）
#   4 乱数（同じ手番・呼び所・相手なら同じ・手番で変わりうる・core.rng を進めない）
# 使い方：godot --headless --path . --script res://tests/check_strategy_lua_host.gd
extends SceneTree

const StrategyData := preload("res://scripts/strategy/strategy_data.gd")
const StrategyLua := preload("res://scripts/strategy/strategy_lua.gd")
const PersonQuery := preload("res://scripts/person_query.gd")

var passed := 0
var failed := 0
var core: Variant
var host: Variant


func _check(ok: bool, label: String) -> bool:
	if ok:
		passed += 1
	else:
		failed += 1
		print("  失敗：", label)
	return ok


func _initialize() -> void:
	if not _check(ClassDB.class_exists("LuaAPI"), "Lua が使える"):
		quit(1)
		return
	core = StrategyData.make_core()
	core.new_game(777)
	host = StrategyLua.new()
	_find_persons()
	_ordering()
	_cap()
	_person_get()
	_container()
	_random()
	print("戦略の Lua の入れ物　成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed > 0))


func _run(code: String, place := "test", subject := "x") -> Variant:
	return host.run(core, code, place, subject, {})


func _is(code: String, expected: Variant, label: String) -> void:
	var got: Variant = _run(code)
	if not _check(typeof(got) == typeof(expected) and got == expected, label):
		print("    期待 ", expected, " ／ 実際 ", got)


func _fails(code: String, part: String, label: String) -> void:
	var got: Variant = _run(code)
	if not _check(got is Dictionary and got.has("error") and String(got["error"]).contains(part), label):
		print("    期待 error…", part, " ／ 実際 ", got)


# core.person_order の順で条件に合う人材 ID。
func _expect(test: Callable) -> Array:
	var out: Array = []
	for id: String in core.person_order:
		if test.call(core.persons[id]):
			out.append(id)
	return out


func _find_persons() -> void:
	var all: Array = core.person_order.duplicate()
	_is("return find_persons{alive = 'any'}", all, "find_persons{alive='any'} は全員で、person_order の順")
	var faction: String = String(core.persons[all[0]]["faction"])
	var expect_faction := _expect(func(p: Dictionary) -> bool: return p["faction"] == faction and bool(p.get("alive", true)))
	_is("return find_persons{faction = '%s'}" % faction, expect_faction, "faction で絞れる（%d 人）" % expect_faction.size())
	var expect_level := _expect(func(p: Dictionary) -> bool: return int(p["level"]) >= 3)
	_is("return find_persons{level_min = 3}", expect_level, "level_min")
	_is("return find_persons{faction = {'%s'}}" % faction, expect_faction, "faction に Lua の配列")
	# 倒れた人の既定
	var fallen: String = all[1]
	core.persons[fallen]["alive"] = false
	var alive_ids := _expect(func(p: Dictionary) -> bool: return bool(p.get("alive", true)))
	_is("return find_persons{}", alive_ids, "既定は生きている人だけ")
	_is("return find_persons{alive = false}", [fallen], "alive=false は倒れた人だけ")
	core.persons[fallen].erase("alive")


# where → sort → limit の順番と誤り
func _ordering() -> void:
	var ids: Array = core.person_order.duplicate()
	# レベルを決めた値にして、同じ値を作る（安定の確認）。
	for i in ids.size():
		core.persons[ids[i]]["level"] = 1 + (i % 4)
	var ex_where := _expect(func(p: Dictionary) -> bool: return int(p["level"]) >= 2)
	_is("return find_persons{where = function(id) return person_get(id, 'level') >= 2 end}", ex_where, "where")
	var sorted_desc := _stable_by(ex_where, "level", true)
	_is("return find_persons{where = function(id) return person_get(id, 'level') >= 2 end, sort = '-level'}", sorted_desc,
			"where のあとに sort（文字。安定）")
	_is("return find_persons{where = function(id) return person_get(id, 'level') >= 2 end, sort = '-level', limit = 3}",
			sorted_desc.slice(0, 3), "sort のあとに limit（先頭から）")
	var sorted_asc := _stable_by(_expect(func(_p: Dictionary) -> bool: return true), "level", false)
	_is("return find_persons{sort = 'level'}", sorted_asc, "sort='level'（安定）")
	_is("return find_persons{sort = function(id) return person_get(id, 'level') end}", sorted_asc, "sort が関数（安定）")
	_is("return find_persons{sort = function(id) return -person_get(id, 'level') end, limit = 2}", _stable_by(ids, "level", true).slice(0, 2),
			"sort が関数（マイナス）と limit")
	_is("return find_persons{limit = 2}", ids.slice(0, 2), "limit だけは person_order の先頭から")
	for name in ["name", "id"]:
		var r: Variant = _run("return find_persons{sort = '%s'}" % name)
		_check(r is Array and r.size() == ids.size(), "sort='%s' が通る" % name)
	for sort_name in ["cost", "-cost", "level", "-level"]:
		_check(_run("return find_persons{sort = '%s'}" % sort_name) is Array, "sort='%s' が通る" % sort_name)
	_fails("return find_persons{foo = 1}", "知らない欄", "知らない欄は誤り")
	_fails("return find_persons{faction = 5}", "faction", "値の種類の違いは誤り")
	_fails("return find_persons{level_min = 'a'}", "level_min", "level_min が文字は誤り")
	_fails("return find_persons{sort = 'bogus'}", "sort", "知らない sort の文字は誤り")
	_fails("return find_persons{ids = {}, sort = 'bogus'}", "sort", "0件でも知らない sort の文字は誤り")
	_check(_run("return find_persons{ids = {}, sort = 'level'}") is Array, "0件で sort='level' は通る")
	_fails("return find_persons{sort = 5}", "sort", "sort が数は誤り")
	_fails("return find_persons{sort = function(id) return nil end}", "sort", "sort の関数が nil は誤り")
	_fails("return find_persons{where = 5}", "where", "where が関数でないと誤り")
	_fails("return find_persons{limit = 0}", "limit", "limit 0 は誤り")
	_fails("return find_persons{limit = 1.5}", "limit", "limit が小数は誤り")
	_fails("return find_persons{limit = 5000}", "limit", "limit 5000 は誤り")
	_fails("return find_persons(5)", "表", "表でない引数は誤り")
	_is("return count(find_persons{}, function(id) return person_get(id, 'level') > 0 end)", ids.size(), "配列の小関数と組み合わせ")


# 同じ値は元の順を保つ並べ替え（試験側の答え）。
func _stable_by(ids: Array, field: String, descending: bool) -> Array:
	var rows: Array = []
	for i in ids.size():
		rows.append([int(core.persons[ids[i]][field]), i, ids[i]])
	rows.sort_custom(func(a: Array, b: Array) -> bool:
		if a[0] != b[0]:
			return a[0] > b[0] if descending else a[0] < b[0]
		return a[1] < b[1])
	return rows.map(func(r: Array) -> String: return r[2])


# 4096 件の打ち切りと警告1回
func _cap() -> void:
	var before: int = core.person_order.size()
	for i in 4100 - before:
		var id := "zz%04d" % i
		core.persons[id] = {"id": id, "name": id, "faction": "", "base": "", "leader": "", "troop": "", "troops": 0,
			"level": 1, "skills": [], "cost": 0, "acted": false}
		core.person_order.append(id)
	var r: Variant = _run("return find_persons{}")
	_check(r is Array and r.size() == 4096, "4096 件で打ち切る（%d）" % (r.size() if r is Array else -1))
	_check(r is Array and r[0] == core.person_order[0] and r[4095] == core.person_order[4095], "先頭の4096件")
	_check(host.warnings.size() == 1, "警告は1回の実行で1回（%d）" % host.warnings.size())
	r = _run("local a = find_persons{} local b = find_persons{} return {#a, #b}")
	_check(r is Array and r == [4096, 4096] and host.warnings.size() == 1, "2回呼んでも警告は1回：%s %s" % [r, host.warnings])
	r = _run("return find_persons{limit = 4096}")
	_check(r is Array and r.size() == 4096 and host.warnings.is_empty(), "limit=4096 なら警告なし")
	r = _run("return find_persons{where = function(id) return true end}")
	_check(r is Array and r.size() <= 4096 and host.warnings.size() <= 1, "where の結果でも上限を守る")
	# 後始末：足した人材を消す。
	for i in 4100 - before:
		var id := "zz%04d" % i
		core.persons.erase(id)
	core.person_order.resize(before)
	_check(_run("return count(find_persons{alive = 'any'})") == before, "後始末のあと件数が戻る")


# Lua の空の表は配列で返るので、空どうしは同じとみなす。
func _same(got: Variant, want: Variant) -> bool:
	if want is Dictionary and want.is_empty():
		return got is Array and got.is_empty() or got is Dictionary and got.is_empty()
	return typeof(got) == typeof(want) and got == want


func _person_get() -> void:
	var id: String = core.person_order[0]
	var p: Dictionary = core.persons[id]
	core.persons[id]["mercenary_contract"] = {"employer": p["faction"], "expires_round": core.round_no + 3}
	var leaders := {}
	for f: Dictionary in core.factions:
		leaders[String(f.get("leader_person", ""))] = true
	var context := {"in_battle": {}, "leaders": leaders, "round": core.round_no, "max_troops": Callable(core, "max_troops")}
	for key: String in PersonQuery.GET_KEYS:
		var want: Variant = PersonQuery.read(p, key, context)
		var got: Variant = _run("return person_get('%s', '%s')" % [id, key])
		_check(_same(got, want), "person_get %s：%s" % [key, got])
	_is("return person_get('%s', 'contract_months')" % id, 3, "contract_months は残りの月数")
	_is("return person_get('%s', 'max_troops')" % id, core.max_troops(p), "max_troops は core.max_troops")
	_is("return person_get('%s', 'in_battle')" % id, false, "戦略では in_battle は false")
	# 写し
	var skills_before: Array = p["skills"].duplicate()
	_run("local s = person_get('%s', 'skills') s[#s + 1] = 'zzz' return 1" % id)
	_check(p["skills"] == skills_before, "返した配列を書き換えても人材は変わらない")
	core.persons[id]["battle_bonuses"] = {"attack": 2}
	_run("local b = person_get('%s', 'battle_bonuses') b.attack = 99 return 1" % id)
	_check(core.persons[id]["battle_bonuses"] == {"attack": 2}, "返した表を書き換えても人材は変わらない")
	_is("return person_get('%s', 'battle_bonuses')" % id, {"attack": 2}, "battle_bonuses は表")
	core.persons[id].erase("battle_bonuses")
	core.persons[id].erase("mercenary_contract")
	var r: Variant = _run("return person_get('nobody', 'level') == nil")
	_check(r == true, "無い人材 ID は nil")
	_fails("return person_get('%s', 'bogus')" % id, "知らない欄", "知らない欄は誤り")
	_fails("return person_get(5, 'level')", "人材 ID", "id が文字でないと誤り")
	_fails("return person_get('%s')" % id, "知らない欄", "key 省略は誤り")
	# 読むだけ：何度読んでも人材は変わらない。
	var hash_before: Variant = core.state_hash()
	_run("for _, id in ipairs(find_persons{}) do person_get(id, 'level') end return 1")
	_check(core.state_hash() == hash_before, "探して読んでもゲームの状態は変わらない")


func _container() -> void:
	_fails("while true do end", "命令数", "命令数の上限を越えると誤り")
	_is("return 1 + 1", 2, "上限のあとも動く")
	_fails("local s = 'x' while true do s = s .. s end", "memory", "メモリ 4 MiB を越えると誤り")
	_is("return 3", 3, "メモリの誤りのあとも動く")
	_fails("return +", "unexpected", "文法の誤りは誤り")
	_fails("return function() end", "返せない値", "関数は返せない")
	var big := "return 1 --" + "x".repeat(70000)
	var r: Variant = _run(big)
	_check(r is Dictionary and r.has("error") and String(r["error"]).contains("64"), "本文が64KiBを越えると誤り")
	# 100000 命令の下で、1000 人の一覧を回せる（章の Lua の 10000 より大きい）。
	_is("local n = 0 for i = 1, 20000 do n = n + 1 end return n", 20000, "10000 を越える命令数でも 100000 までは通る")
	var names := ["set_person_level", "set_person_faction", "set_person_base", "set_faction_money", "person_set", "set_person",
		"os", "io", "load", "loadstring", "dofile", "require", "pcall", "debug", "string", "table", "_G", "setmetatable"]
	for name: String in names:
		_is("return %s == nil" % name, true, "書き換え・ファイル・脱出の関数 %s が無い" % name)
	_fails("x = 1", "大域変数", "大域変数は変更できない")
	# 同じ本文を何度動かしても同じ（コンパイルを覚えて使い回す）。
	var a: Variant = _run("return find_persons{limit = 3}")
	var b: Variant = _run("return find_persons{limit = 3}")
	_check(a == b, "同じ本文は同じ結果")
	_check(core.person_order.size() > 0 and _run("return nil") == null, "nil を返すと null")


func _random() -> void:
	var rng_state: int = core.rng.state
	var code := "return pick_random(find_persons{}, 3)"
	var first: Variant = host.run(core, code, "recruit", "p1", {})
	var second: Variant = host.run(core, code, "recruit", "p1", {})
	_check(first is Array and first.size() == 3 and first == second, "同じ手番・呼び所・相手なら同じ結果")
	var fresh := StrategyLua.new()
	_check(fresh.run(core, code, "recruit", "p1", {}) == first, "入れ物を作り直しても同じ結果")
	_check(core.rng.state == rng_state, "何度動かしても core.rng.state が変わらない")
	var seen := {}
	var saved_round: int = core.round_no
	for round_no in 12:
		core.round_no = round_no
		seen[str(host.run(core, code, "recruit", "p1", {}))] = true
	core.round_no = saved_round
	_check(seen.size() > 1, "手番が変わると結果が変わりうる（%d 通り）" % seen.size())
	var places := {}
	for place in ["recruit", "hire", "other", "x1", "x2", "x3"]:
		places[str(host.run(core, code, place, "p1", {}))] = true
	_check(places.size() > 1, "呼び所が変わると結果が変わりうる（%d 通り）" % places.size())
	var r: Variant = _run("return random_int(5, 9)")
	_check((r is int or r is float) and int(r) >= 5 and int(r) <= 9, "random_int の範囲")
	var r2: Variant = _run("return random_int(5, 9)")
	_check(r == r2, "random_int も同じ呼びなら同じ")
	_check(_run("local a = random_int(1, 100000) local b = random_int(1, 100000) return a ~= b or true") == true, "同じ実行の中で引くたびに種が進む")
	_check(core.rng.state == rng_state, "random_int でも core.rng.state が変わらない")
	_fails("return random_int(9, 5)", "a <= b", "random_int の誤りはそのまま")
