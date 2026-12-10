extends "res://tests/check_city_campaign.gd"

const DEMO_MAP := "maps/town_workshop_bridge.json"


func _run() -> void:
	change_scene_to_file("res://scenes/strategy.tscn")
	await scene_changed
	var game := current_scene
	game.set_process(false)
	_check(_press(game.dialog, "水路の街の見本を遊ぶ"), "元の見本をタイトルから選べる")
	_check(game._workshop_scenario.name == "鐘が鳴る前に", "元の見本の名前を保つ")
	_check(_press(game.dialog, "木橋の戦いの見本を遊ぶ"), "木橋の見本をタイトルから選べる")
	_check(game._workshop_scenario.name.ends_with("（木橋の戦い）"), "選んだ見本をタイトルに表示する")
	_check(_press(game.dialog, "戦略地図を作る"), "選んだ見本の編集に進める")
	var editor: Control = game.get_child(game.get_child_count() - 1)
	_check(editor.doc.get_base("workshop_city").maps.default == DEMO_MAP
		and editor.doc.data.events[0].nodes[0].id == "opening", "編集画面に木橋の地図と戦略イベントが入っている")
	editor.close_requested.emit()
	await process_frame
	var faction_name := ""
	for faction: Dictionary in game._workshop_scenario.factions:
		if faction.id == "blue":
			faction_name = faction.name
	_check(not faction_name.is_empty() and _press(game.dialog, faction_name + "　", true),
		"勢力を選んでゲームを始める")
	var intro: Control = game._story_view
	_check(intro != null and intro.flow.current().id == "opening", "ゲームで最初の演出が再生される")
	intro._advance()
	intro._advance()
	intro._footer.get_child(1).pressed.emit()
	intro._footer.get_child(1).pressed.emit()
	var core = game.core
	var attack: Dictionary = core.make_attack(["pilot", "escort"], "workshop_city")
	attack.seed = 41902
	core.weather["center"] = "clear"
	var stage := Battle.build_stage(core, attack, "attack")
	_check(stage.map == DEMO_MAP, "拠点への出撃で木橋の地図が選ばれる")
	game._fight(attack, stage)
	await scene_changed
	var battle := current_scene
	battle.paused = true
	var sim = battle.sim
	var bridge: Dictionary = sim.map.object_by_event_name("水路の木橋")
	while sim.winner == -1 and sim.tick < 9200:
		sim.step()
	_check(bridge.id == "bridge_debris" and sim.winner == 0,
		"見本では橋が崩れ、戦闘に勝利する")
	battle._back_to_strategy()
	await scene_changed
	game = current_scene
	game.set_process(false)
	game._close_dialog()
	game._process(0.0)
	var after: Control = game._story_view
	_check(after != null and after.flow.current().id == "bridge_collapse_return",
		"同じ勝利でも橋が崩れたときは復旧の会話へ進む")
	if after != null and after.flow.current().id == "bridge_collapse_return":
		after._advance()
		_check(after.flow.current().id == "return_home", "復旧の会話のあとに帰還の演出へ進む")
		after._advance()
		_check(after.flow.current().kind == "end", "結末へ進む")
	root.get_node("Bridge").core = null
	print("木橋の見本の入口　成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed > 0))


func _press(parent: Node, text: String, prefix := false) -> bool:
	for node in parent.find_children("*", "Button", true, false):
		if node.text == text or (prefix and node.text.begins_with(text)):
			node.pressed.emit()
			return true
	return false
