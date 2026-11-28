extends "res://tests/editor_paint_engine.gd"

func _initialize() -> void:
	await settle()
	temp_dir=OS.get_temp_dir().path_join("editor-selection-rest-%d"%OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(temp_dir)
	await start_editor()
	await fresh_map()
	var extra=ed.selection_extras
	for y in 24:
		for x in range(8 if y<12 else 12,32): ed.map.heights[y*32+x]=70
	extra.pins.assign([Vector2i(8,3),Vector2i(12,20)])
	extra.trace()
	check("はさみが段差に沿って曲がる",extra.contour.has(Vector2(8.5,10.5)) or extra.contour.has(Vector2(7.5,10.5)))
	extra.pins.append(Vector2i(20,10))
	extra.commit_scissors()
	check("閉じて選択へ",ed.selection_mask.active and ed.selection_mask.value(Vector2i(15,10))>0.5)
	ed.selection_mask.clear()
	extra.toggle()
	ed._height_ui.select_tool("brush")
	ed.set_brush_diameter(1)
	ed.layer_stack.groups.foreground=128
	var event:=InputEventMouseButton.new()
	event.button_index=MOUSE_BUTTON_LEFT
	event.pressed=true
	var c:=Vector2i(5,5)
	extra.quick_paint(event,c)
	event.pressed=false
	extra.quick_paint(event,c)
	extra.toggle()
	var gray:float=ed.selection_mask.value(c)
	check("クイックマスクの濃さ",is_equal_approx(gray,128/255.0))
	extra.channel("保存")
	for mode in ["置き換え","加算","減算","交差"]:
		ed.selection_mask.set_value(c,0.75)
		extra.channel(mode)
		var expected:float={"置き換え":gray,"加算":0.75,"減算":0.75*(1-gray),"交差":gray}[mode]
		check("チャンネルの"+mode,is_equal_approx(ed.selection_mask.value(c),expected))
	check("作業ファイルに濃さを保持",Marshalls.base64_to_raw(JSON.parse_string(ed.files.work_text()).editor_channels[0].weights).to_float32_array()[ed.map.idx(c)]==gray)
	var a=extra.distort(ed.selection_mask,10,4,555)
	check("歪める種を再現",a.values==extra.distort(ed.selection_mask,10,4,555).values)
	extra.float_selection()
	check("選択を浮かせて移動",ed.layer_stack.layers.size()==2 and ed._height_ui.selected_id=="move")
	ed.layer_ops.command(ed,"固定")
	check("下に固定",ed.layer_stack.layers.size()==1)
	ed.queue_free()
	await settle()
	DirAccess.remove_absolute(temp_dir)
	print("選択の追加操作の試験：成功 %d、失敗 %d"%[ok,ng])
	quit(int(ng>0))
