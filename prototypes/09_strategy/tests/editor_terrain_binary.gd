extends "res://tests/editor_gimp_keys.gd"

const CENTER := Vector2i(16,12)

func _initialize() -> void:
	await settle()
	root.mode=Window.MODE_WINDOWED
	root.borderless=true
	root.size=Vector2i(1920,1080)
	await start_editor()
	await fresh_map()
	ed.set_mode("terrain")
	var tool = ed.tools[ed._tool_numbers.tool_terrain]
	ed._select_tool(ed._tool_numbers.tool_terrain)
	tool.select_terrain("rock")
	ed.set_brush_diameter(5)
	var choice := ed.find_child("TerrainBrushTip",true,false) as OptionButton
	check("設定に6種類の筆先が並ぶ",choice != null and choice.item_count == 6)
	var expected := [21,25,13]
	for i in tool.Tips.BRUSHES.size():
		choice.select(i)
		choice.item_selected.emit(i)
		var sites: Array[Vector2i] = ed.brush_cells(CENTER)
		check(tool.Tips.BRUSHES[i]+"の筆先",sites.size()==expected[i] if i<expected.size() else (not sites.is_empty() and sites.has(CENTER)==(i!=3)))
	choice.select(1)
	choice.item_selected.emit(1)
	for layout in ["top","iso","split_top","split_iso"]:
		if layout.begins_with("split"):
			ed.split_view.set_enabled(true)
			ed.split_view.activate_kind(layout.trim_prefix("split_"))
		else: ed.set_view_mode(layout)
		ed.look_at_cell(Vector2(CENTER)+Vector2.ONE*.5)
		await settle()
		var pos := pos_at(CENTER)
		if layout.begins_with("split"):
			var pane=ed.split_view.pane(layout.trim_prefix("split_"))
			pos=pane.global_position+pane.project(Vector2(CENTER)+Vector2.ONE*.5,ed.map.h_at(CENTER))
		await tap(pos)
		var count: int=ed.map.terrain.count("rock")
		check(layout+"の四角の筆が25マスを塗る",count==25 and ed.map.terrain[ed.map.idx(CENTER+Vector2i(2,2))]=="rock")
		ed.undo()
	ed.split_view.set_enabled(false)
	ed.set_view_mode("top")
	ed.look_at_cell(Vector2(CENTER)+Vector2.ONE*.5)
	var mask=ed.selection_mask
	mask.set_value(CENTER,.49)
	mask.set_value(CENTER+Vector2i.RIGHT,.5)
	mask.set_value(CENTER+Vector2i.DOWN,.51)
	await settle()
	await tap(pos_at(CENTER))
	check("選択の半分以上だけを塗る",ed.map.terrain.count("rock")==2 and ed.map.terrain[ed.map.idx(CENTER)]=="grass")
	check("地形の選択の見本も0か1",ed.edit_selection().value(CENTER)==0 and ed.edit_selection().value(CENTER+Vector2i.RIGHT)==1)
	await key(KEY_E,false,true)
	await tap(pos_at(CENTER))
	check("消しゴムも同じ範囲だけを背景地形に戻す",ed.map.terrain.count("unset")==2)
	ed.set_mode("height")
	check("高さモードに戻ると元の選択の濃淡",is_equal_approx(ed.selection_weight(CENTER),.49) and ed.selection_weight(CENTER+Vector2i.RIGHT)==.5)
	ed.set_mode("terrain")
	ed._select_tool(ed._tool_numbers.tool_select)
	var method := ed.find_child("TerrainSelectionMethod",true,false) as OptionButton
	ed.map.terrain[ed.map.idx(CENTER)]="rock"
	ed.map.terrain[ed.map.idx(CENTER+Vector2i.RIGHT)]="rock"
	ed.map.terrain[ed.map.idx(CENTER+Vector2i(2,1))]="rock"
	method.select(1)
	method.item_selected.emit(1)
	await tap(pos_at(CENTER))
	check("つながる同じ地形は上下左右の2マス",ed.selection_mask.values.count(1.0)==2 and ed.selection_mask.value(CENTER+Vector2i(2,1))==0)
	method.select(2)
	method.item_selected.emit(2)
	await tap(pos_at(CENTER))
	check("地図全体なら斜めに離れた3マスも選ぶ",ed.selection_mask.values.count(1.0)==3 and ed.selection_mask.value(CENTER+Vector2i(2,1))==1)
	ed.undo()
	check("地形の選択を取り消す",ed.selection_mask.values.count(1.0)==2)
	ed.queue_free()
	await settle()
	print("地形の二値ブラシ：成功 %d、失敗 %d"%[ok,ng])
	quit(int(ng>0))
