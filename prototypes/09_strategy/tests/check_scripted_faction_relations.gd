extends SceneTree

const Data := preload("res://scripts/strategy/strategy_data.gd")
const Editor := preload("res://scripts/strategy/scenario_event_editor.gd")
const Loader := preload("res://scripts/data_loader.gd")
const Battle := preload("res://scripts/strategy/strategy_battle.gd")
const Flow := preload("res://scripts/strategy/scenario_event.gd")
const Active := preload("res://scripts/strategy/active_battle_save.gd")

var passed := 0
var failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var core = Data.make_core()
	core.new_game(753)
	if not _check(core.has_method("faction_relation"), "勢力間の関係を読める"):
		_finish()
		return
	var attack: Dictionary = core.make_attack(["p01"], "b15")
	var a: String = attack.attacker
	var factions: Array = core.factions.filter(func(f): return f.id != a and not f.get("neutral", false))
	var b: String = factions[0].id
	core.bases[attack.to].owner = b
	for id: String in attack.defenders:
		core.persons[id].faction = b
	attack = core.make_attack(["p01"], "b15")
	var donor: String = core.faction_bases(b)[0]
	var support := "neighbor_support"
	if donor == attack.to:
		var others: Array = core.base_order.filter(func(id): return id not in [attack.from, attack.to])
		donor = others[0]
	core.bases[donor].owner = b
	if not core.roads[attack.to].has(donor):
		core.roads[attack.to].append(donor)
	var person: Dictionary = core.persons[attack.defenders[0]].duplicate()
	person.merge({"id": support, "base": donor, "faction": b, "acted": false}, true)
	core.persons[support] = person
	core.person_order.append(support)
	var other: String = core.factions.filter(func(f): return f.id not in [a, b] and not f.get("neutral", false))[0].id
	var flow := Flow.new()
	flow.world_state = _world.bind(core)
	flow.apply_world_changes = core.apply_world_changes
	var document := _event(a, b)
	_check(core.faction_relation(a, b) == "hostile", "従来の勢力は敵対")
	_check(flow.start(document) and core.faction_relation(a, b) == "allied"
		and core.faction_relation(b, a) == "allied", "Lua変更で双方向に同盟が成立する")
	_check(flow.next() and flow.current_id == "yes", "次の場面のLua条件が同盟を読める")
	_check(not core.can_attack(["p01"], attack.to).is_empty(), "同盟相手は攻められない")
	_cpu(core, a, b, attack.from, attack.to)
	var target: Dictionary = core.bases[attack.to]
	target.owner = other
	for id: String in attack.defenders:
		core.persons[id].faction = other
	var conflict: Dictionary = core.make_attack(["p01"], attack.to)
	_check(core.reinforcement_origins(conflict, "attack").has(support), "同盟拠点を援軍の候補に含める")
	var ready: Dictionary = core.with_reinforcements(conflict, "attack", [support])
	_check(not ready.is_empty() and ready.reinforcements[support] == donor, "援軍の出発地を保持する")
	_check(Active._valid_attack(core, ready), "同盟援軍が通常の途中セーブの出撃条件を通る")
	var stage := Battle.build_stage(core, ready, "attack")
	_check(stage._owners.has(support) and core.persons[support].faction == b, "同盟援軍を所属ごと保持して戦闘へ渡す")
	var restored = Data.make_core()
	var bytes := JSON.stringify(core.to_dict())
	_check(restored.from_dict(JSON.parse_string(bytes)).is_empty() and restored.faction_relation(a, b) == "allied",
		"戦略セーブを開き直しても同盟が残る")
	_check(not core.apply_world_changes({"relations": [[a, b, "truce"], [a, a, "hostile"]]}).is_empty()
		and core.faction_relation(a, b) == "allied", "無効な指定が混ざると変更しない")
	_check(core.apply_world_changes({"relations": [[b, a, "truce"]]}).is_empty()
		and not core.reinforcement_origins(conflict, "attack").has(support)
		and not Active._valid_attack(core, ready), "停戦だけでは援軍にできない")
	target.owner = b
	_check(not core.can_attack(["p01"], attack.to).is_empty(), "停戦相手にも出撃できない")
	_check(core.apply_world_changes({"relations": [[a, b, "hostile"]]}).is_empty()
		and core.can_attack(["p01"], attack.to).is_empty(), "敵対へ戻ると通常の出撃が可能")
	target.owner = other
	core.apply_world_changes({"relations": [[a, b, "allied"]]})
	core.apply_battle(ready, {"winner": "attack", "survivors": {support: {"leader": true, "troops": 2}}})
	_check(core.persons[support].base == donor and core.persons[support].faction == b and core.persons[support].troops == 2,
		"勝利しても同盟援軍は元の勢力・拠点へ帰還する")
	var player: String = core.player_faction()
	for group: Dictionary in core.factions:
		if group.id not in [player, b]:
			group.alive = false
	if player != b:
		core.game_over = ""
		core.apply_world_changes({"relations": [[player, b, "truce"]]})
		core._check_end()
		_check(core.game_over.is_empty(), "停戦中の勢力が残ると統一は未決着")
		core.apply_world_changes({"relations": [[player, b, "allied"]]})
		core._check_end()
		_check(core.game_over == "win", "残る勢力が同盟だけなら通常の統一が成立")
	if DisplayServer.get_name() != "headless":
		await _author()
	_finish()


func _event(a: String, b: String) -> Dictionary:
	var ids := [a, b]
	return {"start": "treaty", "nodes": [
		{"id": "treaty", "kind": "lua_effect", "lua": "set_faction_relation('%s','%s','allied')" % ids, "next": "interlude"},
		{"id": "interlude", "kind": "dialogue", "text": "援軍派遣の約束", "next": "test"},
		{"id": "test", "kind": "branch", "lua": "return faction_relation('%s','%s') == 'allied'" % ids, "yes": "yes", "no": "no"},
		{"id": "yes", "kind": "end", "text": "同盟した"}, {"id": "no", "kind": "end", "text": "同盟なし"}]}


func _world(core) -> Dictionary:
	return Flow.world_facts(core.bases.values(), core.persons.values(),
		{"year": core.year, "month": core.month}, core.factions, core.faction_relations)


func _check(ok: bool, label: String) -> bool:
	if ok:
		passed += 1
	else:
		failed += 1
		print("FAIL ", label)
	return ok


func _finish() -> void:
	print("勢力の関係　成功 %d、失敗 %d" % [passed, failed])
	quit(1 if failed else 0)

func _cpu(core, faction: String, neighbor: String, source: String, target: String) -> void:
	var money: int = core.faction(faction).money
	core.faction(faction).money = 0
	var original: Dictionary = core.roads.duplicate(true)
	for id: String in core.faction_bases(faction):
		core.roads[id] = []
	core.roads[source] = [target]
	for p: Dictionary in core.persons_in(source, faction):
		p.troops = 30
	for p: Dictionary in core.persons_in(target, neighbor):
		p.troops = 0
	_check(core.cpu_next(faction).get("type") != "attack", "CPUの出撃候補から同盟拠点を外す")
	core.apply_world_changes({"relations": [[faction, neighbor, "truce"]]})
	_check(core.cpu_next(faction).get("type") != "attack", "CPUの出撃候補から停戦拠点を外す")
	core.apply_world_changes({"relations": [[faction, neighbor, "hostile"]]})
	var action: Dictionary = core.cpu_next(faction)
	_check(action.get("type") == "attack" and action.get("to") == target, "敵対へ戻すとCPUが攻める同じ拠点")
	core.apply_world_changes({"relations": [[faction, neighbor, "allied"]]})
	core.faction(faction).money = money
	core.roads = original


func _author() -> void:
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(1920, 1080)
	var data: Dictionary = Loader.load_json("res://data/strategy/city_workshop.json")
	var authored := _event("blue", "red")
	authored.merge({"id": "treaty_example", "name": "渡し場の同盟"})
	data.events = [authored]
	data.intro_events = {"blue": authored.id, "red": authored.id}
	authored.nodes[0].lua = ""
	var editor := Editor.new()
	editor.scenario = data
	root.add_child(editor)
	var input := editor.find_child("ScenarioEffectLua", true, false) as CodeEdit
	if not _check(input != null, "作者画面で関係を変更するLua入力を開く"):
		editor.queue_free()
		return
	input.text = "set_faction_relation('blue', 'red', 'allied')"
	input.text_changed.emit()
	_check(authored.nodes[0].lua.contains("set_faction_relation"), "作者のLua入力を作品に残す")
	await process_frame
	await RenderingServer.frame_post_draw
	var capture := OS.get_environment("VAHREN_RELATION_CAPTURE")
	if not capture.is_empty():
		root.get_texture().get_image().save_png(capture)
	editor._play()
	await process_frame
	if _check(is_instance_valid(editor._preview) and editor._preview.flow.current_id == "interlude",
			"下見で同盟の変更を受け付ける"):
		_check(editor._preview.flow.next() and editor._preview.flow.current_id == "yes",
			"同じ下見で進むと、新しい関係を読んで分岐する")
	editor.queue_free()
	await process_frame
