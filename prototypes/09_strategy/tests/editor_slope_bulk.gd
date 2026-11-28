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
func keys_of(edmap) -> Dictionary:
	var result:={}
	for axis in 2:
		var table:Dictionary=edmap.borders.horizontal if axis==0 else edmap.borders.vertical
		for i in table:result[Vector3i(i%edmap.width,i/edmap.width,axis)]=table[i]
	return result

func _initialize() -> void:
	await launch()
	var c:=Vector2i(15,12)
	for pane:String in ["single","top","iso"]:
		await fresh_map();ed._height_ui.select_tool("edge_slope")
		if pane!="single":ed.split_view.set_enabled(true);ed.split_view.activate_kind(pane)
		ed.look_at_cell(Vector2(c)+Vector2.ONE*.5)
		var tool=ed.edge_slope
		tool.method=1;tool.value=2;ed.set_brush_diameter(3)
		await settle()
		var want:={}
		var cells:Array=ed.brush_cells(c)
		for a:Vector2i in cells:
			if a+Vector2i.RIGHT in cells:want[Vector3i(a.x,a.y,0)]=2
			if a+Vector2i.DOWN in cells:want[Vector3i(a.x,a.y,1)]=2
		await tap(pixel(c,pane))
		check(pane+" ブラシの場所と数",not want.is_empty() and keys_of(ed.map)==want)
		ed.undo();check(pane+" 一回で元へ",keys_of(ed.map).is_empty())
		var mask=ed.selection_mask
		for entry in [[c,1.],[c+Vector2i.RIGHT,.5],[c+Vector2i.DOWN,.49]]:mask.set_value(entry[0],entry[1])
		mask.active=true
		tool.selection_bulk(ed,false,1)
		check(pane+" 内側 1 か所",keys_of(ed.map)=={Vector3i(c.x,c.y,0):1})
		ed.undo()
		tool.selection_bulk(ed,true,2)
		var perimeter:={}
		for k:Vector3i in [Vector3i(14,12,0),Vector3i(16,12,0),Vector3i(15,11,1),Vector3i(16,11,1),Vector3i(15,12,1),Vector3i(16,12,1)]:perimeter[k]=2
		check(pane+" 外周 6 か所",keys_of(ed.map)==perimeter)
		ed.undo()
		ed.begin_edit();ed.set_cell(c,"",20,-1);ed.end_edit();ed.flush()
		check(pane+" 高低差・全体",tool.matching(ed,2,2,10,false).size()==4)
		check(pane+" 高低差・選択",tool.matching(ed,2,2,10,true)=={Vector3i(c.x,c.y,0):2})
		check(pane+" 差が小さい境目",tool.matching(ed,3,1,2,true).is_empty())
		var other:String="water" if ed.map.terrain[ed.map.idx(c)]!="water" else "grass"
		var terrain:String=ed.map.terrain[ed.map.idx(c)]
		ed.map.terrain[ed.map.idx(c)]=other
		check(pane+" 地形の組・全体",tool.matching(ed,4,2,0,false,other,terrain).size()==4)
		check(pane+" 地形の組・選択",tool.matching(ed,4,2,0,true,terrain,other)=={Vector3i(c.x,c.y,0):2})
		tool.rules(ed);await settle()
		var dlg=ed.get_child(-1)
		check(pane+" 色の下見",tool.previewing and tool.changed.size()==4)
		dlg.confirmed.emit();await settle()
		check(pane+" 下見を確定",keys_of(ed.map).size()==4 and not tool.previewing)
		ed.undo();check(pane+" 一括を元へ",keys_of(ed.map).is_empty())
		ed.split_view.set_enabled(false)
	await finish("坂/崖の一括指定")
