extends RefCounted
const Model:=preload("path_model.gd")
var ed
var next_pattern:Dictionary={}
var panel:=VBoxContainer.new()
var rows:=ItemList.new()
var name_box:=LineEdit.new()
var selected:=0
var line_index:=0
var tool_mode:=0
var drag:=""
var held:=-1
var axis_handle:=4
var last:=Vector2.ZERO
var before: Array=[]

func paths() -> Array:
	return ed.docs[ed.doc_i].paths if ed.doc_i>=0 else []

func active() -> Dictionary:
	if paths().is_empty(): return {}
	selected=clampi(selected,0,paths().size()-1)
	return paths()[selected]

func setup(editor,parent) -> void:
	ed=editor
	panel.name="パス"
	parent.add_child(panel)
	rows.size_flags_vertical=Control.SIZE_EXPAND_FILL
	panel.add_child(rows)
	panel.add_child(name_box)
	name_box.placeholder_text="パスの名前"
	name_box.text_submitted.connect(func(v): if not active().is_empty(): var old:=paths().duplicate(true); active().name=v; finish(old))
	rows.item_selected.connect(func(i): selected=i; line_index=0; refresh())
	var row:=HFlowContainer.new()
	panel.add_child(row)
	for label in ["新規","複製","削除","表示","選択範囲に"]: row.add_child(ed._button(label,command.bind(label)))
	panel.visibility_changed.connect(refresh)
	refresh()

func refresh() -> void:
	if not ed: return
	rows.clear()
	for path in paths():
		var image:=Image.create_empty(24,24,false,Image.FORMAT_RGBA8)
		for line in path.lines:
			var pts:=Model.curve(line).get_baked_points()
			for p in pts:
				image.set_pixel(clampi(int(24*p.x/ed.map.width),0,23),clampi(int(24*p.y/ed.map.height),0,23),Color.WHITE)
		rows.add_item(("● " if path.visible else "○ ")+path.name,ImageTexture.create_from_image(image))
	if not active().is_empty(): rows.select(selected); name_box.text=active().name
	else: name_box.text=""
	if is_instance_valid(ed._overlay): ed._overlay.queue_redraw()

func restore(ref: WeakRef,data: Array) -> void:
	var doc=ref.get_ref()
	if doc: doc.paths=data.duplicate(true)
	refresh()

func finish(old: Array) -> void:
	if selected>=0 and selected<old.size() and selected<paths().size():
		var previous:Array=old[selected].get("lines",[])
		var lines:Array=paths()[selected].get("lines",[])
		if line_index>=0 and line_index<previous.size() and line_index<lines.size():
			Model.remap_profile(previous[line_index],lines[line_index])
	refresh()
	if old==paths(): return
	var ref:=weakref(ed.docs[ed.doc_i]) as WeakRef
	ed.push_custom("パス",restore.bind(ref,old),restore.bind(ref,paths().duplicate(true)))

func command(action: String) -> void:
	if ed.doc_i<0: return
	var old:=paths().duplicate(true)
	var path:=active()
	if action=="新規" or action=="選択範囲をパスに":
		paths().append({"name":"パス %d"%(paths().size()+1),"visible":true,"lines":Model.from_selection(ed.selection_mask) if action=="選択範囲をパスに" else []})
		selected=paths().size()-1
		line_index=0
	elif not path.is_empty():
		match action:
			"複製":
				var copy:=path.duplicate(true)
				copy.name+=" のコピー"
				paths().append(copy)
				selected=paths().size()-1
			"削除": paths().remove_at(selected)
			"表示": path.visible=not path.visible
			"選択範囲に": ed.apply_selection(Model.selection(path,Vector2i(ed.map.width,ed.map.height)),"パスを選択範囲に")
	finish(old)

func edit_node_height(value:int,relative:bool) -> void:
	if active().is_empty() or line_index<0 or line_index>=active().lines.size():return
	var line:Dictionary=active().lines[line_index]
	if held<0 or held>=line.nodes.size():return
	var old:=paths().duplicate(true)
	var shape=Model.profile(line,func(p):return ed.map.h_at(Vector2i(p.floor())),relative)
	Model.profile_point(shape,Model.station(line,held),(value+255.0)/510 if relative else value/255.0)
	line["relative_height" if relative else "absolute_height"]=shape.to_dict()
	finish(old)

func current_line() -> Dictionary:
	if active().is_empty() or active().lines.is_empty():return {"pattern":next_pattern}
	return active().lines[clampi(line_index,0,active().lines.size()-1)]

func set_pattern(key:String,value) -> void:
	var old:=paths().duplicate(true)
	var line:=current_line()
	var config:Dictionary=line.get("pattern",{}).duplicate()
	config[key]=value
	next_pattern=config.duplicate(true);line.pattern=config
	finish(old)

func freeze_pattern() -> void:
	var line:=current_line()
	if not line.has("nodes") or not line.has("pattern"):return
	var old:=paths().duplicate(true)
	var points:=Model.curve(line).get_baked_points()
	line.nodes=[]
	for point in points:line.nodes.append(Model.node(point))
	line.erase("pattern");next_pattern={}
	finish(old)

func stroke_path() -> void:
	var id:String=ed._height_ui.selected_id
	if id not in ["brush","pencil","ink","airbrush","eraser"] and id not in ed.more_paint.IDS:
		ed._message("パスをなぞる描画道具を選んでください");return
	for line in active().get("lines",[]):
		var points:=Model.curve(line).get_baked_points()
		if points.is_empty():continue
		var tip=ed.paint_input.stroke
		var extra=ed.paint_input.extra
		if id in ed.more_paint.IDS:
			ed.more_paint.start(ed,Vector2i(points[0].floor()),id,false)
			if not ed.more_paint.dragging:continue
			for point in points:ed.more_paint.motion(ed,point,id,false)
			ed.more_paint.finish(ed,id)
		elif id=="airbrush":
			if not extra.press(ed,id,Vector2i(points[0].floor()),points[0],false):continue
			for point in points:
				extra.move(ed,Vector2i(point.floor()),point,false);extra.advance(ed,1.0/extra.MAX_SPRAYS_PER_SECOND)
			extra.release(ed)
		elif tip.start(ed,points[0],"パスをなぞる"):
			for point in points:tip.move(ed,point,false)
			tip.finish(ed)

func controls(box: Container) -> void:
	preload("path_pattern.gd").controls(self,box)
	var point_mode:=OptionButton.new()
	point_mode.add_item("点の絶対高度");point_mode.add_item("点の相対高度")
	box.add_child(point_mode)
	var point_height:=preload("number_slider.gd").new()
	point_height.name="PathNodeHeight";point_height.min_value=-255;point_height.max_value=255
	box.add_child(point_height)
	var enter:=Button.new()
	enter.text="選んだ点に高さを設定"
	box.add_child(enter)
	enter.pressed.connect(func():edit_node_height(int(point_height.value),point_mode.selected==1))
	var mode:=OptionButton.new()
	for label in ["作る","直す（Ctrl）","動かす（Alt）"]: mode.add_item(label)
	mode.select(tool_mode)
	mode.item_selected.connect(func(i): tool_mode=i)
	box.add_child(mode)
	box.add_child(ed.make_note("点を置いて引くと曲線。Ctrl＋始点で閉じ、Enterで確定。"))

func pointer(event: InputEvent) -> bool:
	if event is InputEventKey:
		if event.pressed and event.keycode in [KEY_ENTER,KEY_KP_ENTER]:
			line_index=-1
			return true
		return false
	if not event is InputEventMouse: return false
	var world:Vector2=ed.get_canvas_transform().affine_inverse()*event.position
	var cell:Vector2i=ed.ground_cell_at(world)
	var p:Vector2=preload("free_selection.gd")._ground_point(ed,event.position,cell) if ed.map.in_bounds(cell) else ed.to_map(world)
	if event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT:
		if not event.pressed:
			if drag!="": finish(before)
			drag=""
			return true
		before=paths().duplicate(true)
		if active().is_empty():
			paths().append({"name":"パス 1","visible":true,"lines":[]})
			selected=0
		var path:=active()
		if path.lines.is_empty() or line_index<0:
			path.lines.append({"closed":false,"nodes":[],"pattern":next_pattern.duplicate(true)})
			line_index=path.lines.size()-1
		line_index=clampi(line_index,0,path.lines.size()-1)
		var line:Dictionary=path.lines[line_index]
		var cursor=ed.tool_cursor
		var hit:Vector2i=cursor.path_hit(line,event.position,ed.screen_at_ground,tool_mode==1 or event.ctrl_pressed)
		held=hit.x;axis_handle=hit.y
		if held>=0:ed.precision.edit_side=axis_handle
		last=p
		if event.alt_pressed or tool_mode==2: drag="path"
		elif event.ctrl_pressed and event.shift_pressed and held>=0: line.nodes.remove_at(held); finish(before)
		elif event.ctrl_pressed and held==0 and line.nodes.size()>=3: line.closed=true; finish(before)
		elif held>=0: drag="node" if axis_handle==0 else "handle"
		elif event.ctrl_pressed or tool_mode==1 or cursor.on_line(line,event.position,ed.screen_at_ground): Model.split(line,p); finish(before)
		else:
			if event.shift_pressed and not line.nodes.is_empty():
				path.lines.append({"closed":false,"nodes":[],"pattern":next_pattern.duplicate(true)}); line_index=path.lines.size()-1; line=path.lines[line_index]
			line.nodes.append(Model.node(p))
			held=line.nodes.size()-1; axis_handle=4; drag="new"
		ed._overlay.queue_redraw()
		return true
	if event is InputEventMouseMotion and drag!="":
		var path:=active()
		var line:Dictionary=path.lines[line_index]
		if drag=="path":
			for sub in path.lines:
				for n in sub.nodes: n[0]+=p.x-last.x; n[1]+=p.y-last.y
		else:
			var n:Array=line.nodes[held]
			if drag=="node": n[0]=p.x; n[1]=p.y
			else:
				var delta:=p-Model.point(n)
				n[axis_handle]=delta.x; n[axis_handle+1]=delta.y
				if event.shift_pressed or drag=="new":
					var other:=6-axis_handle
					n[other]=-delta.x; n[other+1]=-delta.y
		last=p
		ed._overlay.queue_redraw()
		return true
	return false

func draw(node: Node2D, projection=null) -> void:
	var canvas=ed if projection==null else projection
	if not ed: return
	for path in paths():
		if not path.visible: continue
		for line in path.lines:
			var pts:=PackedVector2Array()
			for p in Model.curve(line).get_baked_points(): pts.append(canvas._g(p.x,p.y))
			if pts.size()>1: node.draw_polyline(pts,Color("#60d2e3"),1.5/canvas.camera.zoom.x,true)
			if ed._height_ui.selected_id=="path" and path==active():
				for n in line.nodes:
					var p:=Model.point(n)
					var center:Vector2=canvas._g(p.x,p.y)
					node.draw_circle(center,3/canvas.camera.zoom.x,Color.WHITE)
					for k in [2,4]:
						var end:Vector2=canvas._g(p.x+n[k],p.y+n[k+1])
						node.draw_line(center,end,Color.LIGHT_BLUE,1)
						node.draw_circle(end,2/canvas.camera.zoom.x,Color.LIGHT_BLUE)
