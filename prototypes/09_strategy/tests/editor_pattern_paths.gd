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
const Model:=preload("res://scripts/editor/path_model.gd")
const Pattern:=preload("res://scripts/editor/path_pattern.gd")
func peaks(line:Dictionary) -> int:
	var curve:=Model.curve(line)
	var points:=curve.get_baked_points()
	var total:=0
	var up:=false
	for i in range(1,points.size()):
		var rising:=points[i].y>points[i-1].y
		if up and not rising:total+=1
		up=rising
	return total

func _initialize() -> void:
	await launch()
	var line:Dictionary={"closed":false,"nodes":[Model.node(Vector2(.5,10.5)),Model.node(Vector2(30.5,10.5))],"pattern":{"base":1,"wave":1,"amplitude":2,"repeat":3}}
	check("回数3の山",peaks(line)==3)
	line.pattern.merge({"by_length":1,"period":10},true)
	check("30マスで距離10",peaks(line)==3)
	line.pattern.phase=90
	check("位相と振れ幅",is_equal_approx(Model.curve(line).sample_baked(0).y,12.5))
	line.pattern.envelope=1
	check("両端の振れ幅0",is_equal_approx(Model.curve(line).sample_baked(0).y,10.5))
	var noise:=FastNoiseLite.new()
	for row in [[2,.25,1.0],[3,.75,-1.0],[4,.25,-.5],[5,.5,-1.0]]:
		check("波形の位置%d"%row[0],is_equal_approx(Pattern.wave(row[0],row[1],noise),row[2]))
	line.pattern.wave=6
	check("ゆらぎ再現",Model.curve(line).get_baked_points()==Model.curve(line).get_baked_points())
	for kind in ["single","top","iso"]:
		await fresh_map()
		if kind!="single":ed.split_view.set_enabled(true);ed.split_view.activate_kind(kind)
		var p=ed.path_tool
		p.command("新規");p.line_index=0
		p.active().lines=[line.duplicate(true)]
		ed._height_ui.select_tool("path")
		await settle()
		var cell:=Vector2i(15,10)
		await tap(pixel(cell,kind))
		p.active().lines=[line.duplicate(true)];p.line_index=0
		p.set_pattern("wave",1)
		var file:=temp_dir.path_join("path.work.json")
		ed.files.write_text(file,ed.files.work_text());ed.open_tab(file)
		check(kind+"・保存して開く",p.active().lines[0].pattern.wave==1)
		p.line_index=0;p.freeze_pattern()
		check("通常のパスへ",not p.active().lines[0].has("pattern") and p.active().lines[0].nodes.size()>30)
		for id in ["brush","pencil","eraser"]:
			ed._height_ui.select_tool(id);ed.set_brush_diameter(3)
			ed._height_ui.set_paint_height(42 if id=="brush" else 70)
			var old:PackedInt32Array=ed.map.heights.duplicate()
			preload("res://scripts/editor/height_commands.gd").run(ed,"stroke_path")
			await settle()
			check(kind+"・"+id+"でなぞる",ed.map.heights!=old and ed.map.h_at(Vector2i.ZERO)==4)
		ed.split_view.set_enabled(false)
	await finish("波のパス")
