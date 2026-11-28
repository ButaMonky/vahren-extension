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

func press(code:Key,shift:=false,alt:=false,down:=true) -> void:
	var e:=InputEventKey.new();e.keycode=code;e.shift_pressed=shift;e.alt_pressed=alt;e.pressed=down;root.push_input(e,true)

func enter(panel,key:String,value:String) -> void:
	var f:LineEdit=panel.fields[key]
	f.grab_focus();f.select_all()
	for c in value:
		var e:=InputEventKey.new();e.unicode=c.unicode_at(0);e.pressed=true
		f.get_viewport().push_input(e,true)
	await process_frame;await process_frame;f.release_focus()

func snap_grid_pixels(rect:Rect2) -> PackedByteArray:
	await settle();await RenderingServer.frame_post_draw
	return root.get_texture().get_image().get_region(Rect2i(rect)).get_data()

func _initialize() -> void:
	await launch();ed.set_mode("height")
	var q=ed.precision
	for spec in [["center",Vector2(7.43,6.48),Vector2(7.5,6.5)],["corner",Vector2(6.09,3.91),Vector2(6,4)],["guides",Vector2(9.12,2.7),Vector2(9,2.7)],["align",Vector2(8.12,4.2),Vector2(8,4.2)]]:
		q.options[spec[0]]=true
		check(spec[0]+"への吸着",q.snap(spec[1],Vector2.ZERO,[Vector2(8,11)],[[0,9]],.25,false).is_equal_approx(spec[2]))
		check(spec[0]+"を一時解除",q.snap(spec[1],Vector2.ZERO,[Vector2(8,11)],[[0,9]],.25,true)==spec[1])
		q.options[spec[0]]=false
	q.options.angle=true
	check("15度",absf(rad_to_deg(q.snap(Vector2.from_angle(deg_to_rad(21))*4,Vector2.ZERO,[],[],.1,false).angle())-15)<.001)
	q.options.angle=false;q.options.height=true;q.options.step=1
	check("整数高度",q.snap_height(12.6)==13)
	q.options.step=4;check("4刻みと解除",q.snap_height(14.1)==16 and q.snap_height(14.1,true)==14.1);q.options.height=false
	for kind in ["single","top","iso"]:await map_points(kind)
	await curve_fields()
	await other_targets()
	await finish("精密操作")

func map_points(kind:String) -> void:
	await fresh_map()
	if kind=="single":ed.set_view_mode("iso")
	else:ed.split_view.set_enabled(true);ed.split_view.activate_kind(kind)
	ed.look_at_cell(Vector2(15.5,12.5))
	ed._height_ui.select_tool("path");var path=ed.path_tool
	path.command("新規");path.line_index=0
	path.active().lines=[{"closed":false,"nodes":[Model.node(Vector2(12.5,10.5)),Model.node(Vector2(16.5,12.5)),Model.node(Vector2(18.5,14.5))]}]
	path.tool_mode=1
	await settle();await tap(pixel(Vector2i(16,12),kind))
	var q=ed.precision;var fields=q.panel
	q.refresh();await enter(fields,"x","16.25");await enter(fields,"y","13.5");await enter(fields,"h","〔80〕")
	check(kind+" パスの数値",Model.point(path.current_line().nodes[1]).is_equal_approx(Vector2(16.25,13.5)) and is_equal_approx(q.height_at(Vector2(16.25,13.5),1),80))
	press(KEY_RIGHT);press(KEY_DOWN,true);press(KEY_LEFT,false,true)
	check(kind+" 1・10・0.1マス",Model.point(path.current_line().nodes[1]).is_equal_approx(Vector2(17.15,23.5)))
	press(KEY_PAGEUP,true);press(KEY_PAGEDOWN)
	check(kind+" 高さ10と1",is_equal_approx(q.height_at(Vector2.ZERO,1),89))
	press(KEY_TAB);check(kind+" Tab",path.held==2)
	press(KEY_TAB,true);check(kind+" 逆順",path.held==1)
	fields.table_button.button_pressed=true;q.refresh()
	var row=fields.table.get_root().get_child(1)
	await edit_tree_cell(fields.table,row,2,"12.5")
	q.edit("x",16.5);q.refresh();row=fields.table.get_root().get_child(1)
	check(kind+" 点の表と形の往復",Model.point(path.current_line().nodes[1])==Vector2(16.5,12.5) and row.get_text(1).to_float()==16.5)
	fields.table_button.button_pressed=false
	await enter(fields,"length","2");await enter(fields,"angle","90")
	var n:Array=path.current_line().nodes[1]
	check(kind+" 取っ手の長さ・角度",Vector2(n[4],n[5]).distance_to(Vector2(0,2))<.001)
	var start:=pixel(Vector2i(16,12),kind);var end:=pixel(Vector2i(20,12),kind)
	await motion(start,root.get_mouse_position());mouse(start,true)
	press(KEY_F7);drag_event(start,end);mouse(end,false);press(KEY_F7,false,false,false);await settle()
	check(kind+" 低速で0.4マス",absf(Model.point(n).x-16.9)<.07)
	ed._height_ui.select_tool("scale");var tr=ed.transform_tools;tr.begin(ed);q.pick(1);q.refresh()
	await enter(q.panel,"x","25.5");await enter(q.panel,"y","2.5")
	check(kind+" 変形の取っ手",tr.quad[1]==Vector2(25.5,2.5))
	tr.cancel(ed)
	if kind!="top":
		ed._height_ui.select_tool("path");ed.view.set_grid(true)
		var rect:Rect2=ed.split_view.area(kind) if ed.split_view.enabled else ed._map_space.get_global_rect()
		rect=rect.grow(-55)
		q.options.ground=false;q.options.plane=false
		var before:=await snap_grid_pixels(rect)
		q.options.ground=true
		var ground:=await snap_grid_pixels(rect)
		q.options.plane=true;q.options.plane_height=10
		var both:=await snap_grid_pixels(rect)
		q.options.ground=false
		var plane:=await snap_grid_pixels(rect)
		check(kind+" 地面・水平面・両方のマス目",before!=ground and ground!=both and both!=plane and before!=plane)
		var c:=Vector2(16.5,12.5);var pos:Vector2
		if kind=="iso":
			var pane=ed.split_view.pane(kind);pos=pane.global_position+pane.project(c,10)
		else:pos=ed.get_canvas_transform()*ed.to_screen(c.x,c.y,10)
		q.options.center=true
		check(kind+" 高さの面の中心へ吸着",q.snap(q.coordinates(pos,true),c,[],[],.2,false).distance_to(c)<.001)
		pos=ed.screen_at_ground(c)
		check(kind+" 地面の中心へ吸着",q.snap(q.coordinates(pos,false),c,[],[],.2,false).distance_to(c)<.001)
		q.options.center=false;q.options.plane=false;q.options.ground=true;ed.view.set_grid(false)
	ed.split_view.set_enabled(false)

func curve_fields() -> void:
	ed.set_bottom_panel(ed._section);ed._section._choose_mode("row");ed._section.open_profile();await settle()
	var d=ed._section.get_child(-1);var chart=d.find_child("SectionBezier",true,false)
	chart.curve.configure(PackedVector2Array([Vector2.ZERO,Vector2(.5,.5),Vector2.ONE]),PackedByteArray([1,1,1]));chart.selected=1
	var f=chart.precision.fields;f.show();chart.precision.refresh()
	await enter(f,"x","10.5");await enter(f,"h","〔120〕")
	check("断面の数値の入力",is_equal_approx(chart.curve.nodes[1].x*chart.curve.span_cells,10.5) and is_equal_approx(chart.curve.nodes[1].y*255.,120.))
	f.table_button.button_pressed=true;chart.precision.refresh()
	f.row_changed.emit(1,"x",11.25);chart.precision.refresh()
	check("曲線・表が同じ値",is_equal_approx(chart.curve.nodes[1].x*chart.curve.span_cells,11.25) and f.table.get_root().get_child(1).get_text(1).to_float()==11.25)
	d.canceled.emit();await settle()

func other_targets() -> void:
	await fresh_map();ed.set_mode("height");ed.set_view_mode("top")
	var q=ed.precision
	ed._height_ui.select_tool("gradient")
	q.gradient_points=PackedVector2Array([Vector2(4.5,5.5),Vector2(10.5,5.5)]);q.pick(1)
	await enter(q.panel,"x","12.5");q.edit("h_absolute",80)
	check("グラデーション終点の座標・高さ",q.gradient_points[1]==Vector2(12.5,5.5) and ed._height_ui.background_height==80)
	ed._height_ui.select_tool("move");ed.guides.edit([[0,7.]]);q.pick(0);await enter(q.panel,"x","9.25")
	check("ガイドの数値",ed.guides.items()[0][1]==9.25)
	ed._height_ui.select_tool("rect");ed.selection_ui.rect=Rect2i(3,3,4,4);q.pick(4);await enter(q.panel,"x","9")
	check("選択枠の端",ed.selection_ui.rect.end.x==9 and ed.selection_mask.active)
	ed.set_bottom_panel(ed._section);ed._section._choose_mode("line")
	ed._section.line_a=Vector2i(2,3);ed._section.line_b=Vector2i(10,10)
	q.target="section";q.pick(1);await enter(q.panel,"y","12")
	check("断面線の端",ed._section.line_b==Vector2i(10,12))
	ed.set_bottom_panel(null);ed._height_ui.select_tool("path")
	ed.look_at_cell(Vector2(14.5,12.5));var p=ed.path_tool;p.command("新規");p.line_index=0
	p.active().lines=[{"closed":false,"nodes":[Model.node(Vector2(11.5,12.5)),Model.node(Vector2(14.5,12.5))]}]
	q.options.center=true
	await settle()
	var from:Vector2=ed.screen_at_ground(Vector2(14.5,12.5));var to:Vector2=ed.screen_at_ground(Vector2(16.6,12.6))
	await motion(from,root.get_mouse_position());mouse(from,true);await settle()
	var e:=InputEventMouseMotion.new();e.position=to;e.relative=to-from;e.ctrl_pressed=true;e.button_mask=MOUSE_BUTTON_MASK_LEFT;root.push_input(e,true)
	var unsnapped:=Model.point(p.current_line().nodes[1])
	e=e.duplicate();e.ctrl_pressed=false;e.relative=Vector2.ZERO;root.push_input(e,true);mouse(to,false)
	check("ドラッグ途中のCtrlで吸着解除・離すと復帰",unsnapped.distance_to(Vector2(16.6,12.6))<.035 and Model.point(p.current_line().nodes[1]).distance_to(Vector2(16.5,12.5))<.01)
	q.options.center=false

func edit_tree_cell(tree:Tree,item:TreeItem,col:int,value:String) -> void:
	tree.set_selected(item,col);tree.grab_focus();tree.edit_selected(true);await settle()
	var line:LineEdit=find_edit(tree)
	if line==null:
		check("点の表の数値欄を開く",false);return
	line.grab_focus();line.select_all()
	for c in value:
		var e:=InputEventKey.new();e.unicode=c.unicode_at(0);e.pressed=true;line.get_viewport().push_input(e,true)
	var enter_key:=InputEventKey.new();enter_key.keycode=KEY_ENTER;enter_key.pressed=true
	line.get_viewport().push_input(enter_key,true);await settle()
	tree.release_focus()

func find_edit(node:Node) -> LineEdit:
	if node is LineEdit and node.is_visible_in_tree():return node
	for child in node.get_children(true):
		var edit:=find_edit(child)
		if edit!=null:return edit
	return null
