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

const BRUSHES:=["brush","pencil","ink","airbrush","eraser","blur","stamp","heal","smudge","dodge","footprint","edge_slope","mask","fix"]
func sample_patch(p:Vector2) -> Image:
	await RenderingServer.frame_post_draw
	return root.get_texture().get_image().get_region(Rect2i(Vector2i(p)-Vector2i(30,30),Vector2i(60,60)))

func move_pointer(p:Vector2) -> void:
	root.warp_mouse(p)
	var e:=InputEventMouseMotion.new();e.position=p;e.global_position=p;root.push_input(e,true)
	await process_frame;await process_frame

func changed_pixels(a:Image,b:Image) -> int:
	var result:=0
	for y in a.get_height():
		for x in a.get_width():
			if a.get_pixel(x,y)!=b.get_pixel(x,y):result+=1
	return result

func _initialize() -> void:
	await launch();DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	ed.set_mode("height");ed.set_brush_diameter(5);ed.edge_slope.method=1
	var ids:Array=ed._height_ui.Catalog.NAMES.keys()
	ids.append_array(["quick_mask","layer_mask","section_line","guide"])
	for kind in ["top_single","iso_single","top","iso"]:
		var single:bool=kind.ends_with("_single")
		ed.split_view.set_enabled(not single)
		if single:ed.set_view_mode("top" if kind=="top_single" else "iso")
		else:ed.split_view.activate_kind(kind)
		for id:String in ids:
			var tool:=id
			if id in ["quick_mask","layer_mask"]:tool="brush"
			elif id=="section_line":tool="ruler"
			elif id=="guide":tool="move";ed.guides.shown=true
			if id=="quick_mask":ed.selection_extras.toggle()
			if id=="layer_mask":
				var l:Dictionary=ed.layer_stack.layers[ed.layer_stack.selected]
				l.mask=PackedFloat32Array();l.mask.resize(l.heights.size());l.mask.fill(1)
				ed.layer_stack.groups.editing=l
			ed._height_ui.select_tool(tool)
			if id=="section_line":
				ed.set_bottom_panel(ed._section)
				ed._section._choose_mode("line")
			ed.look_at_cell(Vector2(15.5,12.5));await process_frame;await process_frame
			var view: String="single" if single else kind
			var target:=pixel(Vector2i(15,12),view)
			await move_pointer(pixel(Vector2i(5,5),view))
			var before:=await sample_patch(target)
			await move_pointer(target)
			var hits:=changed_pixels(before,await sample_patch(target))
			var cursor:String=ed.tool_cursor.resolve(ed,tool)
			var is_brush:=tool in BRUSHES
			var fields:=true
			if is_brush:
				for name_text in ["BrushShapeChoice","HeightBrushSize","PaintAspect","PaintAngle","PaintSpacing"]:
					fields=fields and panel_control(name_text)!=null
				fields=fields and (panel_control("PaintBlur")!=null)==(tool not in ["pencil","edge_slope","footprint","mask"])
			print("AUDIT|%s|%s|%d|%d|%s"%[kind,id,hits,int(fields),cursor])
			check(kind+" "+id,hits>0 and fields)
			if id=="quick_mask":ed.selection_extras.toggle()
			if id=="layer_mask":ed.layer_stack.groups.editing={}
			if id=="section_line":ed._section._choose_mode("row")
	await verify_surface()
	await finish("道具の総点検")

# 土地に段差を付けて、画面に送った筆先の頂点と、その地面が投影される位置を比較。
func verify_surface() -> void:
	ed._height_ui.select_tool("pencil")
	ed.set_brush_diameter(5)
	ed.begin_edit()
	for y in range(7,18):
		for x in range(10,22):ed.set_cell(Vector2i(x,y),"",14+(x-10)/3*4,-1)
	ed.end_edit()
	for kind:String in ["top_single","iso_single","top","iso"]:
		var single:=kind.ends_with("_single")
		ed.split_view.set_enabled(not single)
		if single:ed.set_view_mode(kind.trim_suffix("_single"))
		else:ed.split_view.activate_kind(kind)
		ed.look_at_cell(Vector2(15.5,12.5))
		await settle()
		var target:=pixel(Vector2i(15,12),"single" if single else kind)
		await move_pointer(target)
		await RenderingServer.frame_post_draw
		var slot: String="single" if single else kind
		var cached:Array=ed.brush_tools.projections.get(slot,[])
		var aligned:=not cached.is_empty()
		if aligned:
			var line:PackedVector2Array=cached[1][0]
			var center:Vector2=cached[0][2]
			var edge:PackedVector2Array=ed.brush_tools.contours(ed._height_ui.paint_options())[0]
			for i in [0,11,22,37]:
				var pt:=center+edge[i]
				var cell:=Vector2i(pt.floor())
				var expected:Vector2
				if single:
					var h:float=ed.map.h_at(cell) if ed.overview.visible else ed.view.renderer.ground_at(pt.x,pt.y)
					expected=ed.to_screen(pt.x,pt.y,h)
				else:
					expected=ed.split_view.pane(kind).project(pt,ed.map.h_at(cell))
				aligned=aligned and line[i].distance_to(expected)<.01
		check(kind+"・筆先の4頂点が地面と一致",aligned)
