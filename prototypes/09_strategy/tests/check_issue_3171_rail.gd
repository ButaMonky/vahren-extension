# 一枚絵の欄干。画面ありで実行。比較対象は同じ床・同じ兵。欄干の深度の有無だけを変える。
extends "res://tests/check_issue_3163_bridge.gd"

const Rail := preload("res://scripts/bridge_rail.gd")


class WithoutRail extends "res://scripts/bridge_rail.gd":
	func draw(_canvas: CanvasItem, _img: Image, _at: Vector2, _ob: Dictionary) -> void:
		pass


func bridge(posts: bool) -> Image:
	var img := Image.create_empty(256, 168, false, Image.FORMAT_RGBA8)
	for x in 256:
		var inset := absi(128 - x) / 2
		img.fill_rect(Rect2i(x, 20 + inset, 1, 136 - 2 * inset), Color("ae8356"))
	for dx: int in [0, 112]:
		if not posts and dx == 0: continue
		for i in range(8, 128):
			var top: int = 70 - i / 2 + dx / 2
			var pillar := i % 20 < 7
			img.fill_rect(Rect2i(i + dx, top - (4 if pillar else 0), 1, 19 if pillar else 4), Color("592839") if pillar else Color("eeab74"))
	return img


func scene(data: Dictionary, enabled: bool) -> Array:
	var model := Map.blank_dict(160, 132)
	var cells := []
	for x in 8:
		for y in 8: cells.append([x, y])
	var img := bridge(true)
	var def := {"name":"一枚橋", "cells":cells, "foot":[128,188], "anchor":[8,8], "_img":img,
		"passable":true, "walkable":true, "height":20, "under":true, "shadow":false, "hp":30}
	model.objects = [{"id":"deck", "x":16, "y":16}]
	var map := Map.new()
	map.setup(model, data.terrains, data.rules, {"deck":def})
	var sim := Sim.new()
	var squads := []
	for c in [Vector2i(23, 19), Vector2i(15, 19), Vector2i(45, 35)]:
		squads.append({"team":int(c.x==45), "leader":"knight", "troops":[], "x":c.x, "y":c.y, "facing":[0,1], "hold":true})
	sim.setup(map, {"squads":squads}, data.units, data.rules, 7, [], data.effects, data.move_types)
	var top: int = sim.squad_leader[sim.stage_squad_ids[0]]
	var low: int = sim.squad_leader[sim.stage_squad_ids[1]]
	sim.order_move(sim.stage_squad_ids[1], Vector2(19.5, 19.5))
	for k in 300:
		sim.step()
		if sim.native.get_unit_layers()[low] == 2: break
	var layers: PackedByteArray = sim.native.get_unit_layers()
	check(layers[top] == 1 and layers[low] == 2, "橋上と橋下")
	var vp := SubViewport.new()
	vp.size = Vector2i(768,512)
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	var ts := Tiles.new()
	ts.setup(data.tileset)
	var view := View.new()
	if not enabled: view._bridge_rail = WithoutRail.new()
	view.windowed_terrain = true
	view.restrict_object_atlas = true
	vp.add_child(view)
	var cam := Camera2D.new()
	vp.add_child(cam)
	cam.make_current()
	cam.zoom = Vector2(2,2)
	view.setup(sim, ts)
	var home := view.world(20,20,4)
	var tag := "rail" if enabled else "control"
	var first := await snap(view,cam,home,tag)
	var rect := view._terrain_window
	await snap(view,cam,home + Vector2(1100,100),tag+"Away")
	check(view._terrain_windowed and rect != view._terrain_window, "描画窓の移動")
	var second := await snap(view,cam,home,tag+"Return")
	check(first.get_data() == second.get_data(), "再入")
	for st: Dictionary in sim.structures.list:
		sim.native.adjust_unit_hp(st.unit, -10000.0)
	for j in 12:
		sim.step()
		if not sim.object_cells_changed.is_empty(): view.terrain_changed(sim.object_cells_changed)
		view.advance(0.033)
		await RenderingServer.frame_post_draw
	check(sim.native.get_under_count() == 0 and sim.native.get_unit_layers()[top] == 0, "破壊後の層")
	var last := await snap(view,cam,home,tag+"Broken")
	check(first.get_data() != last.get_data(), "破壊後の画面")
	vp.queue_free()
	await process_frame
	return [first,last]


func run() -> void:
	var mask := Rail.detect(bridge(true), Vector2i(8,8))
	check(mask != null and mask.get_pixel(172,96).a > 0.5 and mask.get_pixel(128,80).a == 0, "手前の手すりだけを拾う")
	check(Rail.detect(bridge(false),Vector2i(8,8)) == null, "平らな奥辺で推測しない")
	var data := Data.load_all()
	var plain := await scene(data,false)
	var raised := await scene(data,true)
	var control: Image = plain[0]
	var rail: Image = raised[0]
	check(plain[1].get_data() == raised[1].get_data(), "破壊後に欄干の差分を残さない")
	var changed := 0
	var blue := 0
	for y in range(155,260):
		for x in range(470,560):
			var c := rail.get_pixel(x,y)
			if c != control.get_pixel(x,y): changed += 1
			if c.b > 0.6 and c.r < 0.35 and c.g < 0.55: blue += 1
	print("rail changed=",changed," blue=",blue)
	check(changed > 0 and blue > 10, "欄干が兵の一部だけを隠す")
	print("3171 failures=",failed)
	quit(int(failed != 0))
