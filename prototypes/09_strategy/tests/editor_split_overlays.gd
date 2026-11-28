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
const Model:=preload("res://scripts/editor/path_model.gd")

func snap(area:Rect2) -> PackedByteArray:
	await settle()
	await RenderingServer.frame_post_draw
	var img:=root.get_texture().get_image().get_region(Rect2i(area))
	return img.get_data()

func overlay_ready(kind:String,flag:int) -> bool:
	await process_frame
	await RenderingServer.frame_post_draw
	if ed.split_view.enabled or ed.overview.visible:
		await RenderingServer.frame_post_draw
		var mat=ed.split_view.pane(kind)._material if ed.split_view.enabled else ed.overview.material
		return mat.get_shader_parameter("overlay_flags") & flag != 0
	var overlay=ed.display
	for frame in 90:
		await process_frame
		for block in overlay.cache.values():
			if flag in [1,2,8] and block[0]!=null:return true
			if flag==4 and not block[1].is_empty():return true
			if flag==16 and (not block[2].is_empty() or not block[3].is_empty()):return true
	return false

func _initialize() -> void:
	await launch()
	var cell:=Vector2i(15,12)
	ed.begin_edit()
	for y in range(10,15):
		for x in range(14,17):ed.set_cell(Vector2i(x,y),"",20,-1)
	ed.end_edit()
	var p=ed.path_tool
	p.command("新規")
	p.active().lines=[{"closed":false,"nodes":[Model.node(Vector2(11.5,12.5)),Model.node(Vector2(18.5,12.5))]}]
	p.line_index=0
	ed._height_ui.select_tool("path")
	ed.map.points["地点"]=cell
	ed.map.blocked[ed.map.idx(cell)]=1
	ed.mask[ed.map.idx(cell)]=1
	ed.map.areas["区域"]=Rect2i(12,10,4,4)
	for kind in ["single-top","single-iso","top","iso"]:
		if kind.begins_with("single"):ed.set_view_mode(kind.trim_prefix("single-"))
		else:ed.split_view.set_enabled(true);ed.split_view.activate_kind(kind)
		for y in range(10,15):
			for x in range(12,17):ed.map.blocked[ed.map.idx(Vector2i(x,y))]=1;ed.mask[ed.map.idx(Vector2i(x,y))]=1
		ed.mask[ed.map.idx(cell)]=1;ed.display.clear()
		ed.look_at_cell(Vector2(cell)+Vector2.ONE*.5)
		await settle()
		var region:Rect2=ed.split_view.area(kind) if ed.split_view.enabled else ed._map_space.get_global_rect()
		region=region.grow(-40)
		ed.display.flags=0;p.active().visible=false
		var base:=await snap(region)
		p.active().visible=true
		check(kind+"・パスと取っ手",await snap(region)!=base)
		base=await snap(region)
		for flag in [1,2,4,8]:
			ed.display.flags=flag
			check(kind+"・重ね表示%d"%flag,await overlay_ready(kind,flag) and await snap(region)!=base)
		ed.display.flags=16
		await overlay_ready(kind,16)
		check(kind+"・等高線",await snap(region)!=base)
		ed.display.flags=0
		base=await snap(region)
		ed.display.flags=32
		check(kind+"・境目",await snap(region)!=base)
		ed.display.flags=0
		base=await snap(region)
		ed.selection_extras.toggle()
		check(kind+"・クイックマスク",await snap(region)!=base)
		ed.selection_extras.toggle()
		ed._height_ui.select_tool("scissors")
		base=await snap(region)
		ed.selection_extras.pins=[Vector2i(13,11),Vector2i(16,12)] as Array[Vector2i]
		ed.selection_extras.contour=ed.selection_extras.pins.duplicate()
		check(kind+"・はさみの線と点",await snap(region)!=base)
		ed.selection_extras.pins.clear();ed.selection_extras.contour.clear()
		ed._height_ui.select_tool("path")
		base=await snap(region)
		ed.set_bottom_panel(ed._section);ed._section.move_through(cell);ed._section.band_width=2
		check(kind+"・断面の線と幅",await snap(region)!=base)
		ed.set_bottom_panel(null)
		await settle()
		ed.guides.items().append([0,15])
		ed.guides.shown=false;ed.guides.rulers=false;ed.guides.queue_redraw()
		base=await snap(region)
		ed.guides.shown=true;ed.guides.rulers=true;ed.guides.queue_redraw()
		check(kind+"・ガイドと定規",await snap(region)!=base)
		ed.guides.items().clear()
		base=await snap(region)
		ed.selection_mask.set_value(cell,1.0);ed.selection_mask.active=true
		check(kind+"・選択の境界",await snap(region)!=base)
		ed.selection_mask.active=false
		ed.paint_input.anchor=Vector2i(11,12);ed.paint_input.guide=Vector2i(18,15)
		ed._height_ui.select_tool("brush")
		ed.look_at_cell(Vector2(cell)+Vector2.ONE*.5)
		await settle()
		await motion(pixel(cell,kind if not kind.begins_with("single") else "single"),root.get_mouse_position())
		base=await snap(region)
		ed.set_brush_diameter(9);ed.paint_input.anchor=Vector2i(11,12);ed.paint_input.guide=Vector2i(16,10)
		check(kind+"・筆の輪郭と直線の下見",await snap(region)!=base)
		ed.set_brush_diameter(1)
		ed.paint_input.guide=Vector2i(-1,-1)
		base=await snap(region)
		ed.map.points["地点"]=Vector2i(11,10);ed.map.areas["区域"]=Rect2i(8,8,8,8)
		ed.map.deploy.append({"team":0,"role":"attack","dir":"any","name":"配置","rect":Rect2i(12,11,2,2)})
		check(kind+"・地点と区域と配置",await snap(region)!=base)
		ed.map.deploy.pop_back();ed.map.points["地点"]=cell;ed.map.areas["区域"]=Rect2i(12,10,4,4)
		ed._height_ui.select_tool("path")
		if kind=="iso":
			var pane=ed.split_view.pane("iso")
			p.line_index=0;p.tool_mode=1
			ed.look_at_cell(Vector2(11.5,12.5))
			await settle()
			var n:Array=p.active().lines[0].nodes[0]
			var start:Vector2=Model.point(n)
			var from:Vector2=pane.global_position+pane.project_ground(start)
			var to:Vector2=pane.global_position+pane.project_ground(start+Vector2(2,1))
			await motion(from,root.get_mouse_position());mouse(from,true);await settle();drag_event(from,to);await settle();mouse(to,false);await settle()
			check("斜め側でパスの点を動かす",Model.point(n).distance_to(start)>1)
			ed._height_ui.select_tool("handles")
			var tr=ed.transform_tools
			var q:Vector2=pane.global_position+pane.project_ground(Vector2(14.5,11.5))
			await motion(q,root.get_mouse_position());mouse(q,true);drag_event(q,q+Vector2(20,6));mouse(q+Vector2(20,6),false);await settle()
			check("斜め側で変形ピンを動かす",not tr.moved.is_empty() and tr.moved[0]!=tr.pins[0])
			tr.cancel(ed)
	await finish("重ね表示")
