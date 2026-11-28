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
	await launch();ed.set_mode("height")
	var ui=ed._height_ui
	for id in ["brush","airbrush","eraser","ink","stamp","heal","smudge","dodge","pencil"]:
		ui.select_tool(id);await settle()
		check(id+" の初期表示",shown("PaintBlur")==(id!="pencil"))
		if id=="pencil":continue
		await number("PaintBlur",0)
		var hard:Image=panel_control("BrushShapeChoice").icon.get_image()
		await number("PaintBlur",55.5)
		var soft:Image=panel_control("BrushShapeChoice").icon.get_image()
		check(id+" 筆先と効き方",hard.get_data()!=soft.get_data() and is_equal_approx(ui.paint_options().hardness,.445))
	for kind in ["single","top","iso"]:
		ed.split_view.set_enabled(kind!="single")
		if kind!="single":ed.split_view.activate_kind(kind)
		var c:=Vector2i(15,12)
		ed.look_at_cell(Vector2(c));ui.select_tool("edge_slope")
		var picker=ui._preview.find_children("*","OptionButton",true,false)[0]
		await press_item(picker.get_popup(),1)
		await settle()
		check(kind+" 坂の設定",shown("BrushShapeChoice") and shown("HeightBrushSize") and shown("PaintAspect") and shown("PaintAngle") and not shown("PaintBlur"))
		ui._choose_brush(1)
		var counts:Array=[]
		for size_value in [3,9]:
			await number("HeightBrushSize",size_value)
			var pos:=pixel(c,kind);await motion(pos,root.get_mouse_position())
			mouse(pos,true);await settle();counts.append(ed.edge_slope.changed.size());mouse(pos,false)
		check(kind+" サイズと境目",counts[0]>0 and counts[1]>counts[0])
		if kind!="single":
			var pane=ed.split_view.pane(kind)
			await motion(pixel(c,kind),root.get_mouse_position());await settle();await RenderingServer.frame_post_draw
			var edge:Array=pane._brush_paths.duplicate(true)
			var center:Vector2=pane.project_ground(Vector2(c)+Vector2.ONE*.5)
			ui.select_tool("brush");await settle();await motion(pixel(c,kind),root.get_mouse_position());await settle()
			var now:Vector2=pane.project_ground(Vector2(c)+Vector2.ONE*.5)
			var same:bool=not edge.is_empty() and edge.size()==pane._brush_paths.size()
			if same:
				for j in edge[0].size():
					if not (edge[0][j]-center).is_equal_approx(pane._brush_paths[0][j]-now):same=false
			check(kind+" 地面の輪郭が一致",same)
	await finish("ぼかしと坂のブラシ")
