# 実際の下層がない床を、橋下の描画順調整に含めない。
extends "res://tests/check_issue_3171_rail.gd"


func inspect_deck(data: Dictionary, height: int, expected: bool) -> void:
	var model := Map.blank_dict(160, 132)
	var cells := []
	for x in 8:
		for y in 8: cells.append([x, y])
	var img := bridge(true)
	var def := {"name":"一枚橋", "cells":cells, "foot":[128,188], "anchor":[8,8], "_img":img,
		"passable":true, "walkable":true, "height":height, "under":true, "shadow":false, "hp":30}
	model.objects = [{"id":"deck", "x":16, "y":16}]
	var map := Map.new()
	map.setup(model, data.terrains, data.rules, {"deck":def})
	var sim := Sim.new()
	var squads := []
	for c in [Vector2i(23, 19), Vector2i(15, 19), Vector2i(45, 35)]:
		squads.append({"team":int(c.x==45), "leader":"knight", "troops":[], "x":c.x, "y":c.y, "facing":[0,1], "hold":true})
	sim.setup(map, {"squads":squads}, data.units, data.rules, 7, [], data.effects, data.move_types)
	var vp := SubViewport.new()
	vp.size = Vector2i(768,512)
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	var ts := Tiles.new()
	ts.setup(data.tileset)
	var view := View.new()
	view.windowed_terrain = true
	view.restrict_object_atlas = true
	vp.add_child(view)
	var cam := Camera2D.new()
	vp.add_child(cam)
	cam.make_current()
	cam.zoom = Vector2(2,2)
	view.setup(sim, ts)
	var home := view.world(20,20,4)
	var tag := "height%d" % height
	var first := await snap(view,cam,home,tag)
	check((sim.native.get_under_count() > 0) == expected, tag + " 通行")
	check(view._has_under_deck == expected, tag + " 描画")
	await snap(view,cam,home+Vector2(1450,300),tag+"Away")
	var back := await snap(view,cam,home,tag+"Back")
	check(view._has_under_deck == expected, tag + " 再入")
	check(first.get_data() == back.get_data(), tag + " 画素一致")
	vp.queue_free()
	await process_frame


func run() -> void:
	var data := Data.load_all()
	for height in [4, 6, 15, 16, 20]:
		await inspect_deck(data, height, height >= 16)
	print("3174 failures=",failed)
	quit(int(failed != 0))
