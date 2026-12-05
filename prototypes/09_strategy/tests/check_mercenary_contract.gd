# 物語で結んだ人材の契約を保存し、更新と期限切れを確認する。
extends SceneTree

const Loader := preload("res://scripts/data_loader.gd")
const Strategy := preload("res://scripts/strategy/strategy_data.gd")
const Flow := preload("res://scripts/strategy/scenario_event.gd")
const WORK := "res://data/strategy/ferry_mercenary.json"
var passed := 0
var failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var doc: Dictionary = Loader.load_json(WORK)
	var core = Strategy.make_core(doc)
	core.new_game(690)
	var before: Dictionary = core.persons.nagi.duplicate(true)
	var money: int = core.faction("ferrymen").money
	_check(not _effect(core, 'add_faction_money("ferrymen", -25)\nset_mercenary_contract("nagi", "coast", 1)')
		and core.faction("ferrymen").money == money and core.persons.nagi == before,
		"雇い主の領内にいない新規契約は拒否し、同じ場面の資金変更も適用しない")
	_check(not _effect(core, 'set_mercenary_contract("mio", "ferrymen", 1)')
		and not _effect(core, 'set_mercenary_contract("nagi", "ferrymen", 1.5)'), "所属済みの人材と端数の月数を拒否")
	var flow := Flow.new()
	_bind(flow, core)
	_check(flow.start(doc.events[0]) and flow.next() and flow.current_id == "signed"
		and core.faction("ferrymen").money == money - 25 and core.persons.nagi.faction == "ferrymen",
		"章の会話を通り人材と報酬を確定する")
	_check(flow.next() and flow.current_id == "ready" and core.can_attack(["nagi"], "tower").is_empty(),
		"次の会話で契約を読み、同じ月から通常出撃できる")
	var known: Variant = Flow.evaluate_condition('return mercenary_contract_months("mio") == 0 and mercenary_contract_months("missing") == nil',
		{"world": _world(core)})
	_check(known is bool and known, "既知の非契約者と存在しないIDを区別して読む")
	var restored = Strategy.make_core(doc)
	_check(restored.from_dict(JSON.parse_string(JSON.stringify(core.to_dict()))).is_empty()
		and _remaining(restored) == 1 and restored.persons.nagi.troops == before.troops, "保存再開で期限と元の編成が残る")
	var broken_save: Dictionary = core.to_dict().duplicate(true)
	for entry: Dictionary in broken_save.persons:
		if entry.id == "nagi":
			entry.mercenary_contract.expires_round = broken_save.round
	_check(not Strategy.make_core(doc).from_dict(broken_save).is_empty(), "満了済みの契約が残った不正な保存を拒否")
	var round: int = restored.round_no
	while restored.round_no == round:
		restored.end_faction_turn()
	_check(_remaining(restored) == 0 and restored.persons.nagi.faction == "" and restored.persons.nagi.base == before.base
		and restored.persons.nagi.troops == before.troops and restored.persons.nagi.leader == before.leader,
		"新しい月の開始でその場の在野に戻り、兵と兵種を維持する")
	_check(_effect(core, 'set_mercenary_contract("nagi", "ferrymen", 3)') and _remaining(core) == 3,
		"同じ勢力は契約を更新できる")
	_check(not _effect(core, 'set_mercenary_contract("nagi", "coast", 0)') and _remaining(core) == 3,
		"他勢力からは契約を解除できない")
	_check(_effect(core, 'set_mercenary_contract("nagi", "ferrymen", 0)') and core.persons.nagi.faction == "" and _remaining(core) == 0,
		"作者が契約を解除すると、その場の在野に戻る")
	var transferred = Strategy.make_core(doc)
	transferred.new_game(690)
	_check(_effect(transferred, 'set_mercenary_contract("nagi", "ferrymen", 1)')
		and not _effect(transferred, 'set_faction_leader("ferrymen", "nagi")'),
		"期限が来る傭兵を勢力全体の指揮役に設定できない")
	_check(_effect(transferred, 'transfer_person("nagi", "ferrymen", "coast")')
		and transferred.persons.nagi.faction == "coast" and _remaining(transferred) == 0,
		"後の章で移管すると古い契約を破棄し、期限で新しい所属を消さない")
	print("章の傭兵契約 成功 %d、失敗 %d" % [passed, failed])
	quit(1 if failed else 0)


func _world(core) -> Dictionary:
	return Flow.world_facts(core.bases.values(), core.persons.values(), {"round": core.round_no}, core.factions)


func _bind(flow: Flow, core) -> void:
	flow.apply_world_changes = core.apply_world_changes
	flow.world_state = func() -> Dictionary: return _world(core)


func _remaining(core) -> Variant:
	return _world(core).get("contract_months", {}).get("nagi", -1)


func _effect(core, source: String) -> bool:
	var flow := Flow.new()
	_bind(flow, core)
	return flow.start({"id": "test", "name": "契約", "start": "change", "nodes": [
		{"id": "change", "kind": "lua_effect", "lua": source, "next": "end"},
		{"id": "end", "kind": "end", "text": "完了"},
	]})


func _check(ok: bool, label: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
	print(("OK " if ok else "NG ") + label)
