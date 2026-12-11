# #1359 成長①の土台：成長の計算・troop_ranks のそろえ方・戦略側の追従・保存と読込を確かめる。
# 使い方：godot --headless --path . --script res://tests/check_growth_foundation.gd
extends SceneTree

const Loader := preload("res://scripts/data_loader.gd")
const Strategy := preload("res://scripts/strategy/strategy_data.gd")
const Author := preload("res://scripts/strategy/scenario_authoring.gd")
const Growth := preload("res://scripts/growth.gd")
const Battle := preload("res://scripts/strategy/strategy_battle.gd")
var passed := 0
var failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_calc()
	_ranks()
	_strategy_old_rules()
	_strategy_new_rules()
	_save_and_load()
	print("成長の土台　成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed > 0))


# 能力の式（固定・％・上限・人材の上書き）、必要量（exp_max）、総経験値、レベル上限。
func _calc() -> void:
	var def := {"hp": 60, "atk": 14, "def": 4, "speed": 2.0,
		"growth": {"hp": 8, "atk": 2}, "growth_pct": {"atk": 10}, "growth_max": {"hp": 100}}
	var lv1 := Growth.stats_at(def, 1)
	_check(lv1.hp == 60.0 and lv1.atk == 14.0 and lv1.def == 4.0 and lv1.speed == 2.0, "Lv1 は兵種の基本値")
	var lv5 := Growth.stats_at(def, 5)
	# atk の1レベル分＝固定2＋14の10％（1.4 を切り捨てて1）＝3
	_check(lv5.atk == 26.0 and lv5.hp == 92.0 and lv5.def == 4.0, "固定量と基本値の％（切り捨て）を足す")
	_check(Growth.stats_at(def, 7).hp == 100.0, "上限を超えない")
	_check(Growth.stats_at(def, 5, {"growth": {"atk": 5}}).atk == 38.0, "人材の growth は兵種の値を項目ごとに上書き")
	_check(Growth.stats_at(def, 5, {"growth_max": {"hp": 70}}).hp == 70.0, "人材の growth_max も上書きできる")
	var bonus := Growth.stat_bonus(def, 5)
	_check(bonus.atk == 12.0 and bonus.hp == 32.0 and bonus.def == 0.0 and Growth.is_zero_bonus(Growth.stat_bonus(def, 1)),
		"加算＝その Lv の能力 − 基本値、Lv1 は 0")
	_check(Growth.is_zero_bonus(Growth.stat_bonus({"hp": 60, "atk": 14}, 30)), "成長の欄が無い兵種は何 Lv でも加算 0")
	var capped := def.merged({"level_max": 10})
	_check(Growth.stats_at(capped, 20).atk == Growth.stats_at(capped, 10).atk, "能力は兵種の level_max で止まる")
	_check(Growth.exp_need(1) == 100 and Growth.exp_need(2) == 110 and Growth.exp_need(3) == 121 and Growth.exp_need(4) == 133,
		"必要量 round(exp×exp_mul^(L−1))")
	_check(Growth.exp_need(3, {"exp_max": 115}) == 115 and Growth.exp_need(1, {"exp": 50, "exp_mul": 2.0}) == 50
		and Growth.exp_need(3, {"exp": 50, "exp_mul": 2.0}) == 200, "兵種の exp・exp_mul・exp_max を使う")
	_check(Growth.exp_need(3, {}, Growth.rules_with({"exp": 10, "exp_mul": 1.0})) == 10, "全体の決まりで既定を変えられる")
	_check(Growth.exp_total(3, 5) == 215.0 and Growth.exp_total(1, 7) == 7.0, "総経験値＝1〜L−1 の必要量＋今の経験値")
	var up := Growth.add_exp(1, 0, 215)
	_check(up.level == 3 and up.exp == 5 and up.gained == 2, "届いたら何段でも上がる")
	var top := Growth.add_exp(1, 0, 215, {"level_max": 2})
	_check(top.level == 2 and top.exp == 115, "レベル上限で止まり、経験値は残す")
	_check(Growth.add_exp(1, 0.5, 0.25).exp == 0.75, "経験値は小数で貯める")
	_check(Growth.rules_with({"exp": "x", "exp_mul": INF, "unknown": 3}).exp == 100
		and not Growth.rules_with({"unknown": 3}).has("unknown"), "決まりの数でない値・知らない欄は無視")


# troop_ranks のそろえ方と検査。
func _ranks() -> void:
	_check(Growth.normalize_ranks(null, 3) == [[1, 0], [1, 0], [1, 0]], "無い → [1, 0] で埋める")
	_check(Growth.normalize_ranks([[4, 30]], 3) == [[4, 30], [1, 0], [1, 0]], "短い → 足りない分を [1, 0]")
	_check(Growth.normalize_ranks([[4, 30], [3, 1], [2, 2]], 2) == [[4, 30], [3, 1]], "長い → 後ろから切る")
	_check(Growth.normalize_ranks(["x", [0, -5], [200, 3]], 3, 99) == [[1, 0], [1, 0], [99, 3]], "崩れた組を直す")
	_check(Growth.normalize_ranks([[2, 0, {"atk": 2, "range": 1, "hp": 0}]], 1) == [[2, 0, {"atk": 2}]],
		"伸ばした分は使える項目だけ残す（0 と射程は省く）")
	_check(Growth.normalize_ranks([[2, 0, {}]], 1) == [[2, 0]], "伸ばした分が空なら2つの組にする")
	_check(Growth.resize_ranks([[3, 0], [2, 0]], 4, 2) == [[3, 0], [2, 0], [2, 0], [2, 0]]
		and Growth.resize_ranks([[3, 0], [2, 0]], 1) == [[3, 0]], "補充は後ろへ足し、減らすのは後ろから")
	_check(Growth.ranks_problem(null, 99).is_empty() and Growth.ranks_problem([[2, 5.5], [1, 0, {"atk": 2, "speed": 0.5}]], 99).is_empty(),
		"正しい形は誤りにしない")
	for bad: Variant in ["x", [[1]], [[1.5, 0]], [[0, 0]], [[1, -1]], [[1, 0, {"range": 1}]],
			[[1, 0, {"atk": 99999}]], [[1, 0, "atk"]], [[1, 0, {}, 3]]]:
		_check(not Growth.ranks_problem(bad, 99).is_empty(), "誤りを見つける %s" % JSON.stringify(bad))
	_check(Growth.ranks_problem([[100, 0]], 99).is_empty() and Growth.normalize_ranks([[100, 5]], 1, 99) == [[99, 5]],
		"上限を超えたレベルは誤りにせず上限へ丸めて読む")
	_check(Growth.rank_bonus([2, 0, {"atk": 3}]).atk == 3.0 and Growth.rank_bonus([2, 0]).atk == 0.0, "兵ごとの伸ばした分を読む")


func _core(with_growth: bool, growth := {}):
	var doc: Dictionary = Loader.load_json("res://data/strategy/scenario.json")
	if with_growth:
		doc["growth"] = growth
	var core = Strategy.make_core(doc)
	core.new_game(4242)
	return core


func _all_aligned(core) -> bool:
	for id: String in core.person_order:
		var p: Dictionary = core.persons[id]
		if not p.get("troop_ranks") is Array or (p.troop_ranks as Array).size() != int(p.troops):
			return false
	return true


func _ranked(count: int) -> Array:
	var out: Array = []
	for i in count:
		out.append([i + 2, i])
	return out


# 旧方式（作品に growth が無い）：経験値の増え方は今と同じ。troop_ranks は補充・解雇・簡易戦闘・イベントで長さがそろう。
func _strategy_old_rules() -> void:
	var core = _core(false)
	_check(not core.growth_enabled() and _all_aligned(core), "古い作品も始めた時点で全員の troop_ranks が兵数と同じ長さ")
	var p: Dictionary = core.persons.p01
	_check((p.troop_ranks as Array).all(func(r): return r == [1, 0]), "古い作品の兵は Lv1・経験値0")
	# 旧方式の経験値（勝利で exp_per_win、exp_per_level たまると Lv+1、exp を 0 に戻す）。
	p.exp = 2
	var level: int = p.level
	core._gain_exp(p)
	_check(p.level == level + 1 and p.exp == 0, "旧方式は今と同じ（3 たまると Lv+1）")
	# 補充：同じ兵種なら後ろに足す。
	core.set_troop_count(p, 4)
	p.troop_ranks = _ranked(4)
	core.faction(p.faction).money = 100000
	p.acted = false
	var err: String = core.hire_troops("p01", String(p.troop))
	_check(err.is_empty() and int(p.troops) > 4 and (p.troop_ranks as Array).size() == int(p.troops)
		and (p.troop_ranks as Array).slice(0, 4) == _ranked(4) and p.troop_ranks[4] == [1, 0],
		"補充は前の兵のレベルを残して後ろに [1, 0] を足す（%s）" % err)
	# イベント（内政コマンドの兵の増減）：減るときは後ろから。
	var kept: Array = (p.troop_ranks as Array).duplicate(true)
	core.domestic.append({"id": "growth_test_drill", "name": "兵を帰す", "target": "person", "uses_action": false,
		"effects": [{"op": "add_troops", "value": -3}]})
	err = core.run_domestic("growth_test_drill", "p01", String(p.base), String(p.faction))
	_check(err.is_empty() and (p.troop_ranks as Array) == kept.slice(0, kept.size() - 3), "イベントで減る兵は後ろ（新しい兵）から（%s）" % err)
	core.domestic.append({"id": "growth_test_reset", "name": "兵種替え", "target": "person", "uses_action": false,
		"effects": [{"op": "set_troops", "type": "archer", "count": "3"}]})
	err = core.run_domestic("growth_test_reset", "p01", String(p.base), String(p.faction))
	_check(err.is_empty() and p.troop == "archer" and p.troop_ranks == [[1, 0], [1, 0], [1, 0]],
		"兵種が変わると全員を新しく雇った扱い（%s）" % err)
	# 簡易戦闘：減った兵は後ろから消える。全員の長さがそろう。
	core.set_troop_count(p, 8)
	p.troop = "soldier"
	p.troop_ranks = _ranked(8)
	var target := ""
	for bid: String in core.base_order:
		if String(core.bases[bid].owner) != String(p.faction):
			target = bid
			break
	var attack: Dictionary = core.make_attack(["p01"], target)
	var result: Dictionary = core.quick_battle(attack)
	var left: int = int(result.survivors.get("p01", {}).get("troops", p.troops))
	core.apply_battle(attack, result)
	_check(_all_aligned(core) and (p.troop_ranks as Array) == _ranked(8).slice(0, left),
		"簡易戦闘のあと、残った兵は先に雇った順に残り、全員の長さがそろう（残り %d 人）" % left)


# 新方式（作品に growth がある）：勝利で exp_win を隊長と兵に足し、必要量で上がる。
func _strategy_new_rules() -> void:
	var core = _core(true, {"exp_win": 150, "new_troop_level": 2})
	var p: Dictionary = core.persons.p02
	_check(core.growth_enabled() and core.growth_rules().exp_win == 150 and core.growth_rules().exp == 100,
		"作品の growth を rules.json の既定に重ねる")
	p.level = 1
	p.exp = 0
	core.set_troop_count(p, 2)
	p.troop_ranks = [[1, 0], [3, 0, {"atk": 2}]]
	core._gain_exp(p)
	_check(p.level == 2 and p.exp == 50, "新方式は exp_win を足し、必要量 100 で Lv+1")
	_check(p.troop_ranks == [[2, 50], [4, 29, {"atk": 2}]], "生き残った兵にも足す（伸ばした分は残す）")
	var stage: Dictionary = Battle.build_stage(core, {"from": p.base, "to": p.base, "seed": 1, "attackers": ["p02"], "defenders": []}, "attack")
	_check(stage.squads[0].troops[0].get("ranks") == p.troop_ranks and stage.get("_growth_rules", {}).get("exp_win") == 150
		and stage.squads[0].leader_level == 2, "出撃の設定へ兵のレベル・作品の決まり・隊長のレベルを渡す")
	core.faction(p.faction).money = 100000
	var err: String = core.hire_troops("p02", String(p.troop))
	_check(err.is_empty() and (p.troop_ranks as Array).size() == int(p.troops) and p.troop_ranks[2] == [2, 0],
		"補充は作品の new_troop_level で足す（%s）" % err)


# 保存は兵数と同じ長さで書き、古い保存・長さの違う保存も読め、形の誤りは拒否する。
func _save_and_load() -> void:
	var core = _core(false)
	var p: Dictionary = core.persons.p01
	p.troop_ranks = [[3, 1]]   # わざと短くしておく
	var save: Dictionary = JSON.parse_string(JSON.stringify(core.to_dict()))
	var row: Dictionary = (save.persons as Array).filter(func(x): return x.id == "p01")[0]
	_check((row.troop_ranks as Array).size() == int(row.troops) and int(row.troop_ranks[0][0]) == 3 and int(row.troop_ranks[0][1]) == 1,
		"保存は兵数と同じ長さで書く")
	var reopened = _core(false)
	_check(reopened.from_dict(save).is_empty() and reopened.persons.p01.troop_ranks[0] == [3, 1] and _all_aligned(reopened),
		"保存した troop_ranks を読める")
	var old_save := save.duplicate(true)
	for person: Dictionary in old_save.persons:
		person.erase("troop_ranks")
	(old_save.persons[0] as Dictionary)["troop_ranks"] = _ranked(int(old_save.persons[0].troops) + 5)
	var reopened_old = _core(false)
	_check(reopened_old.from_dict(old_save).is_empty() and _all_aligned(reopened_old), "troop_ranks の無い・長すぎる古い保存も兵数にそろえて読む")
	var bad := save.duplicate(true)
	(bad.persons[0] as Dictionary)["troop_ranks"] = [[0, 0]]
	var message: String = reopened.from_dict(bad)
	_check("troop_ranks" in message and reopened.persons.p01.troop_ranks[0] == [3, 1], "形の誤った保存は拒否し、今の進行を保つ")
	(bad.persons[0] as Dictionary)["troop_ranks"] = [[1, 0, {"range": 2}]]
	_check("troop_ranks" in reopened.from_dict(bad), "兵ごとの伸ばした分の項目も検査する")
	(bad.persons[0] as Dictionary)["troop_ranks"] = [[1, 0, {"atk": 4}]]
	_check(reopened.from_dict(bad).is_empty() and reopened.persons[bad.persons[0].id].troop_ranks[0] == [1, 0, {"atk": 4}],
		"兵ごとの伸ばした分を保存から読む")
	var doc: Dictionary = Loader.load_json("res://data/strategy/scenario.json")
	doc.persons[0]["troop_ranks"] = [[1, "x"]]
	_check("troop_ranks" in Author.validate(doc), "作品の検査でも人材の troop_ranks を確かめる")
	doc.persons[0]["troop_ranks"] = [[4, 10, {"hp": 5}], [2, 0]]
	_check(Author.validate(doc).is_empty(), "正しい troop_ranks の作品は通る")


func _check(ok: bool, label: String) -> bool:
	print(("ok " if ok else "NG ") + label)
	if ok:
		passed += 1
	else:
		failed += 1
	return ok
