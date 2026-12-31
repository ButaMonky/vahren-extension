# 広視野と2倍の往復。旧DLLでも実行し、HASH 36件を同じ実機で照合する。
# Godot --path . --script res://tests/check_pan_surface.gd -- --pixels
extends "res://tests/bench_terrain_pan.gd"


func _initialize() -> void:
	if "--pixels" not in OS.get_cmdline_user_args():
		push_error("画像照合には -- --pixels が必要です")
		quit(2)
		return
	super._initialize()


func compare_pixels(view: Probe, cam: Camera2D, home: Vector2, _map) -> void:
	var failures := 0
	for zoom in [2, 1]:
		cam.zoom = Vector2.ONE * zoom
		var size: Vector2 = root.get_visible_rect().size / cam.zoom
		var initial := PackedByteArray()
		var switches := 0
		for i in 161:
			var t := maxi(i - 10, 0)
			cam.position = home + Vector2(1, 0.5) * float(mini(t, 150 - t) * 16) / zoom
			cam.force_update_scroll()
			view.cull_rect = Rect2(cam.position - size / 2 - Vector2(64, 64), size + Vector2(128, 200))
			var old := view._terrain_window
			view.advance(0.0)
			await RenderingServer.frame_post_draw
			if not view._terrain_window.encloses(view.cull_rect): failures += 1
			if i > 10 and old != view._terrain_window: switches += 1
			if i not in [10, 39, 63, 85, 120, 160]: continue
			for target in [view._bg_vp, view._depth_vp, root]:
				var pixels: PackedByteArray = target.get_texture().get_image().get_data()
				if pixels.is_empty(): failures += 1
				if target == root:
					if i == 10: initial = pixels
					if i == 160 and initial != pixels: failures += 1
				var ctx := HashingContext.new()
				ctx.start(HashingContext.HASH_SHA256)
				ctx.update(pixels)
				print("HASH ", zoom, " ", i, " ", ctx.finish().hex_encode())
		if switches < 2: failures += 1
	print("PAN_SURFACE failures=", failures)
	quit(int(failures != 0))
