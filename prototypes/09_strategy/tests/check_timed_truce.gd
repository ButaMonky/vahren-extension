# 月の経過と方向の違いを、章Lua・通常出撃・保存再開で確かめる。
extends SceneTree

const Strategy := preload("res://scripts/strategy/strategy_data.gd")
const Flow := preload("res://scripts/strategy/scenario_event.gd")
var passed := 0
var failed := 0


# オートロードの準備後に始める。
func _initialize() -> void:
	_run.call_deferred()


# 既存の永続的な関係と、期限付きの出撃制限を組み合わせる。
func _run() -> void:
	var core = Strategy.make_core()
	core.new_game(690)
	var attack: Dictionary = core.make_attack(["p01"], "b15")
	var a: String = attack.attacker
	var b: String = attack.defender
	var previous_round: int = core.round_no
	var commander: String = attack.defenders[0]
	_check(core.can_attack(["p01"], "b15").is_empty() and core.can_attack([commander], attack.from).is_empty(),
		"停戦前は双方から進撃できる")
	var clause := "set_timed_truce('%s','%s',1,true)" % [a, b]
	var flow := _event(core, clause)
	_check(flow.problem.is_empty(), "章から片方向の停戦を締結")
	_check(not core.can_attack(["p01"], "b15").is_empty() and core.can_attack([commander], attack.from).is_empty(),
		"指定した側だけ出撃できない")
	_check(core._is_front_against(a, b), "こちらから出撃できなくても相手から攻められる境目は前線にする")
	_check(flow.next() and flow.current_id == "yes", "次の場面のLuaが方向と残り月数を読む")
	var frozen: String = core.state_hash()
	_check(not _event(core, clause + "\nset_timed_truce('missing','%s',1)" % b).problem.is_empty()
		and core.state_hash() == frozen, "誤りを含む処理は停戦・期限を変更しない")
	var renewed = Strategy.make_core()
	var save: Dictionary = JSON.parse_string(JSON.stringify(core.to_dict()))
	_check(renewed.from_dict(save).is_empty() and not renewed.can_attack(["p01"], "b15").is_empty()
		and renewed.can_attack([commander], attack.from).is_empty(), "保存と再開で方向が残る")
	var invalid := save.duplicate(true)
	invalid.timed_truces.append(invalid.timed_truces[0].duplicate())
	var restored_hash: String = renewed.state_hash()
	_check(not renewed.from_dict(invalid).is_empty() and renewed.state_hash() == restored_hash,
		"方向が重複する保存記録を拒み、再開済みの戦略を維持する")
	_check(not _event(core, "set_timed_truce('%s','%s',0.5)" % [a,b]).problem.is_empty()
		and not _event(core, "set_timed_truce('%s','%s',121)" % [a,b]).problem.is_empty(),
		"小数と上限を超える期間を拒む")
	_check(not _event(core, "set_timed_truce('%s','%s',0)\nopen_road('missing','invalid')" % [a,b]).problem.is_empty()
		and core.state_hash() == frozen, "別の世界変更が失敗した場合も停戦を解除しない")
	while renewed.round_no == previous_round:
		renewed.end_faction_turn()
	_check(renewed.can_attack(["p01"], "b15").is_empty(), "翌月に期限切れとなり出撃を再開できる")
	_check(_event(renewed, "set_timed_truce('%s','%s',2)" % [a, b]).problem.is_empty()
		and not renewed.can_target_faction(a, b) and not renewed.can_target_faction(b, a), "方向を省くと両方向が止まる")
	_check(_event(renewed, "set_faction_relation('%s','%s','truce')\nset_timed_truce('%s','%s',0)" % [a,b,a,b]).problem.is_empty()
		and renewed.faction_relation(a, b) == "truce" and not renewed.can_target_faction(a, b),
		"期限つき停戦を解除しても無期限の停戦は残る")
	_reinforcements(core, a, b, attack)
	print("期限つき停戦 成功 %d、失敗 %d" % [passed, failed])
	quit(1 if failed else 0)


# 同盟援軍が攻め手として停戦を迂回せず、防衛には参加できることを確認する。
func _reinforcements(core, a: String, b: String, original: Dictionary) -> void:
	var ally: String = core.factions.filter(func(faction): return faction.id not in [a, b] and not faction.get("neutral", false))[0].id
	core.apply_world_changes({"relations": [[a, ally, "allied"]]})
	var from: String = core.base_order.filter(func(id): return id not in [original.from, original.to])[0]
	var target := {"attacker": ally, "defender": b, "from": from, "to": original.to}
	var defensive := {"attacker": b, "defender": ally, "from": from, "to": original.to}
	_check(not core.reinforcement_origins(target, "attack").has("p01")
		and core.reinforcement_origins(defensive, "defend").has("p01"),
		"攻めの援軍からは外れ、防衛の援軍には参加できる")


# 製品の章処理で変更を適用し、同じ章の後続条件から参照する。
func _event(core, source: String) -> Flow:
	var flow := Flow.new()
	flow.apply_world_changes = core.apply_world_changes
	flow.world_state = func(): return Flow.world_facts(core.bases.values(), core.persons.values(),
		{"year": core.year, "month": core.month, "round": core.round_no}, core.factions, core.faction_relations, core.timed_truces)
	var a: String = core.persons.p01.faction
	var b: String = core.bases.b15.owner
	flow.start({"id": "test", "name": "試験", "start": "change", "nodes": [
		{"id": "change", "kind": "lua_effect", "lua": source, "next": "wait"},
		{"id": "wait", "kind": "dialogue", "text": "停戦を確認する。", "next": "query"},
		{"id": "query", "kind": "branch", "lua": "return truce_months_remaining('%s','%s') == 1 and truce_months_remaining('%s','%s') == 0" % [a,b,b,a], "yes": "yes", "no": "no"},
		{"id": "yes", "kind": "end", "text": "成立"}, {"id": "no", "kind": "end", "text": "未成立"},
	]})
	return flow


# 成功と失敗を集計する。
func _check(ok: bool, label: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
	print(("OK " if ok else "NG ") + label)
