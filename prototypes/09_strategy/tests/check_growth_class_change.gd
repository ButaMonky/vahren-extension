# 成長③（#1361）：兵の転職（troop_ranks の4つ目）と隊長の転職を確かめる。画面なし。
#   仕様：docs/codex/tasks/BATTLE-GROWTH-EXP.md（§1.1 change・§1.2 troop_ranks・§5 段階3）。
extends SceneTree

const Loader := preload("res://scripts/data_loader.gd")
const Map := preload("res://scripts/battle_map.gd")
const Sim := preload("res://scripts/battle_sim.gd")
const Growth := preload("res://scripts/growth.gd")
const Strategy := preload("res://scripts/strategy/strategy_data.gd")
const Author := preload("res://scripts/strategy/scenario_authoring.gd")
const Battle := preload("res://scripts/strategy/strategy_battle.gd")

var passed := 0
var failed := 0


func _initialize() -> void:
	_format()
	var core = make_core()
	_troop_change(core)
	_save_load(core)
	_mixed_battle(core)
	_leader_change(core)
	print("転職　成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed > 0))


# 試験用の兵種：槍兵 →(Lv3) 騎兵 →(Lv5) 聖騎士、剣士 →(Lv3) 騎士 か 槍騎士。
static func class_units() -> Dictionary:
	var base: Dictionary = Loader.load_json("res://data/units.json")
	var make := func(from: String, extra: Dictionary) -> Dictionary:
		var def: Dictionary = base[from].duplicate(true)
		def.merge(extra, true)
		return def
	return {
		"t_spear": make.call("soldier", {"name": "槍兵", "hp": 40, "change": [{"unit": "t_horse", "level": 3}]}),
		"t_horse": make.call("knight", {"name": "騎兵", "hp": 70, "change": [{"unit": "t_paladin", "level": 5}]}),
		"t_paladin": make.call("knight", {"name": "聖騎士", "hp": 110, "level_max": 6}),
		"t_sword": make.call("soldier", {"name": "剣士", "hp": 60,
			"change": [{"unit": "t_knight", "level": 3}, {"unit": "t_lancer", "level": 3}]}),
		"t_knight": make.call("knight", {"name": "騎士", "hp": 90}),
		"t_lancer": make.call("knight", {"name": "槍騎士", "hp": 95, "growth": {"hp": 5}}),
	}


static func scenario_doc() -> Dictionary:
	var doc: Dictionary = Loader.load_json("res://data/strategy/scenario.json")
	doc["growth"] = {"exp": 40, "exp_mul": 1.0}
	doc["unit_defs"] = class_units()
	return doc


static func make_core():
	var core = Strategy.make_core(scenario_doc())
	core.new_game(4242)
	return core


# 4つ目の検査・正規化・古い形。
func _format() -> void:
	var units := class_units()
	_check(Growth.ranks_problem([[1, 0, {}, "t_horse"], [2, 5, {"atk": 1}, "x"], [1, 0]], 99).is_empty(),
		"4つ目（兵種ID）付きの組は正しい（存在しない兵種も形としては通す）")
	_check(not Growth.ranks_problem([[1, 0, {}, 3]], 99).is_empty() and not Growth.ranks_problem([[1, 0, {}, ""]], 99).is_empty()
		and not Growth.ranks_problem([[1, 0, {}, "a", 1]], 99).is_empty() and not Growth.ranks_problem([[1, 0, 5, "a"]], 99).is_empty(),
		"4つ目が文字列でない・空・5つ組・3つ目が表でないものは誤り")
	var read := Growth.normalize_ranks([[2, 5, {}, "t_horse"], [3, 1, {"atk": 2}, "t_horse"], [4, 0, {}, "none"],
		[2, 0, {}, "t_spear"], [9, 0, {}, "t_paladin"], [2, 3]], 6, 99, units, "t_spear", {})
	_check(read == [[2, 5, {}, "t_horse"], [3, 1, {"atk": 2}, "t_horse"], [4, 0], [2, 0], [6, 0, {}, "t_paladin"], [2, 3]],
		"存在しない兵種・人材の troop と同じ兵種は4つ目を外し、上限はその兵の兵種で丸める（%s）" % str(read))
	_check(Growth.normalize_ranks([[2, 0], [3, 1, {"hp": 4}]], 3, 99, units, "t_spear", {}) == [[2, 0], [3, 1, {"hp": 4}], [1, 0]],
		"古い形（4つ目なし）はそのまま読む")
	_check(Growth.rank_troop([1, 0, {}, "t_horse"], "t_spear") == "t_horse" and Growth.rank_troop([1, 0], "t_spear") == "t_spear",
		"兵の兵種は4つ目、無ければ人材の troop")
	_check(Growth.rank_bonus([1, 0, {"atk": 3}, "t_horse"]).atk == 3.0, "4つ目があっても伸ばした分を読む")
	_check(Growth.auto_change_unit("t_spear", 2, units) == "t_spear" and Growth.auto_change_unit("t_spear", 3, units) == "t_horse"
		and Growth.auto_change_unit("t_spear", 5, units) == "t_paladin", "自動転職は今の兵種の change で判定し、届けば次の転職へ続く")
	var loop := {"a": {"change": [{"unit": "b", "level": 1}]}, "b": {"change": [{"unit": "a", "level": 1}]}}
	_check(Growth.auto_change_unit("a", 1, loop) == "b", "転職が輪になっても止まる")
	_check(Growth.change_targets(units.t_sword, 3, units) == ["t_knight", "t_lancer"]
		and Growth.change_targets(units.t_sword, 2, units).is_empty()
		and Growth.change_targets({"change": [{"unit": "none", "level": 1}]}, 5, units).is_empty(),
		"隊長の転職先は届いたものを書いた順に（無い兵種は省く）")
	var doc := scenario_doc()
	doc.persons[0]["troop_ranks"] = [[1, 0, {}, 7]]
	_check("troop_ranks" in Author.validate(doc), "作品の検査でも4つ目の形を確かめる")


# 兵の自動転職・補充・兵種の入れ替え・強さの見積もり。
func _troop_change(core) -> void:
	var p: Dictionary = core.persons.p01
	p.troop = "t_spear"
	core.set_troop_count(p, 4, true)
	p.troop_ranks = [[1, 0], [3, 0], [1, 0], [5, 0]]
	var plain: Dictionary = p.duplicate(true)
	plain.troop_ranks = [[1, 0], [1, 0], [1, 0], [1, 0]]
	var before: float = core.person_power(plain)
	var moved: Array = core.auto_change_troops(p)
	_check(p.troop_ranks == [[1, 0], [3, 0, {}, "t_horse"], [1, 0], [5, 0, {}, "t_paladin"]]
		and moved == [["t_spear", "t_horse", 1], ["t_spear", "t_paladin", 1]],
		"条件に届いた兵だけが先頭の転職先へ（並びはそのまま）（%s）" % str(p.troop_ranks))
	_check(core.log_lines.any(func(t: String) -> bool: return "槍兵1人が騎兵になった" in t), "兵の転職をログに残す")
	var expected: float = before - 2.0 * core.unit_strength("t_spear") + core.unit_strength("t_horse") + core.unit_strength("t_paladin")
	_check(absf(core.person_power(p) - expected) < 0.001, "強さの見積もりは兵種ごとに足す")
	var probe: Dictionary = p.duplicate(true)
	core.set_troop_count(probe, 6)
	_check(probe.troop_ranks.slice(4) == [[1, 0], [1, 0]] and probe.troop_ranks[3] == [5, 0, {}, "t_paladin"],
		"補充は人材の troop の Lv1、転職した兵は残る")
	core.set_troop_count(probe, 2)
	_check(probe.troop_ranks == [[1, 0], [3, 0, {}, "t_horse"]], "減るときは後ろ（新しい兵）から")
	probe.troop = "soldier"
	core.set_troop_count(probe, 3, true)
	_check(probe.troop_ranks == [[1, 0], [1, 0], [1, 0]], "人材の troop を替えたら全員 Lv1（4つ目も消える）")


# 保存と読込：4つ目は残り、存在しない兵種は外して読み、形の誤りは止める。
func _save_load(core) -> void:
	var save: Dictionary = core.to_dict()
	var again = Strategy.make_core(scenario_doc())
	_check(again.from_dict(save.duplicate(true)).is_empty() and again.persons.p01.troop_ranks == core.persons.p01.troop_ranks,
		"4つ目のある保存をそのまま読める")
	var gone: Dictionary = save.duplicate(true)
	_person(gone, "p01").troop_ranks[1][3] = "deleted_unit"
	again = Strategy.make_core(scenario_doc())
	_check(again.from_dict(gone).is_empty() and again.persons.p01.troop_ranks[1] == [3, 0],
		"存在しない兵種の4つ目は外して人材の troop に戻す（誤りにしない）")
	var bad: Dictionary = save.duplicate(true)
	_person(bad, "p01").troop_ranks[1][3] = 12
	again = Strategy.make_core(scenario_doc())
	_check("troop_ranks" in again.from_dict(bad), "4つ目が文字列でない保存は誤りとして止める")
	var old: Dictionary = save.duplicate(true)
	_person(old, "p01").troop_ranks = [[2, 1], [3, 0]]
	again = Strategy.make_core(scenario_doc())
	_check(again.from_dict(old).is_empty() and again.persons.p01.troop_ranks == [[2, 1], [3, 0], [1, 0], [1, 0]],
		"古い保存（4つ目なし）はそのまま読める")


# 混成の出撃：兵種の塊と並び、兵種ごとの能力、戦闘後の書き戻しと自動転職。
func _mixed_battle(core) -> void:
	var p: Dictionary = core.persons.p01
	var attack: Dictionary = core.make_attack(["p01"], _enemy_base(core, p))
	var stage: Dictionary = Battle.build_stage(core, attack, "")
	var squad: Dictionary = stage.squads[0]
	_check(squad.troops == [{"type": "t_spear", "count": 1}, {"type": "t_horse", "count": 1, "ranks": [[3, 0]]},
		{"type": "t_spear", "count": 1}, {"type": "t_paladin", "count": 1, "ranks": [[5, 0]]}]
		and squad.get("_base_troop") == "t_spear", "並びを保って兵種ごとの塊で出撃する（%s）" % str(squad.troops))
	var sim := _sim(stage)
	var members: PackedInt32Array = sim.squad_members[sim.stage_squad_ids[0]]
	var rules: Dictionary = core.growth_rules()
	var want := [["t_spear", 1], ["t_horse", 3], ["t_spear", 1], ["t_paladin", 5]]
	var ok := members.size() == 5
	for i in mini(4, members.size() - 1):
		var u: int = members[i + 1]
		var hp: float = Growth.stats_at(core.unit_defs[want[i][0]], want[i][1], {}, rules).hp
		ok = ok and sim.type_ids[sim.utype[u]] == want[i][0] and absf(float(sim.max_hp[u]) - hp) < 0.01
	_check(ok, "戦場の兵がそれぞれの兵種とレベルの能力で出る")
	sim.step()
	sim.alive[members[1]] = 0
	sim.growth.units[members[3]].level = 3
	var res := Battle.collect(sim, stage)
	var ranks: Array = res.get("growth", {}).get("p01", {}).get("troop_ranks", [])
	_check(ranks.map(func(r: Array) -> Array: return [r[0], Growth.rank_troop(r, "t_spear")])
		== [[3, "t_horse"], [3, "t_spear"], [5, "t_paladin"]], "倒れた兵が抜け、生き残りは元の並び・兵種のまま戻る（%s）" % str(ranks))
	res.survivors.p01.leader = true
	core.apply_battle(attack, res)
	_check(p.troops == 3 and (p.troop_ranks as Array).map(func(r: Array) -> String: return Growth.rank_troop(r, "t_spear"))
		== ["t_horse", "t_horse", "t_paladin"] and res.get("troop_changes", {}).get("p01") == [["t_spear", "t_horse", 1]],
		"戦闘で条件に届いた兵は戦果で自動転職する（%s）" % str(p.troop_ranks))


# 隊長の転職：CPU は先頭へ自動、プレイヤーは選ぶ。能力は新兵種＋レベル分＋伸ばした分。
func _leader_change(core) -> void:
	var mine: Dictionary = core.persons.p01
	var cpu: Dictionary = core.persons.p07
	for p: Dictionary in [mine, cpu]:
		p.leader = "t_sword"
		p.level = 3
		p.exp = 7
	mine.battle_bonuses = {"hp": 30}
	mine.battle_skill = "keep_me"
	var res := {}
	core._apply_class_changes(["p01", "p07"], res)
	_check(cpu.leader == "t_knight" and res.get("class_changes", {}).get("p07") == ["t_sword", "t_knight"],
		"CPU の隊長は先頭の転職先へ自動で転職")
	_check(mine.leader == "t_sword" and core.class_change_options("p01") == ["t_knight", "t_lancer"],
		"プレイヤーの隊長は自動では変えず、選べる転職先を返す")
	_check(not core.change_person_class("p01", "t_paladin").is_empty() and mine.leader == "t_sword", "届いていない兵種には転職できない")
	_check(core.change_person_class("p01", "t_lancer").is_empty() and mine.leader == "t_lancer" and mine.level == 3
		and mine.exp == 7 and mine.battle_bonuses == {"hp": 30} and mine.battle_skill == "keep_me",
		"転職は兵種だけを替える（レベル・経験値・伸ばした分・個人技はそのまま）")
	mine.erase("battle_skill")
	var attack: Dictionary = core.make_attack(["p01"], _enemy_base(core, mine))
	var stage: Dictionary = Battle.build_stage(core, attack, "")
	var sim := _sim(stage)
	var leader: int = sim.squad_members[sim.stage_squad_ids[0]][0]
	var hp: float = Growth.stats_at(core.unit_defs.t_lancer, 3, {}, core.growth_rules()).hp + 30.0
	_check(stage.squads[0].leader == "t_lancer" and absf(float(sim.max_hp[leader]) - hp) < 0.01,
		"転職後の能力は新しい兵種＋レベル分＋伸ばした分（%s / %s）" % [sim.max_hp[leader], hp])


func _sim(stage: Dictionary) -> Sim:
	var data := Loader.load_all(stage)
	var m := Map.new()
	m.setup(data.map, data.terrains, data.rules, data.objects)
	var sim := Sim.new()
	sim.setup(m, data.stage, data.units, data.rules, int(stage._seed) & 0x7fffffff, data.gimmicks, data.effects, data.move_types)
	sim.set_auto(0, false)
	sim.set_auto(1, false)
	return sim


func _enemy_base(core, p: Dictionary) -> String:
	for bid: String in core.base_order:
		if String(core.bases[bid].owner) != String(p.faction) and not core.persons_in(bid, core.bases[bid].owner).is_empty():
			return bid
	return ""


func _person(save: Dictionary, id: String) -> Dictionary:
	for person: Dictionary in save.persons:
		if person.id == id:
			return person
	return {}


func _check(ok: bool, title: String) -> bool:
	print(("ok " if ok else "NG ") + title)
	if ok:
		passed += 1
	else:
		failed += 1
	return ok
