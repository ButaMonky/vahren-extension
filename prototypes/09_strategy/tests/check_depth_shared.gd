# 通常の静物の共有あり・なしで候補と実際の画面・深度を比較する。描画ありで実行。
extends SceneTree

const Loader := preload("res://scripts/data_loader.gd")
const Map := preload("res://scripts/battle_map.gd")
const Sim := preload("res://scripts/battle_sim.gd")
const Tiles := preload("res://scripts/tileset.gd")
const Clip := preload("res://scripts/map_anim_clip.gd")

class Probe extends "res://scripts/battle_view.gd":
	var baseline := false
	var seen := 0
	var builds := 0

	func _shared_depth_art(ob: Dictionary) -> Array:
		var result := super._shared_depth_art(ob)
		if not result.is_empty(): builds += 1
		return result

	func _collect_depth_items(rect: Rect2, share: bool) -> Array:
		var start := Time.get_ticks_usec()
		var result := super._collect_depth_items(rect, share and not baseline)
		var elapsed := Time.get_ticks_usec() - start
		if result.size() >= 64:
			seen += 1
			print("COLLECT ", baseline, " ", result.size(), " ", elapsed)
		return result

	func same_candidates(rect: Rect2) -> bool:
		var expected := super._collect_depth_items(rect, false)
		builds = 0
		var actual := super._collect_depth_items(rect, true)
		if not rect.has_area() and (actual.size() < 768 or builds < 1 or builds > 3): return false
		if expected != actual:
			for i in mini(expected.size(), actual.size()):
				if expected[i] != actual[i]:
					print("DIFF ", i, expected[i].slice(0,5),actual[i].slice(0,5))
					break
			return false
		for i in expected.size():
			if not is_same(expected[i][5], actual[i][5]): return false
		return true


func _initialize() -> void:
	run.call_deferred()


# 連番と破壊を同じ画面で進め、最後にカメラを戻す。
func run() -> void:
	var data = Loader.load_all()
	var map = Map.new()
	var model = Map.blank_dict(320, 320, "天候検証")
	var sheet := Image.create_empty(96, 32, false, Image.FORMAT_RGBA8)
	for i in 4:
		sheet.fill_rect(Rect2i(i*24, 0, 24, 32), [Color.RED, Color.GREEN, Color.BLUE, Color.YELLOW][i])
	var art := {"_img":sheet, "frames":4, "fps":10, "foot":[12,32], "offsets":[[0,0],[4,1],[-3,5],[2,-4]]}
	var defs: Dictionary = data.objects.duplicate()
	defs.partial_tree = {"name":"静物","cells":[[-1,0],[0,0],[1,0],[0,1]],"passable":false,"height":0,"_img":sheet.get_region(Rect2i(0,0,24,32)),"foot":[12,32]}
	defs.partial_loop = defs.partial_tree.duplicate()
	defs.partial_loop.anim = "partial_loop"
	defs.partial_break = defs.partial_tree.duplicate()
	defs.partial_break.break_anim = "partial_break"
	Clip._clips["partial_break"] = Clip.from_art(art)
	model.objects = [{"id":"partial_break","x":141,"y":140}]
	for j in 24:
		for k in 32:
			model.objects.append({"id":"partial_loop" if k%5==0 else "partial_tree", "x":80+k*4,"y":82+j*4})
	map.setup(model, data.terrains, data.rules, defs)
	map.object_loop_clips["partial_loop"] = art
	var sim = Sim.new()
	var squads := [{"team":0,"leader":"soldier","x":135,"y":138,"troops":[],"facing":[1,0]},
		{"team":1,"leader":"soldier","x":149,"y":138,"troops":[],"facing":[-1,0]}]
	sim.setup(map, {"squads":squads}, data.units, data.rules, 930, [], data.effects, data.move_types)
	root.size = Vector2i(1280,720)
	root.content_scale_size = Vector2i.ZERO
	await process_frame
	var ts = Tiles.new()
	ts.setup(data.tileset)
	var view := Probe.new()
	view.restrict_object_atlas = true
	view.windowed_terrain = true
	root.add_child(view)
	var cam := Camera2D.new()
	root.add_child(cam)
	cam.make_current()
	view.setup(sim, ts)
	if view._weather_art != null:
		view._weather_art.hide()
		view._weather_art = null
	var home := view.world(141,140,0)
	var ob: Dictionary = map.objects[0]
	ob._initial_id = ob.id
	view._break_plays.append({"ob":ob,"clip":view._break_clips.partial_break,"clip_id":"partial_break","frame":0,"elapsed":0.0})
	view._scenery_state_dirty = true
	var failures := 0
	# 同一IDでも定義の異なる個体と、通常の計算が必要な個体を混ぜる。
	var special: Dictionary = map.objects[3]
	var original: Dictionary = special.def
	special.def = original.duplicate()
	special.def.cells = [[0,0],[2,-1]]
	special.dx = 0.25
	special.dy = -0.125
	map.objects[4].flip = true
	map.objects[5].lift = 2
	if not view.same_candidates(Rect2()): failures += 1
	special.def = original
	special.dx = 0
	special.dy = 0
	map.objects[4].erase("flip")
	map.objects[5].erase("lift")
	for i in 10:
		cam.position = home + Vector2(2300 if i==6 else 0,0)
		view.cull_rect = Rect2(cam.position-Vector2(704,424),Vector2(1408,848))
		view.anim_time = i*0.1
		view.advance(0.1 if i>0 and i<4 else 0.0)
		await RenderingServer.frame_post_draw
		if i == 4: view._obj_img["partial_tree"] = defs.partial_tree._img
		if not view.same_candidates(Rect2()) or not view.same_candidates(view.cull_rect): failures += 1
		var images := []
		for mode in [true,false,false,true]:
			await process_frame
			view.baseline=mode
			view._depth_patch.visible=false
			view._depth_full.visible=true
			view._depth_full.queue_redraw()
			view._depth_full.get_child(0).queue_redraw()
			view._depth_vp.render_target_clear_mode=SubViewport.CLEAR_MODE_ONCE
			view._depth_vp.render_target_update_mode=SubViewport.UPDATE_ONCE
			await RenderingServer.frame_post_draw
			var pixels=[root.get_texture().get_image().get_data(),view._depth_vp.get_texture().get_image().get_data()]
			print("PIX ",i," ",mode," ",hash(pixels[0])," ",hash(pixels[1]))
			if pixels[0].is_empty() or pixels[1].is_empty(): failures += 1
			if images.is_empty(): images = pixels
			elif images != pixels: failures += 1
		print("GPU ",i," ",failures)
	print("RESULT ",view.seen," ",failures)
	quit(int(failures!=0 or view.seen<20))
