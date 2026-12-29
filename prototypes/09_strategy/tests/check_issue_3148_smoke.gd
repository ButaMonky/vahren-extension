# 戦闘の火と煙。四種の表示・材質共有・消火と再燃を確認する。
extends SceneTree

const Smoke = preload("res://scripts/fire_smoke.gd")
const Battle = preload("res://scripts/battle_view.gd")


class Ground extends "res://scripts/slope_renderer.gd":
	func ground_at(_cx: float, _cy: float) -> float:
		return 0.0

	func proj(cx: float, cy: float, _h: float) -> Vector2:
		return Vector2(cx, cy)


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var factory := Smoke.new()
	var view := Battle.new()
	root.add_child(view)
	root.content_scale_size = Vector2i(720, 270)
	var pictures := {}
	for style in 4:
		var pair := factory.create_pair(Vector2(90 + 180 * style, 210), 9, style)
		var puff: GPUParticles2D = pair[1]
		assert(puff.amount == 36 and puff.texture.get_size() == Vector2(128, 16))
		assert(puff.process_material != pair[0].process_material)
		pictures[puff.texture] = true
		for pt in pair:
			view.add_child(pt)
		view._fires[str(style)] = pair
		view._update_fire(str(style), {}, "burning")
		assert(view._fires[str(style)][1] == puff)
	assert(pictures.size() == 4)
	var other := factory.create_pair(Vector2.ZERO, 9, 1)
	var cloud: GPUParticles2D = view._fires["1"][1]
	assert(other[1].process_material == cloud.process_material)
	for pt in other:
		pt.free()
	factory.set_wind(1)
	assert(cloud.process_material.gravity.x > 0)
	factory.set_wind(-1)
	assert(cloud.process_material.gravity.x < 0)
	factory.set_wind(0)
	if "--picture" in OS.get_cmdline_user_args():
		await create_timer(2.2).timeout
		await RenderingServer.frame_post_draw
		assert(root.get_texture().get_image().save_png(OS.get_cmdline_user_args()[-1]) == OK)
	view.renderer = Ground.new()
	var ob := {"def": {}, "id": "tree", "x": 40, "y": 100, "dx": 0, "dy": 0, "base": 0}
	var before := view.get_child_count()
	view._break_frame_events({"events": [{"frame": 0, "effect": "smoke"}], "ob": ob}, -1, 0)
	assert(view.get_child_count() == before + 2)
	view._update_fire("burn", ob, "burning")
	view._update_fire("burn", ob, "damaged")
	assert(not view._fires.has("burn"))
	var destroyed: Array = view._fires["2"]
	view._update_fire("1", {}, "normal")
	view._update_fire("2", {}, "broken")
	assert(not cloud.emitting and not destroyed[0].emitting and destroyed[1].emitting)
	assert(view._fires.size() == 2 and view._fires["0"][1].emitting)
	var fresh := factory.create_pair(Vector2.ZERO, 1, 1)
	for pt in fresh:
		view.add_child(pt)
	view._fires["1"] = fresh
	Engine.time_scale = 16
	await create_timer(8.4).timeout
	await process_frame
	assert(not is_instance_valid(cloud) and not is_instance_valid(destroyed[1]))
	assert(is_instance_valid(fresh[1]) and fresh[1].emitting)
	print("SMOKE PASS")
	quit()
