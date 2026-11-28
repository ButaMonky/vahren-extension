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
	var s=ed._section
	ed.set_bottom_panel(s)
	for kind in ["single","top","iso"]:
		if kind!="single":
			ed.split_view.set_enabled(true)
			ed.split_view.activate_kind(kind)
		ed.look_at_cell(Vector2(14.5,11.5))
		await settle()
		var cell:=Vector2i(14,11)
		for m in ["row","column","line"]:
			s._choose_mode(m)
			if m=="line":s.pick_endpoint(Vector2i(4,4));s.pick_endpoint(Vector2i(20,4))
			var p:=pixel(cell,kind)
			await motion(p,root.get_mouse_position())
			var ev:=InputEventMouseButton.new()
			ev.position=p;ev.global_position=p;ev.button_index=MOUSE_BUTTON_RIGHT;ev.pressed=true;ev.double_click=true
			root.push_input(ev,true)
			mouse(p,false,false,false,false,MOUSE_BUTTON_RIGHT)
			await settle()
			check(kind+"・"+m+"を移動",s.cells().has(cell))
		ed.split_view.set_enabled(false)
	s._choose_mode("row");s.move_through(Vector2i(14,11))
	s.band_width=3;s.band_blur=3;s._input_cell=Vector2i(14,11)
	s.point_relative=false;s._submit_point("〔84〕")
	var v:Array=[]
	for y in range(11,15):v.append(ed.map.h_at(Vector2i(14,y)))
	check("ぼかした上下3行",v[0]==84 and v[0]>v[1] and v[1]>v[2] and v[2]>v[3] and v[3]>4 and ed.map.h_at(Vector2i(14,8))==v[3])
	ed.undo();s.band_blur=0;s.point_relative=true;s._submit_point("12")
	check("相対12・ぼかし0の帯",ed.map.h_at(Vector2i(14,8))==16 and ed.map.h_at(Vector2i(14,11))==16)
	s.point_relative=false;s._submit_point("〔12〕")
	check("絶対12",ed.map.h_at(Vector2i(14,11))==12)
	s._submit_point("+3");check("基準からの高さ",ed.map.h_at(Vector2i(14,11))==ed._height_ui.sea_level()+3)
	await finish("断面の操作")
