# 512四方の地図に両軍1000体。生存数を保つため試験だけHPを加算する。
# Godot --path . --script res://tests/bench_weather_pan.gd
extends SceneTree

const Loader := preload("res://scripts/data_loader.gd")
const Map := preload("res://scripts/battle_map.gd")
const Sim := preload("res://scripts/battle_sim.gd")
const Tiles := preload("res://scripts/tileset.gd")

# 自動読み込み済みの戦闘と同じ状態で開始する。
func _initialize() -> void:
	run.call_deferred()


# 天候ごとに往復してフレーム通知間隔・計算・描画準備を順に記録する。
func run() -> void:
	if DisplayServer.get_name()=="headless" or not ClassDB.class_exists("WeatherField"):
		push_error("描画可能なWindows版とWeatherFieldが必要")
		quit(2)
		return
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
	var view=load("res://scripts/battle_view.gd").new()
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
	# 本体と同じ順序で、入力後にカメラの反映を待たずに天候を更新する。
	if "--edges" in OS.get_cmdline_user_args():
		var failures := 0
		for hour in ["night","evening","morning"]:
			sim.field_light = hour
			for i in 12:
				cam.zoom = Vector2.ONE * [1.0,1.5,2.0][i%3]
				cam.position = home + Vector2(73,-36)*i
				var span: Vector2 = root.get_visible_rect().size / cam.zoom
				view.cull_rect = Rect2(cam.position-span/2,span).grow(64)
				view.advance(1./60.)
				await RenderingServer.frame_post_draw
				for layer in [view._weather_art.tint,view._weather_art.sky,view._weather_art._dusk]:
					if not layer.visible: continue
					var bounds: Rect2 = layer.get_global_transform_with_canvas()*Rect2(Vector2.ZERO,layer.size)
					if not bounds.grow(.01).encloses(root.get_visible_rect()): failures+=1
		print("EDGE_FAILURES ",failures)
		quit(int(failures!=0))
		return
	var kinds=preload("res://scripts/weather_catalog.gd").IDS
	var prev=Time.get_ticks_usec()
	var acc=0.0
	var elapsed=1./60.
	var n=60
	for key in ["warm"]+kinds:
		sim.weather.setup("clear" if key=="warm" else key)
		sim.sunny_sky = key=="clear"
		var times=[]
		var logic=[]
		var draw=[]
		var events=0
		var first=sim.tick
		for i in n+4:
			cam.position=home+Vector2(286,125)*sin(TAU*i/n)
			cam.force_update_scroll()
			var vs: Vector2 = root.get_visible_rect().size / cam.zoom
			view.cull_rect = Rect2(cam.position - vs / 2 - Vector2(64,64), vs + Vector2(128,200))
			var start=Time.get_ticks_usec()
			var steps=mini(8,int(acc/sim.dt))
			for z in steps:
				sim.step()
				view.on_step()
				events+=sim.native.get_events().size()/5
			acc-=steps*sim.dt
			var mid=Time.get_ticks_usec()
			view.advance(elapsed)
			var end=Time.get_ticks_usec()
			await RenderingServer.frame_post_draw
			var now=Time.get_ticks_usec()
			var ms=(now-prev)*.001
			prev=now
			elapsed=minf(.25,ms*.001);acc=minf(.25,acc+elapsed)
			if i>=4:
				times.append(ms)
				logic.append((mid-start)*.001)
				draw.append((end-mid)*.001)
		print("PAN ",JSON.stringify([key,sim.tick,sim.tick-first,sim.alive_count(0)+sim.alive_count(1),events,times,logic,draw]))
		if sim.alive_count(0)+sim.alive_count(1)!=2000 or sim.tick==first:
			quit(4)
			return
	quit()
