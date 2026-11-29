extends "res://tests/editor_paint_engine.gd"

func _initialize() -> void:
	await settle()
	temp_dir=OS.get_temp_dir().path_join("editor-layer-mask-%d"%OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(temp_dir)
	await start_editor()
	await fresh_map()
	var s=ed.layer_stack
	var g=s.groups
	var c:=Vector2i(4,4)
	var i:int=ed.map.idx(c)
	var rect:=Rect2i(0,0,32,24)
	s.add(ed)
	var l: Dictionary=s.layers[1]
	l.heights.fill(100)
	l.influence.fill(0.75)
	ed.selection_mask.set_value(c,0.5)
	for kind in 4:
		g.mask(ed,"追加",kind)
		check("マスクの初期値 %d"%kind,is_equal_approx(l.mask[i],[1,0,0.5,0.75][kind]))
		g.mask(ed,"削除")
	g.mask(ed,"追加",1)
	check("黒は下の地面",ed.map.heights[i]==4)
	g.mask(ed,"無効化")
	check("無効化で高さが戻る",ed.map.heights[i]==76)
	g.mask(ed,"無効化")
	g.editing=l
	g.foreground=255
	ed.selection_mask.clear()
	ed._height_ui.select_tool("brush")
	ed._set_brush(0)
	var stroke=ed.paint_input.stroke
	stroke.start(ed,Vector2(c)+Vector2.ONE*0.5,"マスクの筆")
	stroke.finish(ed)
	check("白い筆で効き目だけ変わる",l.mask[i]>0 and l.heights[i]==100)
	g.mask(ed,"選択範囲に")
	check("選択範囲に戻す",is_equal_approx(ed.selection_mask.value(c),l.mask[i]))
	var weight: float=l.influence[i]*l.mask[i]
	g.mask(ed,"適用")
	check("適用後の影響度",not l.has("mask") and is_equal_approx(l.influence[i],weight))
	ed.undo()
	check("適用を戻す",l.has("mask"))
	g.mask(ed,"削除")
	l.influence.fill(1)
	g.add_group(ed)
	g.enter(ed,1,2)
	s.select(ed,2)
	var group:Dictionary=s.layers[2]
	s.set_property(ed,2,"mode","add")
	s.set_property(ed,2,"opacity",0.5)
	check("グループ内部の後に加算と不透明度",ed.map.heights[i]==22)
	s.set_property(ed,2,"offset",Vector2i(2,1))
	check("子も移動",l.offset==Vector2i(2,1))
	g.duplicate_group(ed,group)
	check("子を含めて複製",s.layers.size()==5 and g.family(s.layers,s.layers[s.selected]).size()==2)
	g.change(ed,s.layers[s.selected],"tag",2,"カラータグ")
	var saved:Dictionary=s.export_layers()
	check("作業ファイルの往復",s.import_layers(ed,JSON.parse_string(JSON.stringify(saved))) and s.export_layers()==saved)
	# マスクを持つグループを作業ファイルに保存し、別のタブで読み直す。
	g.mask(ed,"追加",1)
	var masked:Dictionary=s.layers[s.selected]
	masked.mask[0]=0.25
	masked.mask[2]=1.0
	s.compose(ed,rect)
	var expected_layers:Dictionary=s.export_layers()
	var expected_heights:PackedInt32Array=ed.map.heights.duplicate()
	var expected_terrain:Array=ed.map.terrain.duplicate()
	var file:=temp_dir.path_join("group-mask.work.json")
	var original_tab:int=ed.doc_i
	var written:bool=ed.files.write_text(file,ed.files.work_text())
	var read_tab:int=ed.open_tab(file) if written else -1
	check("実ファイルを別タブで読み、マスク・タグ・階層を保持",read_tab>=0 and read_tab!=original_tab and ed.layer_stack.export_layers()==expected_layers)
	check("読み直した階層からすべての高さ・地形を再現",read_tab>=0 and ed.map.heights==expected_heights and ed.map.terrain==expected_terrain)
	ed.queue_free()
	await settle()
	for filename in DirAccess.get_files_at(temp_dir):DirAccess.remove_absolute(temp_dir.path_join(filename))
	DirAccess.remove_absolute(temp_dir)
	print("レイヤーマスクとグループの試験：成功 %d、失敗 %d"%[ok,ng])
	quit(int(ng>0))
