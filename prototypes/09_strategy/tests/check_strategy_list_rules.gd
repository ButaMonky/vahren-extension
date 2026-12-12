# #1594 段階Q3：戦略の「人材登用」と「兵の補充」の一覧の決まり（作品の list_rules の Lua）を画面なしで確かめる。
#   1 list_rules が無い作品は今と同じ（check_strategy の照合値 9d4e0516a15f36f1）
#   2 recruit：並べ替え・1人を外す（recruit_candidates・recruit()・CPU）
#   3 hire：人材のレベルで兵種を外す（hire_types_for・can_hire_type・CPU）
#   4 候補に無い ID を捨てる・nil は今のまま・誤りは今の一覧のまま（警告は規則ごとに1回）
#   5 読み込みの検査（知らないキー・64 KiB 超え・文法の誤り・空）
#   6 計測：人材 200・拠点 60・両方の規則があるときの CPU の1巡の増えた時間（合否ではなく表示）
# 使い方：godot --headless --path . --script res://tests/check_strategy_list_rules.gd
extends SceneTree

const StrategyData := preload("res://scripts/strategy/strategy_data.gd")
const StrategyCore := preload("res://scripts/strategy/core.gd")
const CpuQuick := preload("res://scripts/strategy/cpu_quick.gd")
const DataLoader := preload("res://scripts/data_loader.gd")
const Authoring := preload("res://scripts/strategy/scenario_authoring.gd")

const RECRUIT_RULE := "local ids = filter(list_candidates(), function(id) return id ~= \"p27\" end)\nreturn sort_by(ids, function(id) return -person_get(id, \"level\") end)"
const HIRE_RULE := "if person_get(list_person(), \"level\") < 3 then return filter(list_candidates(), function(t) return t ~= \"soldier\" end) end"

var passed := 0
var failed := 0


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
	_unchanged()
	_recruit()
	_hire()
	_cpu_economy()
	_bad_rules()
	_load_checks()
	_timing()
	print("戦略の一覧の決まり　成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed > 0))


# 見本の作品の写し。p25〜p29（在野）を b01（青の拠点）へ集め、レベルを散らす。
func _scenario(rules: Variant = null) -> Dictionary:
	var d: Dictionary = DataLoader.load_json("res://data/strategy/scenario.json").duplicate(true)
	var levels := {"p25": 3, "p26": 9, "p27": 5, "p28": 7, "p29": 1}
	for p: Dictionary in d["persons"]:
		if levels.has(p["id"]):
			p["base"] = "b01"
			p["level"] = levels[p["id"]]
	if rules != null:
		d["list_rules"] = rules
	return d


func _core(rules: Variant = null, seed_value := 777):
	var c = StrategyData.make_core(_scenario(rules))
	c.new_game(seed_value)
	return c


func _ids(list: Array) -> Array:
	return list.map(func(p: Variant) -> String: return String(p["id"]) if p is Dictionary else String(p))


func _world(c) -> String:
	return JSON.stringify([c.persons, c.factions, c.bases], "", true).sha256_text().substr(0, 16)


# 青の CPU の行動を最後まで集める（登用・補充だけ実行する）。
func _cpu_actions(c) -> Array:
	var out: Array = []
	for guard in 60:
		var a: Dictionary = c.cpu_next("blue")
		if a["type"] == "end":
			break
		out.append(a)
		if a["type"] == "recruit" or a["type"] == "hire":
			c.cpu_exec("blue", a)
		else:
			break
	return out


func _unchanged() -> void:
	# 24 か月（check_strategy と同じ回し方）
	var d = StrategyData.make_core()
	d.new_game(777)
	var start: int = d.round_no
	while d.round_no - start < 24 and d.game_over == "":
		CpuQuick.run_turn(d)
	_check(d.state_hash() == "9d4e0516a15f36f1", "list_rules が無い見本の2年後の照合値が 9d4e0516a15f36f1 のまま（%s）" % d.state_hash())
	# 作品の写し（list_rules なし）と、空の list_rules は、一覧も CPU の行動も同じ
	var a = _core()
	var b = _core({})
	_check(_ids(a.recruit_candidates("b01", "blue")) == _ids(a.persons_in("b01", "")), "規則なしの登用の一覧は persons_in と同じ")
	_check(_ids(a.recruit_candidates("b01", "blue")) == _ids(b.recruit_candidates("b01", "blue")), "空の list_rules も同じ")
	_check(a.hire_types_for("p01") == a.hire_types("blue"), "規則なしの補充の一覧は hire_types と同じ")
	_check(_cpu_actions(a) == _cpu_actions(b), "規則なしと空の規則で CPU の行動が同じ")
	_check(_world(a) == _world(b), "規則なしと空の規則で世界の状態が同じ")


func _recruit() -> void:
	var c = _core({"recruit": RECRUIT_RULE})
	var before: int = c.rng.state
	_check(_ids(c.persons_in("b01", "")) == ["p25", "p26", "p27", "p28", "p29"], "（前提）b01 の在野は5人")
	var got: Array = _ids(c.recruit_candidates("b01", "blue"))
	_check(got == ["p26", "p28", "p25", "p29"], "レベルの高い順で p27 が外れる：%s" % str(got))
	_check(c.recruit("p27", "blue") == "一覧の決まりで登用できません", "外した人の recruit() は誤り")
	_check(c.persons["p27"]["faction"] == "", "外した人は雇われていない")
	_check(c.rng.state == before, "一覧を作っても core.rng が進まない")
	_check(_ids(c.recruit_candidates("b01", "blue")) == got, "何度作っても同じ")
	var acts := _cpu_actions(c)
	var hired: Array = acts.filter(func(a: Dictionary) -> bool: return a["type"] == "recruit").map(func(a: Dictionary) -> String: return a["person"])
	_check(hired == ["p26", "p28", "p25"], "CPU は規則の順で登用し p27 は登用しない：%s" % str(hired))
	_check(c.persons["p27"]["faction"] == "", "CPU の後も p27 は在野")
	var plain = _core()
	var plain_hired: Array = _cpu_actions(plain).filter(func(a: Dictionary) -> bool: return a["type"] == "recruit").map(func(a: Dictionary) -> String: return a["person"])
	_check(plain_hired.has("p25") and plain_hired[0] == "p25", "（比べ）規則なしは今の順で登用する：%s" % str(plain_hired))
	# 全員外すと候補は0人（ボタンが押せなくなる元）
	var none = _core({"recruit": "return {}"})
	_check(none.recruit_candidates("b01", "blue").is_empty(), "全部外すと候補は0人")
	_check(none.recruit("p25", "blue") == "一覧の決まりで登用できません", "候補0人なら誰も登用できない")
	_check(_cpu_actions(none).filter(func(a: Dictionary) -> bool: return a["type"] == "recruit").is_empty(), "候補0人なら CPU も登用しない")
	# list_base・list_faction が呼び所の値になる
	var ctx = _core({"recruit": "if list_base() == \"b01\" and list_faction() == \"blue\" then return {\"p29\"} end"})
	_check(_ids(ctx.recruit_candidates("b01", "blue")) == ["p29"], "list_base・list_faction が読める")
	_check(_ids(ctx.recruit_candidates("b01", "red")) == _ids(ctx.persons_in("b01", "")), "条件に合わない呼び方は nil で今のまま")


func _hire() -> void:
	var c = _core({"hire": HIRE_RULE})
	var all: Array[String] = c.hire_types("blue")
	_check(all.has("soldier"), "（前提）青が雇える兵種に soldier がある：%s" % str(all))
	# p01 は Lv2（外す）、p03 は Lv1（外す）、p25 を雇って Lv3 にして比べる
	var low: Array[String] = c.hire_types_for("p01")
	_check(not low.has("soldier") and low.size() == all.size() - 1, "Lv2 の人の一覧から soldier が外れる：%s" % str(low))
	_check(c.can_hire_type(c.persons["p01"], "soldier") == "一覧の決まりで雇えません", "can_hire_type が規則で外れた兵種を断る")
	_check(c.hire_troops("p01", "soldier") == "一覧の決まりで雇えません", "hire_troops も同じ理由で断る")
	c.persons["p04"]["level"] = 3
	_check(c.hire_types_for("p04") == all, "Lv3 の人は今のまま")
	_check(c.can_hire_type(c.persons["p04"], "soldier").is_empty(), "Lv3 なら soldier を雇える")
	# CPU：Lv2 以下の人に soldier を雇わない
	var acts := _cpu_actions(c)
	var low_soldier: Array = acts.filter(func(a: Dictionary) -> bool: return a["type"] == "hire" and a["troop"] == "soldier" and int(c.persons[a["person"]]["level"]) < 3)
	_check(low_soldier.is_empty(), "CPU は Lv2 以下の人に soldier を雇わせない")
	var plain = _core()
	var plain_acts := _cpu_actions(plain)
	_check(plain_acts.any(func(a: Dictionary) -> bool: return a["type"] == "hire"), "（比べ）規則なしの CPU は補充する")
	# list_faction・list_candidates
	var f = _core({"hire": "if list_faction() == \"blue\" then return {list_candidates()[1]} end"})
	_check(f.hire_types_for("p01") == [f.hire_types("blue")[0]], "list_faction・list_candidates が読める")
	_check(f.hire_types_for("p07") == f.hire_types("red"), "ほかの勢力は今のまま")


# CPU の経済は規則で変わらない：全部を通す規則あり・なしで行動（兵種・回数・お金）が一致する。
func _cpu_economy() -> void:
	var a = _core()
	var b = _core({"hire": "return list_candidates()"})
	var acts_a := _cpu_actions(a)
	var acts_b := _cpu_actions(b)
	_check(acts_a == acts_b, "全部を通す hire 規則で CPU の行動が同じ")
	_check(a.faction("blue")["money"] == b.faction("blue")["money"], "お金も同じ")
	_check(_world(a) == _world(b), "世界の状態も同じ")
	_check(acts_a.any(func(x: Dictionary) -> bool: return x["type"] == "hire"), "（前提）補充が起きる")
	# soldier だけ外す規則：今の兵種で補充する（hire_rules の無い勢力）
	var c = _core({"hire": "return filter(list_candidates(), function(t) return t ~= \"soldier\" end)"})
	var d = _core()
	var plain_hires: Array = _cpu_actions(d).filter(func(x: Dictionary) -> bool: return x["type"] == "hire")
	var ruled_hires: Array = _cpu_actions(c).filter(func(x: Dictionary) -> bool: return x["type"] == "hire")
	var ok := not ruled_hires.is_empty()
	for x: Dictionary in ruled_hires:
		if x["troop"] == "soldier" or x["troop"] != c.persons[x["person"]]["troop"]:
			ok = false
	_check(ok, "soldier だけ外すと今の兵種で補充する：%s" % str(ruled_hires))
	_check(ruled_hires.size() <= plain_hires.size(), "補充の回数は増えない")


func _bad_rules() -> void:
	var c = _core({"recruit": "return {\"p26\", \"zzz\", \"p26\", \"p25\"}"})
	var got: Array = _ids(c.recruit_candidates("b01", "blue"))
	_check(got == ["p26", "p25"], "候補に無い ID と重なりを捨てる：%s" % str(got))
	_check(c.list_rule_warnings == ["recruit|dropped"], "警告は1回：%s" % str(c.list_rule_warnings))
	c.recruit_candidates("b01", "blue")
	c.recruit_candidates("b01", "blue")
	_check(c.list_rule_warnings.size() == 1, "何度呼んでも規則ごとに警告1回")
	var n = _core({"recruit": "return nil"})
	_check(_ids(n.recruit_candidates("b01", "blue")) == _ids(n.persons_in("b01", "")) and n.list_rule_warnings.is_empty(), "nil は今のまま（警告なし）")
	var e = _core({"recruit": "local x = nil\nreturn x.y", "hire": "while true do end"})
	_check(_ids(e.recruit_candidates("b01", "blue")) == _ids(e.persons_in("b01", "")), "Lua の誤りは今の一覧のまま")
	_check(e.hire_types_for("p01") == e.hire_types("blue"), "止まらない Lua（命令数の上限）も今の一覧のまま")
	e.recruit_candidates("b01", "blue")
	e.hire_types_for("p01")
	_check(e.list_rule_warnings.size() == 2, "誤りの警告は規則ごとに1回：%s" % str(e.list_rule_warnings))
	_check(e.recruit("p25", "blue") == "", "誤りの規則でも遊びは止まらず登用できる")
	var t = _core({"recruit": "return 5"})
	_check(_ids(t.recruit_candidates("b01", "blue")) == _ids(t.persons_in("b01", "")) and t.list_rule_warnings == ["recruit|type"], "配列でない返り値は今のまま＋警告1回")


func _load_checks() -> void:
	_check(StrategyCore.list_rules_problem({"recruit": RECRUIT_RULE, "hire": HIRE_RULE}).is_empty(), "正しい規則は通る")
	_check(StrategyCore.list_rules_problem({}).is_empty(), "空の表は通る")
	_check(StrategyCore.list_rules_problem({"recruit": "return nil", "zzz": "return nil"}).contains("zzz"), "知らないキーは理由つきで誤り")
	_check(not StrategyCore.list_rules_problem("return nil").is_empty(), "表でないものは誤り")
	_check(not StrategyCore.list_rules_problem({"hire": 5}).is_empty(), "文字でない本文は誤り")
	_check(StrategyCore.list_rules_problem({"hire": "   \n "}).contains("空"), "空白だけは誤り")
	_check(StrategyCore.list_rules_problem({"hire": "return nil -- " + "あ".repeat(30000)}).contains("64 KiB"), "64 KiB 超えは誤り")
	_check(StrategyCore.list_rules_problem({"hire": "return (("}).contains("文法"), "文法の誤りは誤り")
	_check(StrategyCore.list_rules_problem({"recruit": "return nil", "hire": "return (("}).contains("hire"), "どの規則の誤りかが分かる")
	# 作品の検査（validate）でも同じ理由で止まる。規則の無い作品・正しい規則の作品は通る
	var base_problem := Authoring.validate(_scenario())
	_check(Authoring.validate(_scenario({"recruit": RECRUIT_RULE, "hire": HIRE_RULE})) == base_problem, "正しい規則の作品は検査の結果が変わらない")
	_check(Authoring.validate(_scenario({"hire": "return (("})).contains("hire"), "作品の検査で規則の文法の誤りが分かる")
	# 誤りのある作品でも遊びは止まらない：規則を使わず今のまま
	var bad = _core({"recruit": "return {}", "zzz": "x"})
	_check(_ids(bad.recruit_candidates("b01", "blue")) == _ids(bad.persons_in("b01", "")), "検査に通らない作品は規則を使わない")
	# 保存：list_rules は作品のデータの中に残り、保存の version は 1 のまま
	var c = _core({"recruit": RECRUIT_RULE})
	var saved: Dictionary = JSON.parse_string(JSON.stringify(c.to_dict()))
	_check(saved["version"] == 1 and saved["scenario"]["list_rules"]["recruit"] == RECRUIT_RULE, "作品の list_rules は保存に入り version は 1")


func _timing() -> void:
	var d: Dictionary = DataLoader.load_json("res://data/strategy/scenario.json").duplicate(true)
	var base_ids: Array = d["bases"].map(func(b: Dictionary) -> String: return b["id"])
	var owners := ["blue", "red", "green", "purple"]
	for i in 44:
		var nb: Dictionary = d["bases"][i % 15].duplicate(true)
		nb["id"] = "x%02d" % i
		nb["name"] = "試験の拠点%d" % i
		nb["owner"] = owners[i % 4]
		d["bases"].append(nb)
		base_ids.append(nb["id"])
	for i in 200 - d["persons"].size() + 29:
		var np: Dictionary = d["persons"][i % 24].duplicate(true)
		np["id"] = "t%03d" % i
		np["name"] = "試験の人%d" % i
		np["level"] = 1 + i % 12
		np["base"] = base_ids[(i * 7) % base_ids.size()]
		var own := String(d["bases"][base_ids.find(np["base"])]["owner"])
		np["faction"] = "" if i % 3 != 0 else own
		np["cost"] = 150 if np["faction"] == "" else 0
		d["persons"].append(np)
	var plain_ms := _one_round(d.duplicate(true))
	var ruled: Dictionary = d.duplicate(true)
	ruled["list_rules"] = {"recruit": RECRUIT_RULE, "hire": HIRE_RULE}
	var rule_ms := _one_round(ruled)
	print("計測：人材 %d・拠点 %d　CPU の1巡（4勢力）規則なし %d ms／あり %d ms／増えた %d ms（目安 50 ms 以内）" % [
		d["persons"].size(), d["bases"].size(), plain_ms, rule_ms, rule_ms - plain_ms])


func _one_round(scenario: Dictionary) -> int:
	var c = StrategyData.make_core(scenario)
	c.new_game(777)
	var t0 := Time.get_ticks_usec()
	for i in 4:
		CpuQuick.run_turn(c)
	var ms := int((Time.get_ticks_usec() - t0) / 1000)
	print("  （規則の Lua を動かした回数 %d）" % c.list_rule_runs)
	return ms
