# 勢力併合は実行時点の領有と人材を移し、同じ章の変更を一括で検査する。
extends SceneTree

const Loader := preload("res://scripts/data_loader.gd")
const Strategy := preload("res://scripts/strategy/strategy_data.gd")
const Flow := preload("res://scripts/strategy/scenario_event.gd")
const WORK := "res://data/strategy/harbor_union.json"
var passed := 0
var failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var doc: Dictionary = Loader.load_json(WORK)
	var core = Strategy.make_core(doc)
	core.new_game(87)
	core.faction("ferrymen").money = 71
	core.faction("coast").money = 108
	core.apply_world_changes({"relations": [["coast", "ridge", "allied"], ["ferrymen", "ridge", "truce"]],
		"timed_truces": [["ridge", "coast", 3, true]]})
	var initial_person: Dictionary = core.persons.toki.duplicate(true)
	_check(_effect(core, 'merge_factions("ferrymen", "coast")' + "\n" + 'transfer_base("port", "coast", "ridge")') == false
		and core.bases.tower.owner == "coast" and core.faction("coast").alive, "後の変更が誤りなら併合も実行しない")
	_check(not _effect(core, 'merge_factions("coast", "coast")') and not _effect(core, 'merge_factions("missing", "coast")'),
		"同じ勢力と存在しない勢力は拒否する")
	var flow := Flow.new()
	_bind(flow, core)
	var chapter: Dictionary = doc.events[0]
	_check(flow.start(chapter) and flow.next(), "章から拠点と人材を移した直後に併合する")
	_check(core.bases.warehouse.owner == "ferrymen" and core.persons.suzu.faction == "ferrymen"
		and core.bases.tower.owner == "ferrymen" and core.persons.nagi.faction == "ferrymen",
		"その時点の全拠点と、別勢力の領内にいる所属人材も引き継ぐ")
	_check(core.persons.toki == initial_person.merged({"faction": "ferrymen"}, true) and core.persons.suzu.base == "warehouse",
		"人材のID・位置・兵種・兵数・能力を維持する")
	_check(core.faction("ferrymen").money == 71 and core.faction("ferrymen").capital == "port"
		and core.faction("ferrymen").leader_person == "mio" and not core.faction("coast").alive
		and core.game_over.is_empty(), "存続側の資金と本拠地と指揮役を維持し、第三勢力も残る")
	_check(flow.next() and flow.current_id == "ready", "次の会話で活動状態と新しい領有を読める")
	_check(not _effect(core, 'merge_factions("ferrymen", "coast")'), "消滅済みの勢力を二度併合できない")
	_check(core.faction_relation("ferrymen", "ridge") == "truce"
		and core.faction_relation("coast", "ridge") == "hostile" and core.timed_truces.is_empty(),
		"消滅側の同盟と期限付き停戦は残らず、存続側と第三勢力の停戦は維持する")
	var restored = Strategy.make_core(doc)
	_check(restored.from_dict(JSON.parse_string(JSON.stringify(core.to_dict()))).is_empty()
		and restored.persons.toki.faction == "ferrymen" and not restored.faction("coast").alive,
		"通常の保存を開き直しても併合が残る")
	var month: int = restored.round_no
	restored.end_faction_turn()
	_check(restored.current_faction() == "ridge" and restored.round_no == month, "当月も消滅した勢力の番を飛ばす")
	restored.end_faction_turn()
	_check("coast" not in restored.turn_order and restored.round_no == month + 1, "翌月の行動順に出ない")
	var during_turn = Strategy.make_core(doc)
	during_turn.new_game(87)
	during_turn.end_faction_turn()
	_check(during_turn.current_faction() == "coast", "併合前に消滅側の手番を開始する")
	var balance: int = during_turn.faction("ferrymen").money
	_check(_effect(during_turn, 'merge_factions("ferrymen", "coast")') and during_turn.current_faction() == "ridge"
		and during_turn.faction("ferrymen").money == balance, "手番の途中の消滅で次へ進み、存続側に収入を二重に入れない")
	var losing = Strategy.make_core(doc)
	for group: Dictionary in losing.scenario.factions:
		group.player = group.id == "coast"
	losing.new_game(87)
	_check(_effect(losing, 'merge_factions("ferrymen", "coast")') and losing.game_over == "lose",
		"プレイヤー勢力が併合されたときは通常の敗北を扱う")
	var winning = Strategy.make_core(doc)
	for group: Dictionary in winning.scenario.factions:
		group.player = group.id == "ferrymen"
	winning.new_game(87)
	_check(_effect(winning, 'merge_factions("coast", "ridge")\nmerge_factions("ferrymen", "coast")')
		and winning.game_over == "win" and winning.bases.ridge_keep.owner == "ferrymen",
		"併合の連鎖で最後の敵対勢力が消滅したときに勝利を確定する")
	_check(_continued_after_win(doc), "仮の勝利後に新勢力が登場しても、再開手番の収入と行動状態を維持する")
	var inactive = Strategy.make_core(doc)
	for group: Dictionary in inactive.scenario.factions:
		if group.id == "coast":
			group.dormant = true
		elif group.id == "ridge":
			group.neutral = true
	inactive.new_game(87)
	_check(not _effect(inactive, 'merge_factions("ferrymen", "coast")')
		and not _effect(inactive, 'merge_factions("ferrymen", "ridge")'), "休眠勢力と中立勢力は併合の対象外")
	print("章の勢力併合 成功 %d、失敗 %d" % [passed, failed])
	quit(1 if failed else 0)


# 同盟しか残らず勝利した後でも、章が新しい戦いを始めることがある。
func _continued_after_win(doc: Dictionary) -> bool:
	var continued = Strategy.make_core(doc)
	for group: Dictionary in continued.scenario.factions:
		group.player = group.id == "ferrymen"
	continued.scenario.factions.append({"id": "reserve", "name": "援軍", "dormant": true,
		"money": 0, "initiative": 0})
	continued.new_game(87)
	continued.apply_world_changes({"relations": [["ferrymen", "ridge", "allied"]]})
	continued.end_faction_turn()
	if continued.current_faction() != "coast":
		return false
	continued.persons.suzu.acted = true
	var before: int = continued.faction("ridge").money
	var income: int = continued.income_of("ridge")
	if not _effect(continued, 'merge_factions("ferrymen", "coast")') or continued.game_over != "win":
		return false
	return _effect(continued, 'activate_faction("reserve", "tower")\ntransfer_base("tower", "ferrymen", "reserve")') \
		and continued.game_over.is_empty() and continued.current_faction() == "ridge" \
		and not continued.persons.suzu.acted and continued.faction("ridge").money == before + income


func _bind(flow: Flow, core) -> void:
	flow.apply_world_changes = core.apply_world_changes
	flow.world_state = func() -> Dictionary:
		return Flow.world_facts(core.bases.values(), core.persons.values(), {}, core.factions)


func _effect(core, source: String) -> bool:
	var flow := Flow.new()
	_bind(flow, core)
	return flow.start({"id": "test", "name": "併合の試験", "start": "change", "nodes": [
		{"id": "change", "kind": "lua_effect", "lua": source, "next": "end"},
		{"id": "end", "kind": "end", "text": "完了"},
	]})


func _check(ok: bool, label: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
	print(("OK " if ok else "NG ") + label)
