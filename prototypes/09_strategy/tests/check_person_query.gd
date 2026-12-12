# #1537 段階Q2：人材を探す・読む純粋な関数（scripts/person_query.gd）を、試験用の人材 8 人で確かめる。
#   1 find_persons の欄（1つずつと組み合わせ・既定は生きている人・並びは persons の順） 2 誤り（知らない欄・値の種類）
#   3 sort_ids（文字の指定・安定） 4 read の全部の欄・写し・無い欄 5 snapshot
# 使い方：godot --headless --path . --script res://tests/check_person_query.gd
extends SceneTree

const PersonQuery := preload("res://scripts/person_query.gd")


# 試験用の戦略の核の代わり（snapshot が読む欄だけ）。
class FakeCore extends RefCounted:
	var factions: Array = []
	var person_order: Array[String] = []
	var persons := {}


var passed := 0
var failed := 0
var _persons: Array = []
var _context := {}


func _check(ok: bool, label: String) -> bool:
	if ok:
		passed += 1
	else:
		failed += 1
		print("  失敗：", label)
	return ok


func _p(id: String, name: String, faction: String, base: String, leader: String, troop: String, level: int,
		skills: Array, battle_skill: String, cost: int, extra := {}) -> Dictionary:
	var p := {"id": id, "name": name, "faction": faction, "base": base, "leader": leader, "troop": troop,
		"troops": 5, "level": level, "skills": skills, "battle_skill": battle_skill, "cost": cost, "acted": false}
	p.merge(extra, true)
	return p


func _initialize() -> void:
	_persons = [
		_p("p1", "ann", "red", "b1", "knight", "spear", 12, ["archery"], "", 100),
		_p("p2", "bob", "red", "b1", "archer", "bow", 5, [], "", 50),
		_p("p3", "cat", "red", "b2", "knight", "spear", 20, ["heal"], "slash", 300, {"alive": false}),
		_p("p4", "dan", "blue", "b3", "mage", "staff", 12, [], "fire", 120, {"acted": true}),
		_p("p5", "eve", "", "b1", "knight", "spear", 8, [], "", 80),
		_p("p6", "fay", "blue", "b3", "archer", "bow", 30, ["archery"], "", 400, {"merits": 7, "trust": 3, "money": 50}),
		_p("p7", "gus", "", "b2", "mage", "staff", 1, [], "", 10),
		_p("p8", "hal", "red", "b2", "knight", "bow", 12, [], "", 100, {"acted": true,
			"mercenary_contract": {"employer": "red", "expires_round": 14}, "battle_bonuses": {"attack": 2}}),
	]
	_context = {"in_battle": {"p2": true, "p4": true}, "leaders": {"p3": true, "p6": true}, "round": 10,
		"max_troops": func(p: Dictionary) -> int: return 10 + int(p["level"])}
	_fields()
	_errors()
	_sorting()
	_reading()
	_snapshot()
	print("人材を探す関数　成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed > 0))


func _ids(spec: Dictionary) -> String:
	var r: Variant = PersonQuery.filter(_persons, spec, _context)
	return " ".join(r) if r is Array else "ERR:" + str(r)


func _is(spec: Dictionary, expected: String, label: String) -> void:
	var got := _ids(spec)
	if not _check(got == expected, label):
		print("    期待 ", expected, " ／ 実際 ", got)


# 1 欄1つずつと組み合わせ
func _fields() -> void:
	_is({}, "p1 p2 p4 p5 p6 p7 p8", "既定は生きている人だけ（alive の欄が無ければ生きている）")
	_is({"alive": false}, "p3", "alive=false は倒れた人だけ")
	_is({"alive": "any"}, "p1 p2 p3 p4 p5 p6 p7 p8", "alive=\"any\" は両方")
	_is({"alive": true}, "p1 p2 p4 p5 p6 p7 p8", "alive=true")
	_is({"faction": "red"}, "p1 p2 p8", "faction（文字）")
	_is({"faction": ["blue", "red"]}, "p1 p2 p4 p6 p8", "faction（配列）。並びは persons の順")
	_is({"faction": {1: "red"}}, "p1 p2 p8", "faction（Lua の表＝番号の辞書）")
	_is({"faction": ""}, "p5 p7", "faction=\"\" は在野")
	_is({"base": "b1"}, "p1 p2 p5", "base（文字）")
	_is({"base": ["b2", "b3"]}, "p4 p6 p7 p8", "base（配列）")
	_is({"unit_type": "knight"}, "p1 p5 p8", "unit_type は隊長の兵種")
	_is({"troop": "bow"}, "p2 p6 p8", "troop は連れている兵の兵種")
	_is({"level_min": 12}, "p1 p4 p6 p8", "level_min（両端を含む）")
	_is({"level_max": 5}, "p2 p7", "level_max（両端を含む）")
	_is({"level_min": 8, "level_max": 12}, "p1 p4 p5 p8", "level の範囲")
	_is({"employed": true}, "p1 p2 p4 p6 p8", "employed=true は勢力に仕えている")
	_is({"employed": false}, "p5 p7", "employed=false は在野")
	_is({"in_battle": true}, "p2 p4", "in_battle=true")
	_is({"in_battle": false}, "p1 p5 p6 p7 p8", "in_battle=false")
	_is({"has_skill": "archery"}, "p1 p6", "has_skill（内政の技）")
	_is({"has_skill": "fire"}, "p4", "has_skill（戦闘の技）")
	_is({"has_skill": "heal", "alive": "any"}, "p3", "has_skill と alive の組み合わせ")
	_is({"has_skill": ""}, "", "has_skill が空の文字は誰にも当たらない")
	_is({"faction_leader": true}, "p6", "faction_leader=true（既定で倒れた主は入らない）")
	_is({"faction_leader": true, "alive": "any"}, "p3 p6", "faction_leader と alive=any")
	_is({"faction_leader": false}, "p1 p2 p4 p5 p7 p8", "faction_leader=false")
	_is({"acted": true}, "p4 p8", "acted=true")
	_is({"acted": false}, "p1 p2 p5 p6 p7", "acted=false")
	_is({"ids": ["p8", "p1", "p99"]}, "p1 p8", "ids は person_order の順（無い ID は無視）")
	_is({"ids": ["p3", "p1"], "alive": "any"}, "p1 p3", "ids と alive")
	_is({"faction": "red", "level_min": 12, "acted": false}, "p1", "組み合わせ（faction・level_min・acted）")
	_is({"faction": "red", "where": 1, "sort": "x", "limit": 2}, "p1 p2 p8", "where・sort・limit は Lua 側なので無視する")
	var shuffled: Array = _persons.duplicate()
	shuffled.reverse()
	var r: Variant = PersonQuery.filter(shuffled, {"faction": "red"}, _context)
	_check(r is Array and r == ["p8", "p2", "p1"], "並びは渡した persons の順（辞書の並びに頼らない）：%s" % [r])


# 2 誤り
func _errors() -> void:
	for spec: Dictionary in [{"foo": 1}, {3: 1}, {"faction": 5}, {"faction": [1]}, {"base": true}, {"unit_type": {"a": "b"}},
			{"level_min": 1.5}, {"level_max": "5"}, {"alive": "yes"}, {"alive": 1}, {"employed": "x"}, {"in_battle": 1},
			{"faction_leader": null}, {"acted": "true"}, {"has_skill": 3}, {"ids": [1]}, {"ids": "p1x", "faction": 2}]:
		# 壊れて null が返ったのを誤りと取り違えないよう、String の誤りが返ることを確かめる
		_check(PersonQuery.filter(_persons, spec, _context) is String, "誤り %s" % [spec])
	_check(_ids({"foo": 1}).contains("foo"), "知らない欄の名前が誤りの文に入る")


# 3 sort_ids（安定）
func _sorting() -> void:
	var by_id := {}
	for p: Dictionary in _persons:
		by_id[p["id"]] = p
	var ids: Array = ["p1", "p2", "p4", "p5", "p6", "p7", "p8"]
	var cases := {
		"level": "p7 p2 p5 p1 p4 p8 p6",       # 同じ Lv12 は p1 p4 p8 の元の順（安定）
		"-level": "p6 p1 p4 p8 p5 p2 p7",      # 大きい順でも同じ値は元の順
		"name": "p1 p2 p4 p5 p6 p7 p8",
		"id": "p1 p2 p4 p5 p6 p7 p8",
		"cost": "p7 p2 p5 p1 p8 p4 p6",       # 100 は p1 p8 の元の順
		"-cost": "p6 p4 p1 p8 p5 p2 p7",
	}
	for key: String in cases:
		var r: Variant = PersonQuery.sort_ids(ids, key, by_id)
		var got: String = " ".join(r) if r is Array else "ERR:" + str(r)
		if not _check(got == cases[key], "sort_ids %s" % key):
			print("    期待 ", cases[key], " ／ 実際 ", got)
	_check(PersonQuery.sort_ids(ids, "bogus", by_id) is String, "知らない sort の文字は誤り")
	_check(PersonQuery.sort_ids(ids, "level", by_id) == PersonQuery.sort_ids(ids, "level", by_id), "同じ入力は同じ結果")
	_check(ids == ["p1", "p2", "p4", "p5", "p6", "p7", "p8"], "引数の配列は書き換わらない")


# 4 read
func _reading() -> void:
	var p6: Dictionary = _persons[5]
	var p8: Dictionary = _persons[7]
	var expect := {"id": "p6", "name": "fay", "faction": "blue", "base": "b3", "leader": "archer", "troop": "bow",
		"troops": 5, "max_troops": 40, "level": 30, "exp": 0, "battle_skill": "", "skills": ["archery"], "cost": 400,
		"alive": true, "employed": true, "acted": false, "faction_leader": true, "merits": 7, "trust": 3, "money": 50,
		"contract_months": 0, "battle_bonuses": {}, "in_battle": false}
	for key: String in PersonQuery.GET_KEYS:
		_check(PersonQuery.known_field(key), "known_field %s" % key)
		var got: Variant = PersonQuery.read(p6, key, _context)
		_check(expect.has(key) and got == expect[key] and typeof(got) == typeof(expect[key]), "read %s：%s" % [key, got])
	_check(expect.size() == PersonQuery.GET_KEYS.size(), "欄の数が §3.2 と同じ（%d）" % PersonQuery.GET_KEYS.size())
	_check(PersonQuery.read(p8, "contract_months", _context) == 4, "contract_months は残りの月数（14 - 10）")
	_check(PersonQuery.read(p8, "battle_bonuses", _context) == {"attack": 2}, "battle_bonuses")
	_check(PersonQuery.read(_persons[3], "in_battle", _context) == true, "in_battle（出撃枠の人）")
	_check(PersonQuery.read(_persons[2], "alive", _context) == false, "alive=false の人")
	_check(PersonQuery.read(_persons[2], "faction_leader", _context) == true, "倒れた主も faction_leader")
	# 写し：返した配列・表を書き換えても人材は変わらない。
	var skills: Array = PersonQuery.read(p6, "skills", _context)
	skills.append("zzz")
	_check(p6["skills"] == ["archery"], "skills の写しを書き換えても人材は変わらない")
	var bonuses: Dictionary = PersonQuery.read(p8, "battle_bonuses", _context)
	bonuses["attack"] = 99
	_check(p8["battle_bonuses"] == {"attack": 2}, "battle_bonuses の写しを書き換えても人材は変わらない")
	_check(not PersonQuery.known_field("level2") and not PersonQuery.known_field(3), "知らない欄は known_field が false")
	_check(PersonQuery.read(p6, "level2", _context) == null, "知らない欄の read は null")


# 5 snapshot
func _snapshot() -> void:
	var core := FakeCore.new()
	core.factions = [{"id": "red", "leader_person": "p3"}, {"id": "blue", "leader_person": "p6"}, {"id": "gray"}]
	for p: Dictionary in _persons:
		core.persons[p["id"]] = p
		core.person_order.append(p["id"])
	core.person_order.reverse()
	var rows: Array = PersonQuery.snapshot(core)
	_check(rows.size() == 8 and rows[0]["id"] == "p8" and rows[7]["id"] == "p1", "snapshot は person_order の順")
	var keys_ok := true
	for row: Dictionary in rows:
		keys_ok = keys_ok and row.keys() == PersonQuery.SNAPSHOT_KEYS
	_check(keys_ok, "snapshot の欄は §5.1 のとおり")
	var by_id := {}
	for row: Dictionary in rows:
		by_id[row["id"]] = row
	_check(by_id["p3"]["faction_leader"] == true and by_id["p1"]["faction_leader"] == false, "写しに faction_leader が入る")
	_check(by_id["p5"]["employed"] == false and by_id["p3"]["alive"] == false, "写しの employed・alive")
	by_id["p6"]["skills"].append("zzz")
	_check(_persons[5]["skills"] == ["archery"], "写しを書き換えても人材は変わらない")
	# 写しも filter でそのまま探せる。
	var r: Variant = PersonQuery.filter(rows, {"faction_leader": true, "alive": "any"}, {})
	_check(r is Array and r == ["p6", "p3"], "写しから faction_leader で探せる：%s" % [r])
