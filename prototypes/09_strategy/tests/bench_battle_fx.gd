# 512四方の地図に両軍1000体。生存数を保つため試験だけHPを加算する。
# Godot --path . --script res://tests/bench_battle_fx.gd
extends SceneTree

const Loader := preload("res://scripts/data_loader.gd")
const Map := preload("res://scripts/battle_map.gd")
const Sim := preload("res://scripts/battle_sim.gd")
const Tiles := preload("res://scripts/tileset.gd")

const Skill=preload("res://scripts/combat_skill.gd")
const Presets=preload("res://scripts/strategy/cutscene_particle_presets.gd")
func fx(title:String,color:String):
	return {"format":Presets.FORMAT,"version":float(Presets.VERSION),"name":title,"span":0.48,"emitter":{"rate":20.0,"lifetime":0.48,"angle":0.0,"spread":180.0,"speed":18.0,"gravity":0.0,"seed":352.0},"properties":{"color":color,"size":12.0},"keys":{}}
func _initialize() -> void:
	run.call_deferred()


# 短い往復と連続移動でフレーム通知間隔・計算・描画準備を順に記録する。
func run() -> void:
	if DisplayServer.get_name()=="headless" or not ClassDB.class_exists("WeatherField"):
		push_error("描画可能なWindows版とWeatherFieldが必要")
		quit(2)
		return
	var data=Loader.load_all()
	var map=Map.new()
	var model=Map.blank_dict(512,512,"乱戦試験")
	map.setup(model,data.terrains,data.rules,data.objects)
	var sim=Sim.new()
	var squads=[]
	var skills=[Skill.homing_shot("追尾"),Skill.piercing_shot("貫通"),Skill.ricochet_shot("跳弾"),Skill.chain_shot("連鎖"),Skill.instant_beam("光線"),Skill.area_burst("範囲")]
	for num in skills.size():
		var sk=skills[num]
		sk.reach=10.
		if num<4:sk.projectile_particles={"launch":fx("発射","#ffcc66"),"hit":fx("命中","#85d7ff")}
		print("SKILL ",sk.kind," ",Skill.valid(sk))
		if not Skill.valid(sk):quit(5);return
	var leaders=["archer","griffin","knight","soldier","archer","knight"]
	for side in 2:
		for j in 125:
			var num=j%6
			var atx=233+(1 if side==1 else -1)*(1+int(j%5)*2)
			squads.append({"team":side,"leader":leaders[num],"leader_skill":skills[num],"leader_skill_id":"stress_"+str(num),"x":atx,"y":75+int(j/5)*2,"troops":[{"type":["soldier","archer","knight","griffin"][j%4],"count":7}],"facing":[1-side*2,0]})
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
	var view=load("res://scripts/battle_view.gd").new()
	view.restrict_object_atlas=true
	view.windowed_terrain=true
	vp.add_child(view)
	var cam=Camera2D.new()
	vp.add_child(cam)
	cam.make_current()
	cam.zoom=Vector2.ONE

	var tsetup=Time.get_ticks_usec()
	view.setup(sim,ts)
	print("SETUP ",(Time.get_ticks_usec()-tsetup)*.001)

	cam.zoom=Vector2.ONE

	print("OBJECTS ",map.objects.size()," LOOPS ",view._loop_clips.size())


	var center=view.world(233,99,4)
	var peak=0
	var total_launches=0
	var acc=0.
	sim.field_light="night"
	sim.weather.setup("rain")
	var previous=Time.get_ticks_usec()
	for mode in ["approach","melee","pan","return"]:
		var frames=[]
		for i in (144 if mode=="approach" else 90):
			var shift=Vector2.ZERO
			if mode=="pan":shift=Vector2(660,280)*sin(TAU*i/90)
			if mode=="return":shift=Vector2(-380*sin(TAU*i/90),180*sin(2*TAU*i/90))
			cam.position=center+shift
			view.cull_rect=Rect2(cam.position-Vector2(1024,604),Vector2(2048,1280))
			acc+=1./60.
			var launches=0
			var step_start=Time.get_ticks_usec()
			while acc>=sim.dt:
				sim.step()
				view.on_step()
				launches+=sim.native.get_projectile_launches().size()/6
				for ev in sim.view_events:
					if ev.get("kind","")=="skill_particle":view.play_cue_particle(ev.preset,ev.unit)
					if ev.get("kind","")=="object_state" and ev.has("ob"):view.on_object_state(ev.ob,String(ev.state),ev.get("previous_def",{}))
				sim.view_events.clear()
				acc-=sim.dt
			var before=Time.get_ticks_usec()
			view.advance(1./60.)
			var after=Time.get_ticks_usec()
			await RenderingServer.frame_post_draw
			var now=Time.get_ticks_usec()
			var pos=[]
			if view._homing_layer!=null:pos.append_array(view._homing_layer.positions)
			for layer in [view._piercing_layer,view._chain_layer,view._ricochet_layer]:
				if layer==null:continue
				for k in range(0,layer.bolts.size(),layer.stride):pos.append(Vector2(layer.bolts[k],layer.bolts[k+1]))
			var screen=Rect2(cam.position-Vector2(960,540),Vector2(1920,1080))
			var visible=0
			for pt in pos:
				if screen.has_point(view.world(pt.x,pt.y,view.renderer.ground_at(pt.x,pt.y))):visible+=1
			var particles=0 if view._projectile_particles==null else view._projectile_particles.plays.size()
			var beams=0 if view._beam_layer==null else view._beam_layer.flashes.size()
			var ms=(now-previous)*.001
			total_launches+=launches
			frames.append([sim.tick,ms,(before-step_start)*.001,(after-before)*.001,(now-after)*.001,launches,pos.size(),visible,particles,beams])
			if visible>peak:peak=visible

			previous=now
		print("BRAWL ",JSON.stringify([mode,sim.alive_count(0)+sim.alive_count(1),frames]))

		previous=Time.get_ticks_usec()
	print("LAUNCHES ",total_launches," PEAK ",peak)
	view.queue_free()
	quit(int(peak<20 or total_launches<50 or sim.n!=2000 or sim.alive_count(0)+sim.alive_count(1)!=2000))
