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
	ed.replace_map(ed.BattleMap.blank_dict(512,512),false)
	ed.set_mode("height");ed._height_ui.select_tool("brush");ed.set_brush_diameter(9)
	ed.split_view.set_enabled(true);ed.selection_extras.toggle();ed.layer_stack.groups.foreground=255
	for kind in ["top","iso"]:
		ed.split_view.activate_kind(kind);ed.look_at_cell(Vector2(256,256));await settle()
		var times:Array[float]=[]
		for j in 7:
			var pos:=pixel(Vector2i(251+j*2,256),kind)
			await motion(pos,root.get_mouse_position())
			var t:=Time.get_ticks_usec();mouse(pos,true);mouse(pos,false)
			for pane in ["top","iso"]:ed.split_view.pane(pane)._sync_selection()
			times.append((Time.get_ticks_usec()-t)/1000.0)
			await settle()
		times.sort();print("512×512 2画面 ",kind," 1筆中央値 %.3f ms"%times[3])
		check(kind+" 中央値16ms以内",times[3]<=16)
		check(kind+" 描いた選択率",ed.selection_mask.value(Vector2i(257,256))>.98 and ed.selection_mask.value(Vector2i(257,300))==0)
	var probe:=pixel(Vector2i(256,263),"iso")
	await RenderingServer.frame_post_draw
	var red:=root.get_texture().get_image().get_pixelv(Vector2i(probe))
	ed.selection_extras.toggle();await settle();await RenderingServer.frame_post_draw
	var bare:=root.get_texture().get_image().get_pixelv(Vector2i(probe))
	check("未選択の地面に赤い膜",red.r>bare.r and red.g<bare.g)
	ed.selection_extras.toggle()
	var panels=ed._height_ui.panels
	for side in ["left","right"]:
		panels.set_state(side,"normal");await settle()
		var grip=panels._grips[side];var point:Vector2=grip.get_global_rect().get_center()
		var width:float=panels._normal[side].size.x
		var to:=point+Vector2(36 if side=="left" else -36,0)
		await motion(point,root.get_mouse_position());mouse(point,true);drag_event(point,to);mouse(to,false);await settle()
		check(side+" 幅のドラッグ",panels._normal[side].size.x>width+20)
		for expected in ["slim","hidden","normal"]:
			var b:Button=panels._edges[side]
			await tap(b.get_global_rect().get_center())
			check(side+" 見える端から "+expected,b.is_visible_in_tree() and panels.state(side)==expected)
	ed.split_view.set_enabled(false);ed.set_view_mode("iso");await settle()
	check("単画面の膜もシェーダーで表示",ed.overview.visible and ed.overview.material.get_shader_parameter("quick_mask"))
	await finish("クイックマスクとパネル")
