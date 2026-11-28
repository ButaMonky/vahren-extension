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
	for kind in ["single","top","iso"]:
		await fresh_map()
		if kind!="single":
			ed.split_view.set_enabled(true)
			ed.split_view.activate_kind(kind)
			ed.look_at_cell(Vector2(15.5,12.5))
		ed._height_ui.select_tool("brush")
		var c:=Vector2i(15,12)
		ed.set_brush_diameter(5)
		ed._height_ui._paint.mode="add"
		ed._height_ui._paint.opacity=1.0
		ed._height_ui.set_paint_height(ed._height_ui.sea_level()+4)
		if kind=="top":ed.layer_stack.add(ed)
		if kind=="iso":ed.selection_mask.set_value(c,1.0);ed.selection_mask.active=true
		await settle()
		var start:int=ed.map.h_at(c)
		await tap(pixel(c,kind))
		var first:int=ed.map.h_at(c)
		await tap(pixel(c,kind))
		check(kind+"・2本目も加算",ed.map.h_at(c)==first+4 and first>start)
		ed._height_ui._paint.mode="normal"
		ed._height_ui.set_paint_height(12)
		await tap(pixel(c,kind))
		ed._height_ui.set_paint_height(15)
		await tap(pixel(c,kind))
		check(kind+"・標準の2本目で15",ed.map.h_at(c)==15)
		ed._height_ui._paint.mode="add"
		ed._height_ui.set_paint_height(ed._height_ui.sea_level()+4)
		ed._height_ui._paint.incremental=true
		var p:=pixel(c,kind)
		await motion(p,root.get_mouse_position())
		mouse(p,true)
		drag_event(p,p+Vector2(24,0));drag_event(p+Vector2(24,0),p)
		mouse(p,false)
		await settle()
		check(kind+"・往復で同じ筆の中で加算",ed.map.h_at(c)>19)
		ed.split_view.set_enabled(false)
		ed.selection_mask.active=false
	check("重ね塗りがいつも見える",shown("PaintIncremental"))
	var ui=ed._height_ui
	for tip in ["square","star"]:
		ui._choose_brush(ui.Catalog.BRUSH_IDS.find(tip))
		await click_control("BrushShapeChoice")
		await number("PaintBlur",100)
		var image:Image=panel_control("BrushShapeChoice").icon.get_image()
		var soft:=false
		for y in image.get_height():
			for x in image.get_width():
				var a:=image.get_pixel(x,y).a
				if a>0 and a<1:soft=true
		check(tip+"・中間の濃さ",soft)
		await number("PaintBlur",0)
		check(tip+"・絵の変化",image.get_data()!=panel_control("BrushShapeChoice").icon.get_image().get_data())
		await click_control("BrushShapeChoice")
	ui.select_tool("pencil")
	await click_control("BrushShapeChoice")
	check("鉛筆はぼかしを出さない",not shown("PaintBlur"))
	await finish("ブラシの直し")
