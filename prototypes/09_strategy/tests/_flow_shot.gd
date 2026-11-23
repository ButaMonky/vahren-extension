# 確認用：戦略 →「戦う」→ 戦闘画面 → 決着 → 戦略に戻る、の流れを通して画像に書き出す
extends SceneTree


func _initialize() -> void:
	var bridge = root.get_node("Bridge")
	bridge.settings["skip_effects"] = true
	var ui = load("res://scenes/strategy.tscn").instantiate()
	root.add_child(ui)
	current_scene = ui
	await process_frame
	ui._start_new("blue")
	ui.core.new_game(42)
	ui._on_player_turn_start()
	for i in 300:
		await process_frame
		if ui.core.is_player_turn() and ui.dialog == null:
			break
	var ids: Array = ui.core.persons_in("b01", "blue").map(func(p): return p["id"])
	var at: Dictionary = ui.core.make_attack(ids, "b15")
	var StrategyBattle = load("res://scripts/strategy/strategy_battle.gd")
	ui._fight(at, StrategyBattle.build_stage(ui.core, at, "attack"))
	for i in 10:
		await process_frame
	var main = current_scene
	print("戦闘画面：", main.name, "　", main.sim.map.name)
	main.paused = true
	while main.sim.winner == -1 and main.sim.tick < 9500:
		main.sim.step()
	print("決着 ", main.sim.tick, " winner ", main.sim.winner)
	for i in 5:
		await process_frame
	root.get_viewport().get_texture().get_image().save_png("/tmp/f_battle.png")
	main._back_to_strategy()
	for i in 20:
		await process_frame
	print("戻った：", current_scene.name, "　", current_scene.core.log_lines.slice(-2))
	root.get_viewport().get_texture().get_image().save_png("/tmp/f_back.png")
	quit()
