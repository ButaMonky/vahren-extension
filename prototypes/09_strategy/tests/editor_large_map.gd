extends "res://tests/editor_paint_engine.gd"

func click_input(pos: Vector2,down: bool) -> void:
	var e:=InputEventMouseButton.new()
	e.position=pos
	e.global_position=pos
	e.button_index=MOUSE_BUTTON_LEFT
	e.button_mask=MOUSE_BUTTON_MASK_LEFT if down else 0
	e.pressed=down
	root.push_input(e,true)

func _initialize() -> void:
	await settle()
	root.mode=Window.MODE_WINDOWED
	root.borderless=true
	root.size=Vector2i(1920,1080)
	temp_dir=OS.get_temp_dir().path_join("editor-large-%d"%OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(temp_dir)
	await start_editor()
	ed.replace_map(ed.BattleMap.blank_dict(512,512),false)
	ed.set_mode("height")
	var s=ed.layer_stack
	for i in 9:
		var l:Dictionary=s.sheet("高さ %d"%i,Vector2i(512,512))
		l.heights.fill(10+i)
		l.influence.fill(0.4)
		s.layers.append(l)
	s.select(ed,9)
	ed.split_view.set_enabled(true)
	ed.split_view.activate_kind("top")
	ed.set_zoom_scale(0.125)
	ed.look_at_cell(Vector2(256.5,256.5))
	s.compose(ed,Rect2i(0,0,512,512))
	ed._height_ui.select_tool("brush")
	ed.set_brush_diameter(128)
	ed._height_ui.set_paint_height(140)
	await settle()
	var pane=ed.split_view.pane("top")
	var pos:Vector2=pane.global_position+pane.project(Vector2(256.5,256.5),0)
	root.warp_mouse(pos)
	await settle()
	await RenderingServer.frame_post_draw
	var prior:int=ed.map.h_at(Vector2i(256,256))
	var start:=Time.get_ticks_usec()
	click_input(pos,true)
	click_input(pos,false)
	var input_ms:=(Time.get_ticks_usec()-start)/1000.0
	await RenderingServer.frame_post_draw
	var ms:=(Time.get_ticks_usec()-start)/1000.0
	print("描く %.3f ms（入力 %.3f ms）"%[ms,input_ms])
	check("直径128が中心を塗る",ed.map.h_at(Vector2i(256,256))!=prior)
	check("入力から画面まで33ms以内",ms<=33)
	ed._height_ui.select_tool("move")
	start=Time.get_ticks_usec()
	s.set_property(ed,9,"offset",Vector2i(2,1))
	await RenderingServer.frame_post_draw
	print("移動 %.3f ms"%((Time.get_ticks_usec()-start)/1000.0))
	start=Time.get_ticks_usec()
	preload("res://scripts/editor/height_noise.gd").show_noise(ed,{"target":1,"seed":9182},true)
	await RenderingServer.frame_post_draw
	print("ノイズ %.3f ms"%((Time.get_ticks_usec()-start)/1000.0))
	var file:=temp_dir.path_join("large.work.json")
	start=Time.get_ticks_usec()
	var written:bool=ed.files.write_text(file,ed.files.work_text())
	print("保存 %.3f ms"%((Time.get_ticks_usec()-start)/1000.0))
	var disk:=FileAccess.open(file,FileAccess.READ)
	print("作業ファイル %d bytes"%disk.get_length())
	disk.close()
	var backup_dir:=temp_dir.path_join("backup")
	DirAccess.make_dir_recursive_absolute(backup_dir)
	ed.autosave.directory=backup_dir
	ed.autosave.capture()
	print("自動保存の写し %.3f ms"%ed.autosave.last_snapshot_ms)
	while ed.autosave.worker and ed.autosave.worker.is_alive():await process_frame
	ed.autosave._process(0)
	for backup in DirAccess.get_files_at(backup_dir):DirAccess.remove_absolute(backup_dir.path_join(backup))
	DirAccess.remove_absolute(backup_dir)
	start=Time.get_ticks_usec()
	var opened:int=ed.open_tab(file)
	print("開く %.3f ms"%((Time.get_ticks_usec()-start)/1000.0))
	check("512×512・10枚の往復",written and opened>=0 and ed.map.width==512 and ed.layer_stack.layers.size()==10)
	ed.queue_free()
	await settle()
	DirAccess.remove_absolute(file);DirAccess.remove_absolute(temp_dir)
	print("大きい地図の試験：成功 %d、失敗 %d"%[ok,ng])
	quit(int(ng>0))
