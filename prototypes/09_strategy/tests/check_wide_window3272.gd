# 512四方の固定地図で広視野の斜め移動・小さな往復・瞬間移動を確認。
# Godot --path . --script res://tests/check_wide_window3272.gd -- --pixels
extends "res://tests/bench_terrain_pan.gd"


func _initialize() -> void:
	if "--pixels" not in OS.get_cmdline_user_args():
		push_error("--pixels が必要です")
		quit(2)
		return
	super._initialize()


func compare_pixels(view: Probe, cam: Camera2D, home: Vector2, _map) -> void:
	var errors := 0
	var initial := {}
	cam.zoom = Vector2.ONE * 0.5
	var size: Vector2 = root.get_visible_rect().size / cam.zoom
	var extent := Vector2.ZERO
	var switches := 0
	for i in 137:
		var t := maxi(0, i - 8)
		var delta_pos := Vector2(24, 12) * float(mini(t, 100 - t))
		if t == 101: delta_pos = Vector2.ZERO
		if t > 101:
			delta_pos = Vector2((t - 100) * 18, 175 + 12 * (1 if t % 2 else -1))
		if t == 126: delta_pos = Vector2(2600, 1100)
		if t >= 127: delta_pos = Vector2.ZERO
		cam.position = home + delta_pos
		cam.force_update_scroll()
		view.cull_rect = Rect2(cam.position - size / 2 - Vector2(64, 64), size + Vector2(128, 200))
		var old := view._terrain_window
		view.advance(0.0)
		await RenderingServer.frame_post_draw
		var window := view._terrain_window
		if i == 0: extent = window.size
		if not window.encloses(view.cull_rect) or window.position != window.position.floor() or window.size != extent:
			errors += 1
		if i > 8 and i <= 108 and old != window: switches += 1
		if i not in [8, 22, 30, 42, 58, 71, 84, 98, 108, 109, 118, 132, 134, 136]: continue
		var corner := (cam.position - size / 2).floor() - window.position
		for target in [view._bg_vp, view._depth_vp, root]:
			var image: Image = target.get_texture().get_image()
			if target != root:
				image = image.get_region(Rect2i(Vector2i(corner), Vector2i(size)))
			var pixels := image.get_data()
			if pixels.is_empty(): errors += 1
			var ctx := HashingContext.new()
			ctx.start(HashingContext.HASH_SHA256)
			ctx.update(pixels)
			var digest := ctx.finish().hex_encode()
			if i == 8: initial[target] = digest
			if i in [108, 109, 136] and initial[target] != digest: errors += 1
			print("WIDE_HASH ", i, " ", digest)
	if switches < 2: errors += 1
	print("WIDE3272 ", switches, " ", extent, " errors ", errors)
	quit(int(errors != 0))
