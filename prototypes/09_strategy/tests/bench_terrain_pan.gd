# 512四方の地図に両軍1000体。生存数を保つため試験だけHPを加算する。
# Godot --path . --script res://tests/bench_terrain_pan.gd
extends SceneTree

const Loader := preload("res://scripts/data_loader.gd")
const Map := preload("res://scripts/battle_map.gd")
const Sim := preload("res://scripts/battle_sim.gd")
const Tiles := preload("res://scripts/tileset.gd")

# 同じ地形を一括で描いた場合と、色・深度・合成の画素列を照合する。
class Probe extends "res://scripts/battle_view.gd":
	var reference := false

	func _draw_window_tiles(canvas: CanvasItem, depth: bool) -> void:
		if reference:
			_surface_tiles[int(depth)].clear()
			draw_patch(canvas, _terrain_window, depth)
		else:
			super._draw_window_tiles(canvas, depth)


# 自動読み込み済みの戦闘と同じ状態で開始する。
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
	if "--pixels" in OS.get_cmdline_user_args():
		await compare_pixels(view,cam,home,map)
		return
	var kinds=["off_pan","long","back","fog","aurora"]
	var prev=Time.get_ticks_usec()
	var acc=0.0
	var elapsed=1./60.
	var n=60
	for key in ["warm"]+kinds:
		if key=="fog":
			view._weather_art=climate
			climate.show()
		sim.weather.setup("clear" if key in ["warm","off_pan","long","back"] else key)
		var changes=[]
		var times=[]
		var logic=[]
		var draw=[]
		var events=0
		var first=sim.tick
		for i in n+4:
			cam.position=home+Vector2(286,125)*sin(TAU*i/n)
			if key=="long": cam.position=home+Vector2(45,15)*i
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
			var prev_window=view._terrain_window
			view.advance(elapsed)
			if i>=4 and prev_window!=view._terrain_window:changes.append(i-4)
			var end=Time.get_ticks_usec()
			await RenderingServer.frame_post_draw
			var now=Time.get_ticks_usec()
			var ms=(now-prev)*.001
			prev=now
			elapsed=minf(.25,ms*.001);acc=minf(.25,acc+elapsed)
			# 遠方からの復帰と天候変更直後は定常区間と分けて残す。
			if i==0: print("START ",key," ",ms)
			if i>=4:
				times.append(ms)
				logic.append((mid-start)*.001)
				draw.append((end-mid)*.001)
		print("WINDOW ",key," ",changes)
		print("PAN ",JSON.stringify([key,sim.tick,sim.tick-first,sim.alive_count(0)+sim.alive_count(1),events,times,logic,draw]))
		if sim.alive_count(0)+sim.alive_count(1)!=2000 or sim.tick==first:
			quit(4)
			return
	quit()


# -- --pixels で復帰・地形変更・拡大を比較。画像の読戻しは速度測定から分ける。
func compare_pixels(view: Probe, cam: Camera2D, home: Vector2, map) -> void:
	var saved=[]
	var failures:=0
	for i in 9:
		var delta:Vector2=[Vector2.ZERO,Vector2(570,80),Vector2(1240,510),Vector2(-860,-670),Vector2.ZERO,Vector2.ZERO,Vector2(680,490),Vector2.ZERO,Vector2.ZERO][i]
		if i==5:
			var c=Vector2i(239,98)
			map.heights[map.idx(c)]+=12
			view.terrain_changed([c])
		cam.zoom=Vector2.ONE*(1.5 if i==8 else 1.)
		cam.position=home+delta
		cam.force_update_scroll()
		var vs:Vector2=root.get_visible_rect().size/cam.zoom
		view.cull_rect=Rect2(cam.position-vs/2-Vector2(64,64),vs+Vector2(128,200))
		view.advance(0.)
		await RenderingServer.frame_post_draw
		var imgs=[view._bg_vp.get_texture().get_image(),view._depth_vp.get_texture().get_image(),root.get_texture().get_image()]
		if i==0:saved=imgs
		if i==4 and imgs[2].get_data()!=saved[2].get_data(): failures+=1
		if i==5 and imgs[0].get_data()==saved[0].get_data(): failures+=1
		view.reference=true
		view._redraw_surface()
		view._depth_full.visible=true
		view._depth_full.queue_redraw()
		view._depth_full.get_child(0).queue_redraw()
		await RenderingServer.frame_post_draw
		var j=0
		for target in [view._bg_vp,view._depth_vp,root]:
			var img=target.get_texture().get_image()
			var same=imgs[j].get_data()==img.get_data()
			print("CMP ",i," ",j," ",same)
			if not same: failures+=1
			j+=1
		view.reference=false
		view._redraw_surface()
		view._depth_full.visible=true
		view._depth_full.queue_redraw()
		view._depth_full.get_child(0).queue_redraw()
		await RenderingServer.frame_post_draw
	print("PIXEL_FAILURES ",failures)
	quit(int(failures!=0))
