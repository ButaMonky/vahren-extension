extends SceneTree

const Battle := preload("res://scripts/strategy/strategy_battle.gd")

var passed := 0
var failed := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	await _play(["pilot", "escort"], true)
	await _play(["pilot"], false)
	print("水路の街の通し試作　成功 %d、失敗 %d" % [passed, failed])
	quit(0 if failed == 0 else 1)


func _play(units: Array, expected_winner: bool) -> void:
	change_scene_to_file("res://scenes/strategy.tscn")
	await scene_changed
	var game := current_scene
	game.set_process(false)
	game._open_city_workshop()
	game._start_new("blue")
	var intro: Control = game._story_view
	_check(intro != null and intro.flow.current().id == "opening", "selected faction starts the authored intro")
	intro._advance()
	_check(intro.flow.current().kind == "dialogue", "cutscene ends at click-to-continue dialogue")
	intro._advance()
	intro._footer.get_child(1).pressed.emit()
	_check(intro.flow.current().kind == "battle", "choice and Lua condition reach the battle request")
	intro._footer.get_child(1).pressed.emit()
	var core = game.core
	_check(core.story.get("waiting", false) and core.story.get("base") == "workshop_city", "campaign remembers target on the strategy map")
	var bridge := get_root().get_node("Bridge")
	var slot := 20000 + Time.get_ticks_usec() % 1000000
	while FileAccess.file_exists(bridge.save_path(slot)):
		slot += 1
	var resumed: bool = bridge.save_game(slot) and bridge.load_game(slot)
	DirAccess.remove_absolute(bridge.save_path(slot))
	if resumed:
		core = bridge.core
		game.core = core
		game._after_load()
	_check(resumed and core.story.node == "siege" and core.story.context.choice == "go"
		and game._story_view == null, "save and restore at the story's deployment step")
	var attack: Dictionary = core.make_attack(units, "workshop_city")
	if attack.has("error") or not attack.has("attackers"):
		_check(false, "cannot attack: " + str(attack))
		get_root().get_node("Bridge").core = null
		return
	attack.seed = 41902
	core.weather["center"] = "clear"
	var stage := Battle.build_stage(core, attack, "attack")
	_check(stage.map == "maps/town_workshop.json", "actual city map is selected")
	game._fight(attack, stage)
	await scene_changed
	var battle := current_scene
	battle.paused = true
	var sim = battle.sim
	var at := Vector2i(12, 10)
	var before: int = sim.map.h_at(at)
	var changed := false
	while sim.winner == -1 and sim.tick < 9200:
		sim.step()
		changed = changed or sim.map.h_at(at) != before
	_check(changed, "event changes the ground during actual battle")
	_check(sim.winner in [0, 1, 2], "actual battle reaches a decision")
	var won: bool = sim.winner == 0
	_check(won == expected_winner, "the selected formation reaches its expected battle outcome")
	print("battle result: ", "victory" if won else "defeat", ", tick ", sim.tick)
	var result := Battle.collect(sim, stage)
	var expected_leaders: Array = ["escort"] if expected_winner else []
	var surviving_leaders: Array = []
	for id: String in attack.attackers + attack.defenders:
		if result.survivors[id].leader:
			surviving_leaders.append(id)
	_check(surviving_leaders == expected_leaders, "battle records which original captains survived")
	battle._back_to_strategy()
	await scene_changed
	game = current_scene
	game.set_process(false)
	game._close_dialog()
	game._process(0.0)
	var after: Control = game._story_view
	_check(after != null and after.flow.current().id == ("return_home" if won else "rain_loss"),
		"battle result advances to the authored cinematic")
	var expected_owner := "blue" if expected_winner else "wild"
	_check(core.bases.workshop_city.owner == expected_owner, "ownership is reflected on the strategy map")
	for id: String in attack.attackers + attack.defenders:
		var person: Dictionary = core.persons[id]
		var expected_exp := 1 if id in expected_leaders else 0
		_check(person.exp == expected_exp and person.level == 1,
			"%s receives %d experience after battle" % [id, expected_exp])
	if after != null:
		after._advance()
		_check(after.flow.current().kind == "end", "story playable through its ending")
	get_root().get_node("Bridge").core = null


func _check(condition: bool, label: String) -> void:
	if condition:
		passed += 1
	else:
		failed += 1
		print("NG: " + label)
