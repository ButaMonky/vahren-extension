extends "res://tests/editor_paint_engine.gd"

func launch() -> void:
	await settle()
	root.mode=Window.MODE_WINDOWED
	root.borderless=true
	root.size=Vector2i(1920,1080)
	temp_dir=OS.get_temp_dir().path_join("batch-ui-%d"%OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(temp_dir)
	await start_editor()
	await fresh_map()

func pixel(c:Vector2i,kind:String) -> Vector2:
	if kind=="single":return pos_at(c)
	var pane=ed.split_view.pane(kind)
	return pane.global_position+pane.project_ground(Vector2(c)+Vector2.ONE*0.5)

func finish(title:String) -> void:
	ed.queue_free()
	await settle()
	for f in DirAccess.get_files_at(temp_dir):DirAccess.remove_absolute(temp_dir.path_join(f))
	DirAccess.remove_absolute(temp_dir)
	print("%s：成功 %d、失敗 %d"%[title,ok,ng])
	quit(int(ng!=0))
func _initialize() -> void:
	await launch()
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps=0
	for dim:Vector2i in [Vector2i(96,64),Vector2i(512,512)]:
		ed.split_view.set_enabled(false)
		ed.replace_map(ed.BattleMap.blank_dict(dim.x,dim.y),false)
		ed.set_mode("height");ed.set_view_mode("top");ed.set_zoom_scale(1)
		var cell:=dim/2
		ed.look_at_cell(Vector2(cell)+Vector2.ONE*.5)
		ed.display.flags=63;ed._height_ui.select_tool("brush");ed.set_brush_diameter(3)
		for pane:String in ["single","top","iso"]:
			if pane!="single":ed.split_view.set_enabled(true);ed.split_view.activate_kind(pane)
			ed.look_at_cell(Vector2(cell)+Vector2.ONE*.5)
			await settle()
			var ms:=PackedFloat32Array()
			for mode:String in ["gray","bands","shade","slope","terrain"]:
				ed.set_height_display_mode(mode)
				await process_frame
				var p:=pixel(cell,pane)
				await motion(p,root.get_mouse_position());await RenderingServer.frame_post_draw
				var old:int=ed.map.h_at(cell)
				ed._height_ui.set_paint_height(90 if old<60 else 22)
				var t:=Time.get_ticks_usec()
				mouse(p,true);mouse(p,false)
				await RenderingServer.frame_post_draw
				ms.append((Time.get_ticks_usec()-t)/1000.)
				check("%s %s %s・筆が反映"%[dim,pane,mode],ed.map.h_at(cell)!=old)
			ms.sort()
			print("%d×%d %s 描画完了 中央値 %.3f ms"%[dim.x,dim.y,pane,ms[2]])
	await stroke_frames()
	await sample_colors()
	await finish("重ね表示の速さ")
func sample_colors() -> void:
	await fresh_map()
	ed.set_mode("height");ed.set_view_mode("top");ed._height_ui.select_tool("brush");ed.display.flags=63
	var c:=Vector2i(15,12)
	for pane:String in ["single","top","iso"]:
		if pane!="single":ed.split_view.set_enabled(true);ed.split_view.activate_kind(pane)
		ed.look_at_cell(Vector2(c)+Vector2.ONE*.5)
		for mode:String in ["bands","gray","shade","slope","terrain"]:
			ed.set_height_display_mode(mode)
			ed.begin_edit()
			for y in range(-2,3):
				for x in range(-2,3):ed.set_cell(c+Vector2i(x,y),"",12,-1)
			ed.end_edit();ed.flush()
			for frame in 12:await process_frame
			await RenderingServer.frame_post_draw
			var at:=Vector2i(pixel(c,pane))
			var color:=root.get_texture().get_image().get_pixelv(at)
			var prior:Dictionary={"bands":"702637","gray":"610808","shade":"d37a7a","slope":"853934","terrain":"976732"}
			var reference:=Color(String(prior[mode] if pane!="iso" else prior.terrain))
			var diff:=Vector3(color.r-reference.r,color.g-reference.g,color.b-reference.b).abs()
			check(pane+"・"+mode+" 中央の色 "+color.to_html(false),maxf(diff.x,maxf(diff.y,diff.z))<=2./255.)
		ed.split_view.set_enabled(false)

func stroke_frames() -> void:
	var c:=Vector2i(256,256)
	ed.set_height_display_mode("bands")
	for kind in ["top","iso"]:
		ed.split_view.activate_kind(kind);ed.look_at_cell(Vector2(c))
		await settle()
		var pane=ed.split_view.pane(kind)
		var pos:Vector2=pixel(c,kind)
		await motion(pos,root.get_mouse_position());mouse(pos,true)
		var timings:=PackedFloat32Array()
		for j in range(1,8):
			await RenderingServer.frame_post_draw
			var cell:=c+Vector2i(j,0)
			var dest:Vector2=pane.global_position+pane.project_ground(Vector2(cell)+Vector2.ONE*.5)
			var t:=Time.get_ticks_usec()
			drag_event(pos,dest)
			await RenderingServer.frame_post_draw
			timings.append((Time.get_ticks_usec()-t)/1000.)
			pos=dest
		mouse(pos,false);timings.sort()
		print("512×512 描き続ける %s 中央値 %.3f ms"%[kind,timings[3]])
