extends "res://tests/editor_paint_engine.gd"
const Paths:=preload("res://scripts/editor/path_model.gd")
const Carve:=preload("res://scripts/editor/path_carve.gd")

func _initialize() -> void:
	await settle()
	temp_dir=OS.get_temp_dir().path_join("editor-paths-%d"%OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(temp_dir)
	await start_editor()
	await fresh_map()
	var p=ed.path_tool
	p.command("新規")
	var line:Dictionary={"closed":false,"nodes":[Paths.node(Vector2(3.5,8.5)),Paths.node(Vector2(20.5,8.5))]}
	line.nodes[0][5]=-3
	var original:=Paths.curve(line).get_baked_length()
	Paths.split(line,Vector2(10.5,7))
	check("曲線上に点を追加しても形を維持",line.nodes.size()==3 and absf(original-Paths.curve(line).get_baked_length())<0.1)
	line.nodes.remove_at(1)
	line.nodes[0]=Paths.node(Vector2(3.5,8.5))
	line.nodes[1]=Paths.node(Vector2(20.5,8.5))
	line.nodes.append(Paths.node(Vector2(10.5,17.5)))
	line.closed=true
	p.active().lines=[line]
	p.command("選択範囲に")
	check("閉じたパスを選択へ",ed.selection_mask.value(Vector2i(10,10))==1 and ed.selection_mask.value(Vector2i.ZERO)==0)
	p.command("選択範囲をパスに")
	check("輪郭・保存",not p.active().lines.is_empty() and JSON.parse_string(ed.files.work_text()).editor_paths.size()==2)
	ed.selection_mask.clear()
	line.closed=false
	line.nodes.resize(2)
	p.active().lines=[line]
	ed.map.heights.fill(64)
	ed.map.heights[8*32+20]=40
	Carve.show_for(ed)
	var d=ed.get_children().filter(func(n): return n is Carve).back()
	d.opts.depth=-8
	for i in 4:
		d.preset(i)
		d.refresh()
		check("断面の中心と縁 %d"%i,is_equal_approx(d.chart.curve.sample(0),1) and is_equal_approx(d.chart.curve.sample(1),0) and d.result.heights[8*32+3]==56)
	d.opts.mode=1
	d.opts.paint=true
	d.opts.terrain=d.terrain_ids.find("grass")
	d.opts.terrain_width=2
	d.refresh()
	check("両端を結び中心に地形",d.result.heights[8*32+20]==32 and d.result.terrain[8*32+8]=="grass" and d.result.terrain[10*32+8]=="")
	d.opts.mode=2
	d.refresh()
	var descending:=true
	for x in range(4,21):
		var delta:float=d.result.heights[8*32+x]-d.result.heights[8*32+x-1]
		descending=descending and delta<=0 and delta>=-6
	check("下流へ上がらず登れる差以内",descending and d.result.heights[8*32+3]>d.result.heights[8*32+20])
	d.finish(true)
	check("新しいレイヤーに確定",ed.layer_stack.layers.size()==2)
	ed.queue_free()
	await settle()
	DirAccess.remove_absolute(temp_dir)
	print("パスの試験：成功 %d、失敗 %d"%[ok,ng])
	quit(int(ng>0))
