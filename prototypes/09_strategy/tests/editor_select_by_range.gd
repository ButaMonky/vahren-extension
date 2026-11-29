extends "res://tests/editor_gimp_keys.gd"

func _initialize() -> void:
	await settle()
	root.size=Vector2i(1920,1080)
	temp_dir=OS.get_temp_dir().path_join("terrain-range-%d"%OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(temp_dir)
	await start_editor()
	await fresh_map()
	preload("res://tests/selection_range_cases.gd").run(func(good:bool,title:String):check(title,good))
	var ui=ed.selection_ui
	var start:=Vector2i(14,12)
	var i:int=ed.map.idx(start)
	ed.map.heights[i]=80
	ed.map.heights[i+1]=80
	ed.map.heights[i+3]=80
	ui.antialias=false
	ui.range_config={"near":false,"height":true,"height_min":80,"height_max":80}
	for mode_name in ["height","terrain"]:
		ed.set_mode(mode_name)
		if mode_name=="height":ed._height_ui.select_tool("fuzzy")
		else:
			ed._select_tool(ed._tool_numbers.tool_select)
			var method=ed.find_child("TerrainSelectionMethod",true,false)
			method.select(1)
			method.item_selected.emit(1)
		await settle()
		for split in [false,true]:
			ed.split_view.set_enabled(split)
			if split:ed.split_view.activate_kind("top")
			ed.look_at_cell(Vector2(start)+Vector2.ONE*.5)
			await settle()
			var pos:=pos_at(start)
			if split:
				var pane=ed.split_view.pane("top")
				pos=pane.global_position+pane.project(Vector2(start)+Vector2.ONE*.5,ed.map.h_at(start))
			await tap(pos)
			check("%s・2画面%sのファジークリック"%[mode_name,split],ed.selection_mask.values.count(1.0)==2 and ed.selection_mask.values[i]==1)
		ed.split_view.set_enabled(false)
		if mode_name=="height":ed._height_ui.select_tool("by_color")
		else:
			var method=ed.find_child("TerrainSelectionMethod",true,false)
			method.select(2)
			method.item_selected.emit(2)
		await settle()
		var input:=ui._range_box.get_ref().find_child("RangeHeightMin",true,false).get_node("Input") as LineEdit
		input.text_changed.emit("+3")
		check(mode_name+"で高さの相対入力",ui.range_config.height_min==ed._height_ui.sea_level()+3)
		input.text_changed.emit("〔80〕")
		check(mode_name+"で高さの絶対入力",ui.range_config.height_min==80)
		var choose:=ui._range_box.get_ref().find_child("RangeChoose",true,false) as Button
		check(mode_name+"で比べ方と選ぶボタンを表示",choose!=null and choose.is_visible_in_tree())
		ui.refresh_range()
		check(mode_name+"で確定前の薄い下見",ui.range_hint!=null and ui.range_hint.values[i]>0 and ui.range_hint.values[i]<1)
		for how in ["replace","subtract","add","intersect"]:
			ui.mode=how
			choose.pressed.emit()
			check(mode_name+"・"+how,ed.selection_mask.values.count(1.0)==(0 if how=="subtract" else 3))
	ed.set_mode("height")
	ed._height_ui.select_tool("by_color")
	ed.split_view.set_enabled(true)
	await settle()
	var tick:=Time.get_ticks_usec()
	ui.refresh_range()
	print("32×24 比較下見 %.3f ms"%((Time.get_ticks_usec()-tick)/1000.))
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("user://task-101.png")
	ed.split_view.set_enabled(false)
	await preload("res://tests/selection_outside_checks.gd").run(ed,check)
	ed.queue_free()
	await settle()
	for file in DirAccess.get_files_at(temp_dir):DirAccess.remove_absolute(temp_dir.path_join(file))
	DirAccess.remove_absolute(temp_dir)
	print("範囲の比較：成功 %d、失敗 %d"%[ok,ng])
	quit(int(ng>0))
