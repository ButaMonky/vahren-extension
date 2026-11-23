# 確認用：画面を画像に書き出す（xvfb-run で使う）。引数: -- cx=40 cy=40 zoom=2 steps=300 out=/tmp/a.png [select=4]
extends SceneTree

func _initialize() -> void:
	var args := {}
	for a in OS.get_cmdline_user_args():
		var kv := a.split("=")
		if kv.size() == 2:
			args[kv[0]] = kv[1]
	var main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	main.paused = true
	var sim = main.sim
	if args.has("select"):
		for i in int(args["select"]):
			main.view.selected[i] = true
		var tw: Vector2 = main.view.world(40.0, 30.0, main.view.renderer.ground_at(40.0, 30.0))
		main._command(tw)
	for k in int(args.get("steps", "0")):
		sim.step()
		main.view.on_step()
	main.view.advance(0.0)
	var cx := float(args.get("cx", "30"))
	var cy := float(args.get("cy", "17"))
	main.camera.position = main.view.world(cx, cy, main.view.renderer.ground_at(cx, cy))
	main.zoom_i = int(args.get("zoom", "2")) - 1
	main._apply_zoom()
	for k in int(args.get("frames", "4")):
		await process_frame
	root.get_viewport().get_texture().get_image().save_png(args.get("out", "/tmp/shot.png"))
	quit()
