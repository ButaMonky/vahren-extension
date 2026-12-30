# 乱戦の状態更新と描画窓の移動が重なっても静物を一度だけ登録する。
extends SceneTree

const Loader := preload("res://scripts/data_loader.gd")
const Map := preload("res://scripts/battle_map.gd")
const Sim := preload("res://scripts/battle_sim.gd")
const Tiles := preload("res://scripts/tileset.gd")

class Probe extends "res://scripts/battle_view.gd":
	var calls := []

	func _add_statics(pan_only := false) -> void:
		calls.append([_terrain_window,pan_only])
		super._add_statics(pan_only)


func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	var data=Loader.load_all()
	var map=Map.new()
	var model=Map.blank_dict(512,512,"天候検証")
	map.setup(model,data.terrains,data.rules,data.objects)
	var sim=Sim.new()
	var squads=[]
	for side in 2:
		for j in 125:
			squads.append({"team":side,"leader":"archer" if j%3==0 else "knight","x":222+side*22+(j%5)*3,"y":64+int(j/5)*3,"troops":[{"type":"soldier","count":7}],"facing":[1-side*2,0]})
	sim.setup(map,{"squads":squads},data.units,data.rules,930,[],data.effects,data.move_types)
	print("SIZE ",sim.n," ",sim.alive_count(0)," ",sim.alive_count(1))
	if sim.n!=2000:quit(2);return
	for i in sim.n:sim.native.set_unit_growth(i,100000,0,0,0)
	sim.max_hp=sim.native.get_max_hp()
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	root.size=Vector2i(1920,1080)
	root.content_scale_size=Vector2i.ZERO
	await process_frame
	print("RENDER ",root.get_visible_rect().size)
	var ts=Tiles.new()
	ts.setup(data.tileset)
	var vp=root
	var view=Probe.new()
	view.restrict_object_atlas=true
	view.windowed_terrain=true
	vp.add_child(view)
	var cam=Camera2D.new()
	vp.add_child(cam)
	cam.make_current()

	view.setup(sim,ts)
	var home=view.world(239,98,4)
	cam.zoom=Vector2.ONE
	if view._weather_art==null:quit(3);return
	var climate=view._weather_art
	climate.hide()
	view._weather_art=null
	var failures := 0
	var reference := PackedByteArray()
	for i in 5:
		cam.position=home+Vector2(1800 if i==2 else 0,0)
		view.cull_rect=Rect2(cam.position-Vector2(1024,604),Vector2(2048,1280))
		view.calls.clear()
		view._scenery_state_dirty=i!=4
		view.advance(0.0)
		await RenderingServer.frame_post_draw
		var image=root.get_texture().get_image().get_data()
		if not view._terrain_windowed or not view._terrain_window.encloses(view.cull_rect):
			failures+=1
		if i==1: reference=image
		if i==3 and (reference.is_empty() or image!=reference): failures+=1
		if i<4 and view.calls!=[[view._terrain_window,false]]: failures+=1
		if i==4 and not view.calls.is_empty(): failures+=1
		print("WINDOW ",i," ",view.calls," failures ",failures)
	quit(int(failures!=0))
