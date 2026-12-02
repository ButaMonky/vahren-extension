# 確認用：部隊の手前に木を並べ、網点で抜けるかを画像に書き出す。 -- out=/tmp/r.png fade=0
extends SceneTree

const StrategyData := preload("res://scripts/strategy/strategy_data.gd")
const StrategyBattle := preload("res://scripts/strategy/strategy_battle.gd")

func _initialize() -> void:
	var args := {}
	for a in OS.get_cmdline_user_args():
		var kv := a.split("=")
		if kv.size() == 2: args[kv[0]] = kv[1]
	var c = StrategyData.make_core()
	c.new_game(5)
	var ids: Array = c.persons_in("b01", c.bases["b01"]["owner"]).map(func(p): return p["id"])
	var at: Dictionary = c.make_attack(ids, "b15")
	var stage := StrategyBattle.build_stage(c, at, "attack")
	root.get_node("Bridge").battle_request = {"attack": at, "stage": stage}
	var main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	main.paused = true
	var sim = main.sim
	for k in 200:
		sim.step(); main.view.on_step()
	# 青の部隊の真ん中の、すぐ手前（画面の下側）に木を並べる
	var sum := Vector2.ZERO
	var n := 0
	for i in sim.pos.size():
		if sim.alive[i] == 1 and sim.team[i] == 0: sum += sim.pos[i]; n += 1
	var mid := Vector2i((sum / maxf(1, n)).floor())
	var map = sim.map
	for dx in range(-2, 4):
		for dy in range(1, 4):
			var cc := mid + Vector2i(dx, dy)
			if map.in_bounds(cc) and (dx + dy) % 2 == 0:
				map.objects.append({"id": "tree_round", "x": cc.x, "y": cc.y, "dx": 0.0, "dy": 0.0, "dir": 0, "h": -1, "def": map.object_defs["tree_round"], "base": 0, "scale": 1.6})
	map.rebuild_objects()
	main.view.rebuild_batch()
	main.view.set_reveal_enabled(args.get("reveal", "1") == "1")
	main.view.set_fade_all(float(args.get("fade", "0")))
	var cfg := {}
	for k in ["pattern", "mode"]: if args.has(k): cfg[k] = args[k]
	for k in ["steps", "inner", "edge", "opacity"]: if args.has(k): cfg[k] = float(args[k])
	main.view.set_reveal_config(cfg)
	main.view.advance(0.0)
	main.camera.position = main.view.world(mid.x + 1, mid.y + 1, main.view.renderer.ground_at(mid.x, mid.y))
	main.camera.zoom = Vector2.ONE * float(args.get("zoom", "4"))
	for k in 20:
		main.view.advance(0.0)
		await process_frame
	root.get_viewport().get_texture().get_image().save_png(args.get("out", "/tmp/r.png"))
	quit()
