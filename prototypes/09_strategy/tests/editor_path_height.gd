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
const Paths:=preload("res://scripts/editor/path_model.gd")
const Carve:=preload("res://scripts/editor/path_carve.gd")

func _initialize() -> void:
	await launch()
	for kind in ["single","top","iso"]:
		await fresh_map()
		if kind!="single":ed.split_view.set_enabled(true);ed.split_view.activate_kind(kind)
		ed._height_ui.select_tool("path")
		var p=ed.path_tool
		p.command("新規")
		var line:Dictionary={"closed":false,"nodes":[Paths.node(Vector2(8.5,11.5)),Paths.node(Vector2(15.5,11.5)),Paths.node(Vector2(22.5,11.5))]}
		if kind=="iso":line.nodes[0][5]=-5;line.nodes[1][3]=-4
		p.active().lines=[line];p.line_index=0;p.tool_mode=1
		ed.look_at_cell(Vector2(15.5,11.5))
		await settle()
		await tap(pixel(Vector2i(15,11),kind))
		check(kind+"・地図上の点を選ぶ",p.held==1)
		p.edit_node_height(40,false)
		p.edit_node_height(15,true)
		Carve.show_for(ed)
		var d=ed.get_child(-1)
		d.opts.mode=3;d.opts.road=false;d.opts.width=3;d.opts.soft=3
		d.load_profile();d.refresh()
		check(kind+"・弧長の点で絶対40",ed.map.h_at(Vector2i(15,11))==40)
		if kind!="iso":check("縁のぼかしと幅の外",ed.map.h_at(Vector2i(15,13))>4 and ed.map.h_at(Vector2i(15,13))<40 and ed.map.h_at(Vector2i(15,15))==4)
		d.opts.relative=true;d.load_profile();d.refresh()
		check(kind+"・相対15を元4に加算",ed.map.h_at(Vector2i(15,11))==19)
		ed.set_bottom_panel(ed._section);ed._section._choose_mode("path")
		check("パスを通る断面",ed._section.cells().has(Vector2i(15,11)))
		d.finish(false)
		ed.set_bottom_panel(null)
		ed.split_view.set_enabled(false)
	await finish("パスに沿った高さ")
