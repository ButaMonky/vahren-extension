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

func verify_path(kind:String) -> void:
	await fresh_map()
	ed.set_mode("height");ed._height_ui.select_tool("path")
	if kind=="single":ed.set_view_mode("top")
	else:ed.split_view.set_enabled(true);ed.split_view.activate_kind(kind)
	var s=ed._section
	var p=ed.path_tool;p.command("新規")
	var a:=Vector2i(9,11);var b:=Vector2i(14,11);var c:=Vector2i(19,11)
	p.active().lines=[{"closed":false,"nodes":[Model.node(Vector2(a)+Vector2.ONE*.5),Model.node(Vector2(b)+Vector2.ONE*.5),Model.node(Vector2(c)+Vector2.ONE*.5)]}]
	p.line_index=0;p.tool_mode=1
	ed.set_bottom_panel(s);s._choose_mode("path");ed.look_at_cell(Vector2(b)+Vector2.ONE*.5);await settle()
	var before:Array=s.cells()
	s._bands(before)
	var dest:=b+Vector2i(0,3)
	var start:=pixel(b,kind);var end:=pixel(dest,kind)
	await motion(start,root.get_mouse_position());mouse(start,true);await settle();drag_event(start,end);mouse(end,false);await settle()
	var after:Array=s.cells()
	var covered:Dictionary=s._bands(after)
	var missing:=0
	for cell in after:
		if not covered.has(cell):missing+=1
	print(kind," 中間点を移動・両端不変 ",before.front()==after.front() and before.back()==after.back()," 新経路の未登録マス ",missing)
	check(kind+"・断面の帯が移動後の全マスを含む",before!=after and missing==0)
	ed.set_bottom_panel(null);ed.split_view.set_enabled(false)
func _initialize() -> void:
	await launch()
	for kind in ["single","top","iso"]:await verify_path(kind)
	await verify_bezier()
	await finish("断面のベジェとくり返し")

func chart_mouse(d,chart,pos:Vector2,down:bool) -> void:
	var e:=InputEventMouseButton.new();e.position=chart.canvas.global_position+chart._pos(pos);e.button_index=MOUSE_BUTTON_LEFT;e.pressed=down
	d.push_input(e,true)

func verify_bezier() -> void:
	await fresh_map()
	var s=ed._section;ed.set_bottom_panel(s);s._choose_mode("row")
	s.open_profile();await settle()
	var d=s.get_child(-1);var chart=d.find_child("SectionBezier",true,false)
	chart_mouse(d,chart,Vector2(.5,.5),true);chart_mouse(d,chart,Vector2(.5,.5),false)
	check("断面に点を追加",chart.curve.nodes.size()==3)
	var grip:Vector2=chart.curve.control(1,1)
	chart_mouse(d,chart,grip,true)
	var motion_event:=InputEventMouseMotion.new();motion_event.position=chart.canvas.global_position+chart._pos(Vector2(.64,.9));motion_event.button_mask=MOUSE_BUTTON_MASK_LEFT
	d.push_input(motion_event,true);chart_mouse(d,chart,Vector2(.64,.9),false)
	check("取っ手を上へ動かす",chart.curve.control(1,1).y>.8)
	var path:Array=s.cells()
	var expected:=roundi(chart.curve.sample(18./(path.size()-1))*255)
	d.confirmed.emit();await settle()
	check("取っ手を含む曲線の高さが地図に入る",ed.map.h_at(path[18])==expected and expected>90)
	var shape=preload("res://scripts/editor/repeat_curve.gd").new()
	shape.configure(PackedVector2Array([Vector2(0,.1),Vector2(1,.3)]),PackedByteArray([0,0]))
	shape.cycles=3
	check("単純3回・各区間の中央",is_equal_approx(shape.sample(1./6),.2) and is_equal_approx(shape.sample(.5),.2) and is_equal_approx(shape.sample(1),.3))
	check("単純・次の始点へ戻る",is_equal_approx(shape.sample(1./3),.1))
	shape.accumulate=true
	check("終点から積む",is_equal_approx(shape.sample(1./3),.3) and is_equal_approx(shape.sample(1),.7))
	shape.mirror=true
	check("鏡映しで境目が連続",is_equal_approx(shape.sample(1./3),.3) and is_equal_approx(shape.sample(2./3),.1) and absf(shape.sample(1./3-.00001)-shape.sample(1./3+.00001))<.0001)
	shape.cycles=1;shape.length_cells=4;shape.span_cells=12
	check("長さ4マスで3周期",is_equal_approx(shape.sample(4./12),.3) and is_equal_approx(shape.sample(8./12),.1))
	var line:Dictionary={"closed":false,"nodes":[Model.node(Vector2(1,1)),Model.node(Vector2(13,1))],"absolute_height":shape.to_dict()}
	var profile=Model.profile(line,func(_p):return 0,false)
	check("縦断にも長さと鏡映しが反映",absf(profile.sample(1./3)*255-76.5)<.01)
	shape.expand_repeats()
	check("広げた後は一回分の普通の曲線",shape.cycles==1 and shape.length_cells==0 and is_equal_approx(shape.sample(.5),.2))
