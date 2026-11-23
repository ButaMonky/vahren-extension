# 確認用：戦略から戦闘を作って、戦闘画面を画像に書き出す。引数: -- to=b15 steps=600 out=/tmp/b.png month=3
extends SceneTree

const StrategyData := preload("res://scripts/strategy/strategy_data.gd")
const StrategyBattle := preload("res://scripts/strategy/strategy_battle.gd")


func _initialize() -> void:
	var args := {}
	for a in OS.get_cmdline_user_args():
		var kv := a.split("=")
		if kv.size() == 2:
			args[kv[0]] = kv[1]
	var c = StrategyData.make_core()
	c.new_game(5)
	c.month = int(args.get("month", "3"))
	if args.has("weather"):
		for r in c.weather:
			c.weather[r] = args["weather"]
	var from := String(args.get("from", "b01"))
	var ids: Array = c.persons_in(from, c.bases[from]["owner"]).map(func(p): return p["id"])
	var at: Dictionary = c.make_attack(ids, String(args.get("to", "b15")))
	var stage := StrategyBattle.build_stage(c, at, String(args.get("side", "attack")))
	var bridge = root.get_node("Bridge")
	bridge.battle_request = {"attack": at, "stage": stage}
	var main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	main.paused = true
	var sim = main.sim
	for k in int(args.get("steps", "0")):
		sim.step()
		main.view.on_step()
		if sim.winner != -1:
			break
	print("刻み ", sim.tick, " winner ", sim.winner, " 青 ", sim.alive_count(0), " 赤 ", sim.alive_count(1))
	main.view.advance(0.0)
	var cx := float(args.get("cx", "-1"))
	if cx >= 0:
		var cy := float(args.get("cy", "17"))
		main.camera.position = main.view.world(cx, cy, main.view.renderer.ground_at(cx, cy))
	for k in int(args.get("frames", "20")):
		await process_frame
	root.get_viewport().get_texture().get_image().save_png(args.get("out", "/tmp/b.png"))
	quit()
