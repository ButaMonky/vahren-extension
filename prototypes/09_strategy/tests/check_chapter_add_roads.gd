extends SceneTree

const Loader := preload("res://scripts/data_loader.gd")
const Strategy := preload("res://scripts/strategy/strategy_data.gd")
const Flow := preload("res://scripts/strategy/scenario_event.gd")

var passed := 0
var failed := 0


func _initialize() -> void:
	var doc: Dictionary = Loader.load_json("res://data/strategy/bridge_repair.json")
	var game = _game(doc)
	_check(not game.is_road_active("depot", "tower") and not game.to_dict().has("added_roads"), "初期地図では二つの拠点は離れている")
	var flow := _effect(game, 'add_road("depot", "tower")',
		'return road_is_open("depot", "tower") and road_is_open("tower", "depot")')
	_check(flow.problem.is_empty() and flow.current_id == "yes", "同じ章の続く条件から新しい両方向の道を読める")
	_check(game.is_road_active("depot", "tower") and game.is_road_active("tower", "depot") and ["depot", "tower"] in game.active_road_pairs,
		"地図の表示と出撃に同じ新しい道を使う")
	_check(not game.to_dict().has("blocked_roads") and game.to_dict().get("added_roads") == [["depot", "tower"]], "新しい道を作品と別の戦略セーブに記録")
	_check(not ["depot", "tower"] in doc.roads, "作者の初期地図データは変更しない")
	_check(game.retreat_destinations("tower", "ferrymen").has("depot"), "新しい通常道も自領への退却先をつなぐ")
	var order = _game(doc)
	_check(not _effect(order, 'set_road_open("depot", "tower", false)\nadd_road("depot", "tower")').problem.is_empty()
		and not order.to_dict().has("added_roads"), "登録前に開閉を指定した場合は道を作らない")
	_check(_effect(order, 'add_road("tower", "depot")\nset_road_open("depot", "tower", false)',
		'return road_is_open("depot", "tower") == false').current_id == "yes"
		and not order.is_road_active("depot", "tower"), "同じ場面で新設してから閉鎖すると下見と実際が一致")
	_check(not _effect(order, 'add_road("depot", "depot")').problem.is_empty(), "同じ拠点の両端は受け付けない")
	_check(_effect(game, 'add_road("tower", "depot")\nset_road_open("tower", "depot", false)',
		'return road_is_open("depot", "tower") == false').current_id == "yes"
		and not game.is_road_active("depot", "tower") and game.to_dict().get("added_roads") == [["depot", "tower"]],
		"逆方向の再指定で増やさず、開閉を設定して条件で読める")
	_check(not game.retreat_destinations("tower", "ferrymen").has("depot"), "閉鎖すると新しい道からも退却できない")
	var restored = _game(doc)
	var snapshot: Dictionary = JSON.parse_string(JSON.stringify(game.to_dict()))
	_check(restored.from_dict(snapshot).is_empty() and not restored.is_road_active("depot", "tower"), "閉鎖と登録を一緒に再開")
	_check(_effect(restored, 'set_road_open("depot", "tower", true)').problem.is_empty()
		and restored.is_road_active("tower", "depot"), "新しい道を再開後に開ける")
	_check(not _effect(restored, 'add_road("depot", "pass")\nadd_road("tower", "missing")').problem.is_empty()
		and not restored.is_road_active("depot", "pass"), "存在しない拠点が一緒なら全件を取り消す")
	var malformed := snapshot.duplicate(true)
	malformed.added_roads = [["depot", "tower"], ["tower", "depot"]]
	_check(not restored.from_dict(malformed).is_empty() and restored.is_road_active("depot", "tower"), "同じ道の逆向き重複を読まず、状態を維持")
	malformed.added_roads = [["port", "tower"]]
	_check(not restored.from_dict(malformed).is_empty(), "初期地図と重複した追加の記録を拒否")
	_check(restored.from_dict(_game(doc).to_dict()).is_empty() and not restored.is_road_active("tower", "depot"), "旧セーブは初期地図の道で開く")
	var hidden := doc.duplicate(true)
	hidden.bases[2].chapter_hidden = true
	var closed = _game(hidden)
	_check(_effect(closed, 'add_road("depot", "tower")', 'return road_is_open("depot", "tower") == false').current_id == "yes"
		and not closed.is_road_active("depot", "tower"), "非公開の拠点への道は描かない")
	_check(_effect(closed, 'set_base_visible("depot", true)').problem.is_empty() and closed.is_road_active("depot", "tower"),
		"拠点を公開すると登録済みの新道が使える")
	var castle := doc.duplicate(true)
	castle.bases[2].hidden_until_revealed = true
	var special = _game(castle)
	_check(not _effect(special, 'add_road("depot", "tower")').problem.is_empty(), "出現時に攻め口を選ぶ城に通常の道を追加しない")
	print("章で新しい道 成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed > 0))


func _game(doc: Dictionary):
	var game = Strategy.make_core(doc)
	game.new_game(45)
	return game


func _effect(game, source: String, condition := "return true") -> Flow:
	var flow := Flow.new()
	flow.world_state = func():
		var pairs: Array = game.road_pairs()
		return Flow.world_facts(game.bases.values(), game.persons.values(), {}, [], [], [], Flow.road_facts(pairs, game.roads))
	flow.apply_world_changes = game.apply_world_changes
	flow.start({"id": "road", "name": "山道", "start": "create", "nodes": [
		{"id": "create", "kind": "lua_effect", "lua": source, "next": "check"},
		{"id": "check", "kind": "branch", "lua": condition, "yes": "yes", "no": "no"},
		{"id": "yes", "kind": "end", "text": "道"},
		{"id": "no", "kind": "end", "text": "回り道"},
	]})
	return flow


func _check(ok: bool, label: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
	print(("OK " if ok else "NG ") + label)
