# 確認用：神との戦いで、切り替えの前・途中・後を画像に書き出す（xvfb-run で使う）。引数: -- stage=god
extends SceneTree

func _initialize() -> void:
	var main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	await process_frame
	main.paused = true
	var sim = main.sim
	while sim.tick < 690:
		sim.step()
		main.view.on_step()
	main.zoom_i = 0
	main._apply_zoom()
	main.camera.position = main.view.map_center()
	for k in 3:
		await process_frame
	root.get_viewport().get_texture().get_image().save_png("/tmp/sw_1_before.png")
	main.paused = false
	var mid := false
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 60000:
		await process_frame
		if not mid and main.holy.amount > 0.55 and sim.map_switches == 0:
			root.get_viewport().get_texture().get_image().save_png("/tmp/sw_2_flash.png")
			mid = true
		if sim.map_switches > 0 and main._flash_out <= 0.0:
			break
	main.paused = true
	for k in 3:
		await process_frame
	root.get_viewport().get_texture().get_image().save_png("/tmp/sw_3_after.png")
	print("切り替え ", sim.map_switches, " 回　地図 ", sim.map.name, "　刻み ", sim.tick)
	quit()
