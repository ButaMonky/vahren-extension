# 確認用：窓を最大化した状態の本物の画面を撮り、マウスの位置と指しているマスを比べる。引数: -- scene=editor|strategy|main
extends SceneTree
func _initialize() -> void:
	var sc := "editor"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("scene="):
			sc = a.substr(6)
	var node = load("res://scenes/%s.tscn" % sc).instantiate()
	root.add_child(node)
	for k in 15:
		await process_frame
	var target := Vector2i(1000, 500)
	DisplayServer.warp_mouse(target)
	for k in 10:
		await process_frame
	print("窓 ", DisplayServer.window_get_size(), "　画面 ", root.get_visible_rect().size, "　マウス(窓) ", target, " → (画面) ", root.get_mouse_position())
	if sc == "editor":
		node._select_tool(1)
		node._set_brush(0)
		await process_frame
		var c: Vector2i = node._hover
		var w: Vector2 = node.view.world(c.x + 0.5, c.y + 0.5, node.view.renderer.ground_at(c.x + 0.5, c.y + 0.5))
		print("指しているマス ", c, " の中心（画面）", node.get_viewport().get_canvas_transform() * w)
	OS.execute("import", ["-window", "root", "/tmp/fit_%s.png" % sc])
	quit()
