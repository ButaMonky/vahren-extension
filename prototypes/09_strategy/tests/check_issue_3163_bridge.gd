# 画面あり。広い一枚絵の橋を使い、上の兵の服の色・下の兵の影絵・同時刻再入を確認。
extends SceneTree

const Map := preload("res://scripts/battle_map.gd")
const Sim := preload("res://scripts/battle_sim.gd")
const Data := preload("res://scripts/data_loader.gd")
const View := preload("res://scripts/battle_view.gd")
const Tiles := preload("res://scripts/tileset.gd")
var failed := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, label: String) -> void:
	if not ok:
		print("NG ",label)
		failed += 1

func snap(view: View, cam: Camera2D, center: Vector2, label: String) -> Image:
	cam.position = center
	cam.force_update_scroll()
	for k in 5:
		view.advance(0.0)
		await RenderingServer.frame_post_draw
	var image := cam.get_viewport().get_texture().get_image()
	if OS.get_cmdline_user_args().size()>0:
		image.save_png(OS.get_cmdline_user_args()[0]+label+".png")
	return image

func check_scene(data: Dictionary, under: bool) -> void:
	var model := Map.blank_dict(48,40)
	var cells := []
	for x in 8:
		for y in 8: cells.append([x,y])
	var im := Image.create_empty(256,176,false,Image.FORMAT_RGBA8)
	for x in 256:
		var start := absi(x-128)>>1
		im.fill_rect(Rect2i(x,start,1,160-2*start),Color("966236"))
	var def := {"name":"試験橋","cells":cells,"foot":[128,168],"anchor":[8,8],"_img":im,
		"passable":true,"walkable":true,"height":20,"under":under,"shadow":false}
	model.objects = [{"id":"deck","x":16,"y":16}]
	var map := Map.new()
	map.setup(model,data.terrains,data.rules,{"deck":def})
	var sim := Sim.new()
	var squads := []
	for c in [Vector2i(19,19),Vector2i(21,12),Vector2i(45,35)]:
		squads.append({"team":int(c.x==45),"leader":"knight","troops":[],"x":c.x,"y":c.y,"facing":[0,1],"hold":true})
	sim.setup(map,{"squads":squads},data.units,data.rules,7,[],data.effects,data.move_types)
	var top: int = sim.squad_leader[sim.stage_squad_ids[0]]
	var below: int = sim.squad_leader[sim.stage_squad_ids[1]]
	if under:
		var target := Vector2(21.5,19.5)
		sim.order_move(sim.stage_squad_ids[1],target)
		for k in 600:
			sim.step()
			if sim.pos[below].distance_to(target)<0.15: break
	var levels: PackedByteArray = sim.native.get_unit_layers()
	check(levels[top]==(1 if under else 0),"橋下なしは通常層、二層橋は上面")
	if under: check(levels[below]==2,"地面から橋下へ移動")
	var vp := SubViewport.new()
	vp.size = Vector2i(768,512)
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	var ts := Tiles.new()
	ts.setup(data.tileset)
	var view := View.new()
	view.restrict_object_atlas = true
	vp.add_child(view)
	var cam := Camera2D.new()
	vp.add_child(cam)
	cam.make_current()
	cam.zoom = Vector2(2,2)
	view.setup(sim,ts)
	var home := view.world(20,20,4)
	var tag := "under" if under else "plain"
	var first := await snap(view,cam,home,tag)
	var pos: Vector2 = sim.pos[top]
	check(view.foot_of(top).is_equal_approx(view.world(pos.x,pos.y,24)),"橋上の足元")
	if under:
		var low: Vector2 = sim.pos[below]
		check(view.foot_of(below).is_equal_approx(view.world(low.x,low.y,4)),"橋下の足元")
	var blue := 0
	var ghost := 0
	var exposed := 0
	for y in range(90,320):
		for x in range(340,570):
			var c := first.get_pixel(x,y)
			if c.b>0.6 and c.r<0.35 and c.g<0.55 and c.b>c.g+0.25:
				if x<430: blue+=1
				elif x>490: exposed+=1
			# 茶色の板に重なる青い服の半透明色。背景や板単体では数えない。
			elif x>490 and y>=155 and y<240 and c.b>0.45 and absf(c.r-c.b)<0.06 and c.g>0.4: ghost+=1
	print(tag," layers ",levels," blue ",blue," ghost ",ghost)
	check(blue>12,"橋上の兵の服")
	if under: check(ghost>10 and exposed==0,"橋下の兵の影絵")
	await snap(view,cam,home+Vector2(1100,100),"away")
	var again := await snap(view,cam,home,tag+"Return")
	check(first.get_data()==again.get_data(),"再入 "+tag)
	vp.queue_free()
	await process_frame

func run() -> void:
	var data := Data.load_all()
	await check_scene(data,false)
	await check_scene(data,true)
	print("3163 failures=",failed)
	quit(int(failed!=0))
