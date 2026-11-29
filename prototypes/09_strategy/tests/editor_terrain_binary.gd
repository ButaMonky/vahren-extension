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
	await independent_layers()
	ed.queue_free()
	await settle()
	print("地形の二値ブラシ：成功 %d、失敗 %d"%[ok,ng])
	quit(int(ng>0))

# 新しい混合レイヤーの編集と、旧式で保存した地図の全マスを比較する。
func independent_layers() -> void:
	await fresh_map()
	ed.set_mode("terrain")
	ed._select_tool(ed._tool_numbers.tool_terrain)
	var tool=ed.tools[ed._tool_numbers.tool_terrain]
	tool.select_terrain("rock")
	tool.erasing=false
	ed.set_brush_diameter(1)
	ed.selection_mask.active=false
	var s=ed.layer_stack
	s.add(ed)
	var l:Dictionary=s.layers[1]
	var k:int=ed.map.idx(CENTER)
	var initial:PackedInt32Array=ed.map.heights.duplicate()
	var cells:Array[Vector2i]=[CENTER]
	tool.apply(cells)
	s.flush_cells(ed)
	s.finish_cells(ed,"地形の一筆")
	check("空レイヤーに地形だけ描ける",l.terrain[k]=="rock" and l.influence[k]==0 and ed.map.heights==initial and ed.map.terrain[k]=="rock")
	l.heights[k]=160
	l.influence[k]=0.25
	s.compose(ed,s.area(l))
	var mixed:PackedInt32Array=ed.map.heights.duplicate()
	tool.erasing=true
	tool.apply(cells)
	s.flush_cells(ed)
	s.finish_cells(ed,"地形の一筆")
	check("地形を消しても高さと影響度を保つ",ed.map.heights==mixed and l.influence[k]==0.25 and l.heights[k]==160 and l.terrain[k]=="" and ed.map.terrain[k]=="grass")
	ed.undo()
	check("取り消すと地形だけ復元",ed.map.heights==mixed and ed.map.terrain[k]=="rock")
	ed.redo()
	check("やり直しても高さは同じ",ed.map.heights==mixed and ed.map.terrain[k]=="grass")
	ed.undo()
	l.opacity=.625
	l.mask=PackedFloat32Array()
	l.mask.resize(l.heights.size())
	l.mask.fill(.8)
	s.compose(ed,s.area(l))
	check("高さが薄くても不透明度とマスクの積が半分なら地形が見える",ed.map.terrain[k]=="rock")
	l.mask[k]=.79
	s.compose(ed,s.area(l))
	check("積が半分未満なら地形は下を通す",ed.map.terrain[k]=="grass")
	l.mask_disabled=true
	s.compose(ed,s.area(l))
	check("マスクを無効化すると元の地形が見える",ed.map.terrain[k]=="rock")
	l.visible=false
	s.compose(ed,s.area(l))
	check("目を閉じると高さも地形も下を通す",ed.map.heights==initial and ed.map.terrain[k]=="grass")
	l.visible=true
	l.erase("mask_disabled")
	l.opacity=1.
	l.mask.fill(0)
	l.influence[k]=0
	ed.set_mode("height")
	ed._height_ui.select_tool("brush")
	s.groups.editing=l
	s.groups.foreground=255
	s.compose(ed,s.area(l))
	var stroke=ed.paint_input.stroke
	stroke.start(ed,Vector2(CENTER)+Vector2.ONE*.5,"白いマスク")
	stroke.finish(ed)
	check("高さが透明でもマスクに描くと地形が見える",ed.map.terrain[k]=="rock" and ed.map.heights==initial)
	s.groups.mask(ed,"適用")
	check("マスクの適用も地形だけのマスを保つ",ed.map.terrain[k]=="rock" and ed.map.heights==initial)
	s.compose(ed,s.area(l))
	var current:=OS.get_temp_dir().path_join("terrain-new-%d.work.json"%OS.get_process_id())
	check("高さが透明な地形を保存できる",ed._save(current))
	check("再度開いても新しい地形だけのマスが残る",ed._read_tab(current,false)>=0 and ed.map.terrain[k]=="rock" and ed.map.heights==initial)
	DirAccess.remove_absolute(current)
	await check_legacy()
	await check_group_terrain()

func check_legacy() -> void:
	await fresh_map()
	var s=ed.layer_stack
	s.add(ed)
	var l:Dictionary=s.layers[1]
	l.heights.fill(104)
	l.opacity=.8
	l.mask=PackedFloat32Array()
	l.mask.resize(l.heights.size())
	l.mask.fill(1)
	# 旧合成の各セルの係数は 0, .3125, .5, .375, .5, .4。
	var weights:=[0.,.390625,.625,.75,1.,1.]
	var masks:=[1.,1.,1.,.625,.625,.5]
	var heights:PackedInt32Array=ed.map.heights.duplicate()
	var ids:Array=ed.map.terrain.duplicate()
	for i in weights.size():
		l.terrain[i]="rock"
		l.influence[i]=weights[i]
		l.mask[i]=masks[i]
		heights[i]=roundi(lerpf(heights[i],104,weights[i]*.8*masks[i]))
		if i in [2,4]: ids[i]="rock"
	l.has_terrain=true
	var game:Dictionary=ed.map_for_save()
	var sources:=[s.export_layers(false),s.export_layers(true)]
	for compact in [false,true]:
		var archive:Dictionary=sources[int(compact)]
		archive.erase("terrain_version")
		game.editor_layers=preload("res://scripts/editor/work_archive.gd").pack(archive) if compact else archive
		var path:=OS.get_temp_dir().path_join("terrain-legacy-%d-%s.work.json"%[OS.get_process_id(),compact])
		ed.files.write_text(path,JSON.stringify(game))
		check("旧作業ファイルの全マスの高さ・地形が一致 (%s)"%compact,ed._read_tab(path,false)>=0 and ed.map.heights==heights and ed.map.terrain==ids)
		var upper:Dictionary=ed.layer_stack.layers[1]
		check("抑制されていた地形だけ取り除く (%s)"%compact,upper.terrain[0]=="" and upper.terrain[1]=="" and upper.terrain[3]=="" and upper.terrain[4]=="rock" and upper.terrain[5]=="rock")
		DirAccess.remove_absolute(path)

func check_group_terrain() -> void:
	await fresh_map()
	var s=ed.layer_stack
	s.groups.add_group(ed)
	var group:Dictionary=s.layers[1]
	group.opacity=.75
	s.add(ed)
	var l:Dictionary=s.layers[2]
	l.parent=group.group_id
	l.terrain[0]="rock"
	l.terrain[1]="rock"
	l.terrain[2]="rock"
	l.has_terrain=true
	l.influence[0]=0
	l.influence[1]=.625
	l.influence[2]=.75
	s.compose(ed,s.area(group))
	check("グループ内の地形だけの筆も重ねられる",ed.map.terrain.slice(0,3)==["rock","rock","rock"])
	s.add(ed)
	var hidden:Dictionary=s.layers.back()
	hidden.parent=group.group_id
	hidden.visible=false
	hidden.influence[0]=1
	hidden.terrain[0]="dirt"
	hidden.has_terrain=true
	var legacy:Dictionary=s.export_layers()
	legacy.erase("terrain_version")
	check("旧グループの高さの重みで見えていなかった地形が現れない",s.import_layers(ed,legacy) and ed.map.terrain.slice(0,3)==["grass","grass","rock"])
	check("旧グループの非表示の子には描いた地形が残る",s.layers.back().terrain[0]=="dirt")
