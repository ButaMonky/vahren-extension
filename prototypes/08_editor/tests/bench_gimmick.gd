# 測定用：ギミックの間、1フレームに1刻みずつ進めて、地形の描き直しにかかる時間を集める（xvfb-run で使う）。
# 引数: -- from=0 to=1350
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
	await process_frame
	main.paused = true
	var sim = main.sim
	var to := int(args.get("to", "1350"))
	var worst := 0.0
	var total := 0.0
	var n := 0
	var last: int = main.view.patch_count
	var buckets := {}
	while sim.tick < to and sim.winner == -1:
		sim.step()
		main.view.on_step()
		var t0 := Time.get_ticks_usec()
		await process_frame
		var frame_ms := (Time.get_ticks_usec() - t0) / 1000.0
		if main.view.patch_count != last:
			last = main.view.patch_count
			var ms: float = main.view.patch_ms + main.view.patch_draw_ms * 2.0
			worst = maxf(worst, ms)
			if ms > 80.0:
				print("  重い：tick %d 準備 %.1f 描く %.1f ×2 %s" % [sim.tick, main.view.patch_ms, main.view.patch_draw_ms, main.view.last_info])
			total += ms
			n += 1
			var sec := int(sim.tick / 30)
			buckets[sec] = maxf(buckets.get(sec, 0.0), ms)
		if sim.tick % 150 == 0:
			print("tick %d  frame %.1f ms" % [sim.tick, frame_ms])
	var keys := buckets.keys()
	keys.sort()
	var line := ""
	for k in keys:
		line += "%ds:%.0f " % [k, buckets[k]]
	print("描き直し %d 回　平均 %.1f ms　最大 %.1f ms" % [n, total / maxf(1, n), worst])
	print("秒ごとの最大: " + line)
	quit()
