extends RefCounted
var pending: Dictionary={}
var painting:=false
var last:=Vector2i.ZERO
var erase:=false

func set_selected(ed,value: bool) -> void:
	if not ed.selection_mask.active: return
	pending.clear()
	for i in ed.selection_mask.values.size():
		if ed.selection_mask.values[i]>=0.5: pending[Vector2i(i%ed.map.width,i/ed.map.width)]=value
	apply(ed)

func stroke(ed,c: Vector2i) -> void:
	var steps:=maxi(1,maxi(absi(c.x-last.x),absi(c.y-last.y)))
	var radius:int=ed.brush
	for k in range(1,steps+1):
		var center:=Vector2i(Vector2(last).lerp(Vector2(c),float(k)/steps).round())
		for y in range(-radius,radius+1):
			for x in range(-radius,radius+1):
				if x*x+y*y>radius*radius: continue
				var p:=center+Vector2i(x,y)
				if ed.map.in_bounds(p) or (ed.expand_void and not erase): pending[p]=not erase
	last=c
	ed._overlay.queue_redraw()

func pointer(ed,event: InputEvent) -> bool:
	var world: Vector2=ed.get_canvas_transform().affine_inverse()*event.position
	var cell: Vector2i=ed.ground_cell_at(world)
	if not ed.map.in_bounds(cell): cell=Vector2i(ed.to_map(world).floor())
	if event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT:
		if event.pressed:
			pending.clear()
			painting=true
			erase=event.ctrl_pressed
			last=cell
			stroke(ed,cell)
		elif painting:
			stroke(ed,cell)
			painting=false
			apply(ed)
		return true
	if painting and event is InputEventMouseMotion:
		stroke(ed,cell)
		return true
	return false

func apply(ed) -> void:
	if pending.is_empty(): return
	var size:=Vector2i(ed.map.width,ed.map.height)
	var bounds:=Rect2i(Vector2i.ZERO,size)
	for p: Vector2i in pending:
		if pending[p]: bounds=bounds.merge(Rect2i(p,Vector2i.ONE))
	var delta:=-bounds.position
	var d: Dictionary=ed.map.to_dict() if bounds.size==size else preload("resize_map.gd").model(ed.map,bounds.size,delta,"grass",ed.map.sea,false,true,[0,0,0,0,0])
	var fp:=preload("../map_footprint.gd")
	var cells:=fp.decode(d.get("void",[]),bounds.get_area())
	if cells.is_empty(): cells.resize(bounds.get_area())
	for p: Vector2i in pending:
		if bounds.has_point(p):
			var at:=p+delta
			cells[at.y*bounds.size.x+at.x]=int(not pending[p])
	fp.set_ranges(d,cells)
	pending.clear()
	var selected:=String(ed._height_ui.selected_id)
	preload("resize_map.gd").apply(ed,d,delta)
	if selected=="footprint": ed._height_ui.select_tool(selected)

func draw(ed,node: Node2D) -> void:
	for p: Vector2i in pending:
		var points:=PackedVector2Array()
		for offset in [Vector2i.ZERO,Vector2i.RIGHT,Vector2i.ONE,Vector2i.DOWN]:
			points.append(ed._g(p.x+offset.x,p.y+offset.y))
		node.draw_polyline(points,Color.SALMON if erase else Color.SKY_BLUE,1)
	if not ed.show_void or ed.view_mode=="top" or ed.overview.visible or ed.map.void_cells.is_empty(): return
	var r: Rect2i=ed.display._bounds(ed)
	for y in range(r.position.y,r.end.y):
		for x in range(r.position.x,r.end.x):
			if not ed.map.is_void(Vector2i(x,y)): continue
			var points:=PackedVector2Array()
			for v in [Vector2i.ZERO,Vector2i.RIGHT,Vector2i.ONE,Vector2i.DOWN]: points.append(ed.to_screen(x+v.x,y+v.y,0))
			node.draw_colored_polygon(points,Color(0.6,0.6,0.6,0.16 if (x+y)%2 else 0.08))

func controls(ed,box: Container) -> void:
	for pair in [["地図の外に描いたら広げる","expand_void"],["保存時に外周の空白を切る","trim_void"],["空白を市松模様で表示","show_void"]]:
		var b:=CheckButton.new()
		b.text=pair[0]
		b.button_pressed=ed.get(pair[1])
		box.add_child(b)
		b.toggled.connect(func(v):
			ed.set(pair[1],v)
			ed.top_view.queue_redraw()
			ed._overlay.queue_redraw()
			ed.overview.material.set_shader_parameter("show_void",ed.show_void))
	box.add_child(ed.make_note("塗ると地図、Ctrlを押して塗ると空白になります。"))
