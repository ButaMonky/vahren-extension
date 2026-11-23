# 確認用：画面を画像に書き出す（xvfb-run で使う）。引数: -- cx=36 cy=18 zoom=3 out=/tmp/a.png place=hill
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
	if args.get("place", "") == "hill":
		# 丘のまわりにユニットを並べて止める
		var spots := [Vector2(36.5, 18.5), Vector2(35.5, 16.5), Vector2(38.5, 20.5), Vector2(33.5, 18.5), Vector2(36.5, 22.5),
			Vector2(39.5, 15.5), Vector2(32.5, 14.5), Vector2(34.5, 21.5), Vector2(31.5, 19.5), Vector2(37.5, 13.5),
			Vector2(40.5, 18.5), Vector2(36.5, 24.5), Vector2(29.5, 17.5), Vector2(34.5, 12.5)]
		var i := 0
		for u in sim.units:
			if u.type_id == "boss" or u.type_id == "griffin":
				u.pos = Vector2(-50, -50)
				continue
			if i < spots.size():
				u.pos = spots[i]
			else:
				u.pos = Vector2(-50, -50)
			i += 1
	elif args.has("spots"):
		var list: Array = []
		for t in String(args["spots"]).split(";"):
			var xy := t.split(",")
			list.append(Vector2(float(xy[0]), float(xy[1])))
		var i := 0
		for u in sim.units:
			u.pos = list[i] if i < list.size() else Vector2(-50, -50)
			i += 1
	elif args.has("steps"):
		main.paused = false
		for k in int(args["steps"]):
			sim.step()
		main.paused = true
	main.view.advance(0.0)
	var cx := float(args.get("cx", "30"))
	var cy := float(args.get("cy", "17"))
	main.camera.position = main.view.world(cx, cy, main.view.renderer.ground_at(cx, cy))
	var z := int(args.get("zoom", "2"))
	main.zoom_i = z - 1
	main._apply_zoom()
	if args.has("grid"):
		main.view.set_grid(true)
	for k in 4:
		await process_frame
	if args.has("dump"):
		var ct: Transform2D = root.get_viewport().get_canvas_transform()
		for u in sim.units:
			if u.pos.x > 0:
				print(u.id, " ", u.type_id, " t", u.team, " ", u.pos, " screen=", ct * main.view.foot_of(u), " key=", main.view._unit_nodes[u.id].position.y, " vis=", main.view._unit_nodes[u.id].visible)
	var img := root.get_viewport().get_texture().get_image()
	img.save_png(args.get("out", "/tmp/shot.png"))
	quit()
