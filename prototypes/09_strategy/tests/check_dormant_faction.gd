# 物語の途中で登場する勢力を、初期状態・章の変更・出撃で確認する。
extends SceneTree

const Loader := preload("res://scripts/data_loader.gd")
const Strategy := preload("res://scripts/strategy/strategy_data.gd")
const Flow := preload("res://scripts/strategy/scenario_event.gd")
const Inspector := preload("res://scripts/strategy/scenario_project_inspector.gd")
const CODE := """
activate_faction('lanterns', 'b15')
transfer_base('b15', 'wild', 'lanterns')
transfer_person('m04', 'wild', 'lanterns')
set_faction_leader('lanterns', 'm04')
"""
var passed := 0
var failed := 0


# 読み込み後に試験を実行する。
func _initialize() -> void:
	_run.call_deferred()


# 同じ章の変更が保存・再開と最初の編成に反映されることを確かめる。
func _run() -> void:
	var doc: Dictionary = Loader.load_json("res://data/strategy/scenario.json")
	doc.factions.append({"id": "lanterns", "name": "灯台衆", "color": "#d6ba66",
		"initiative": 60, "money": 360, "dormant": true})
	var resident: Dictionary = doc.persons[0].merged({"id": "reserve_lantern", "faction": "lanterns", "base": "b15"}, true)
	doc.persons.append(resident)
	var core = Strategy.make_core(doc)
	core.new_game(600)
	_check(not core.faction("lanterns").alive and not core.turn_order.has("lanterns")
		and core.faction("lanterns").money == 360, "開始時には新勢力に行動・収入がない")
	_check(not core.persons_in("b15").any(func(p: Dictionary) -> bool: return p.id == "reserve_lantern"),
		"休眠勢力に登録した人材は公開拠点の一覧に出ない")
	var original: String = core.state_hash()
	for source in [
		"activate_faction('unknown', 'b15')",
		"activate_faction('lanterns', 'b15')",
		"activate_faction('red', 'b15')",
		CODE + "\ntransfer_person('unknown', 'red', 'lanterns')",
	]:
		_check(not _event(core, source) and core.state_hash() == original, "誤った登場を全体で取り消す")
	_check(Flow.evaluate_condition("activate_faction('lanterns', 'b15')\nreturn true", {}) is String,
		"条件Luaでは勢力を登場させられない")
	var roster: Dictionary = core.persons.m04.duplicate()
	_check(_event(core, CODE), "作品の章から登場・移管・指揮を適用")
	var active: Dictionary = core.faction("lanterns")
	_check(active.alive and not active.get("dormant", true) and active.get("capital") == "b15"
		and active.get("leader_person") == "m04" and core.bases.b15.owner == "lanterns"
		and core.persons.m04.faction == "lanterns" and core.persons.m04.troops == roster.troops,
		"本拠地、指揮と所属がそろい、隊の人数を維持")
	_check(core.persons_in("b15", "lanterns").any(func(p: Dictionary) -> bool: return p.id == "reserve_lantern"),
		"勢力が成立すると、先に登録した人材も拠点に現れる")
	var snapshot: Dictionary = JSON.parse_string(JSON.stringify(core.to_dict()))
	var loaded = Strategy.make_core(doc)
	_check(loaded.from_dict(snapshot).is_empty() and loaded.faction("lanterns").alive
		and loaded.bases.b15.owner == "lanterns", "保存して開き直しても成立した勢力が残る")
	var next_round: int = loaded.round_no + 1
	while loaded.round_no < next_round:
		loaded.end_faction_turn()
	_check(loaded.turn_order.count("lanterns") == 1, "次の月から行動順に一度だけ加わる")
	var battle: Dictionary = loaded.make_attack(["p01"], "b15")
	_check(battle.defender == "lanterns" and battle.defenders.has("m04"), "通常出撃で新勢力が防衛に入る")
	var sample: Dictionary = Loader.load_json("res://data/strategy/lantern_uprising.json")
	_check(not Inspector.inspect(sample).any(func(issue: Dictionary) -> bool: return issue.get("id") == "lanterns"),
		"作品検査で開始時に拠点を持たない休眠勢力を警告しない")
	sample.factions[0].player = true
	var revived = Strategy.make_core(sample)
	revived.new_game(600)
	revived._check_end()
	_check(revived.game_over == "win" and _event(revived, sample.events[0].nodes[1].lua)
		and revived.game_over.is_empty(), "新しい敵が登場すれば直前の勝利を再判定し、戦略を続ける")
	print("途中登場の勢力 成功 %d、失敗 %d" % [passed, failed])
	quit(1 if failed else 0)


# 通常の章のLua変更を通す。
func _event(core, source: String) -> bool:
	var flow := Flow.new()
	flow.apply_world_changes = core.apply_world_changes
	return flow.start({"id": "rise", "name": "灯台衆の成立", "start": "script", "nodes": [
		{"id": "script", "kind": "lua_effect", "lua": source, "next": "end"},
		{"id": "end", "kind": "end", "text": "本拠地に旗が立つ。"},
	]})


# 結果を集計する。
func _check(ok: bool, line: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
	print(("OK " if ok else "NG ") + line)
