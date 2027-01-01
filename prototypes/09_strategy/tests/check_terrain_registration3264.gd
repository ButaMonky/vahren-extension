# 画面付きで実行。地形変更と描画窓移動の同時発生を検査。
extends SceneTree

const Loader := preload("res://scripts/data_loader.gd")
const Map := preload("res://scripts/battle_map.gd")
const Sim := preload("res://scripts/battle_sim.gd")
const Tiles := preload("res://scripts/tileset.gd")
const Clip := preload("res://scripts/map_anim_clip.gd")

class Probe extends "res://scripts/battle_view.gd":
	var count := 0
	var measured := 0
	var fast := false
	# 静物登録の回数と所要時間を記録する。
	func _add_statics(pan_only := false) -> void:
		var t := Time.get_ticks_usec()
		super._add_statics(pan_only)
		measured += Time.get_ticks_usec()-t
		count += 1

	# 同一ロード内で旧方式の即時登録も通す。
	func _apply_terrain_changes(defer_registration := false) -> bool:
		return super._apply_terrain_changes(defer_registration and fast)

# 描画可能になってから実行する。
func _initialize() -> void:
	run.call_deferred()


# 変更した地形が窓の外に出た後の再入と、連番の物の登録も照合する。
func run() -> void:
	var data = Loader.load_all()
	var map = Map.new()
	var model = Map.blank_dict(516, 516, "天候検証")
	var sheet := Image.create_empty(96, 32, false, Image.FORMAT_RGBA8)
	for i in 4:
		sheet.fill_rect(Rect2i(i*24, 0, 24, 32), [Color.RED, Color.GREEN, Color.BLUE, Color.YELLOW][i])
	var art := {"_img":sheet, "frames":4, "fps":10, "foot":[12,32], "offsets":[[0,0],[4,1],[-3,5],[2,-4]]}
	var defs: Dictionary = data.objects.duplicate()
	defs.partial_tree = {"name":"静物","cells":[[0,0]],"passable":false,"height":0,"_img":sheet.get_region(Rect2i(0,0,24,32)),"foot":[12,32]}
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
	var c:=Vector2i(141,140)
	var slot:int=map.idx(c)
	var h:int=map.heights[slot]
	var refs:=[]
	var failures:=0
	var seq:=0
	for mode in [false,true,true,false]:
		view.fast=mode
		for i in 8:
			await process_frame
			cam.position=home+Vector2(1960 if (i%2)==1 else 0,0)
			cam.force_update_scroll()
			view.cull_rect=Rect2(cam.position-Vector2(704,424),Vector2(1408,848))
			view.anim_time=0.0
			view.count=0
			view.measured=0
			map.heights[slot]=h+(2 if i%2 else 0)
			view.terrain_changed([c])
			view.advance(0.0)
			await RenderingServer.frame_post_draw
			var sample=[hash(root.get_texture().get_image().get_data()),hash(view._depth_vp.get_texture().get_image().get_data()),hash(view._bg_vp.get_texture().get_image().get_data()),view.batcher.static_count()]
			if seq==0: refs.append(sample)
			if i > 0:
				if sample != refs[i] or sample[3] < 769: failures += 1
				if view.count != (1 if mode else 2): failures += 1
			print("PAN3264 ",seq," ",i," ",mode," ",view.renderer.fixed_decos," ",view.count," ",view.measured," ",sample)
		seq+=1
	print("END3264 ",failures)
	quit(int(failures!=0))
