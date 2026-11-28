extends RefCounted

const COLORS := [Color("#e7ac52"),Color("#51d6ab"),Color("#dd6092")]
var value:=1
var dragging:=false
var first:=Vector3i.ZERO
var last:=Vector3i.ZERO
var changed: Dictionary={}

func controls(ed,box: Container) -> void:
	var choice:=OptionButton.new()
	for text in ["指定なし","坂（階段・はしご）","崖"]: choice.add_item(text)
	choice.select(value)
	choice.item_selected.connect(func(i): value=i)
	box.add_child(choice)
	box.add_child(ed.make_note("境目をなぞります。Shift で直線。黄＝見た目の段差、緑＝坂、赤紫＝崖。"))

func endpoints(ed,key: Vector3i) -> PackedVector2Array:
	var p:=Vector2i(key.x,key.y)
	var a:=p+(Vector2i.RIGHT if key.z==0 else Vector2i.DOWN)
	var b:=p+Vector2i.ONE
	return PackedVector2Array([ed._g(a.x,a.y),ed._g(b.x,b.y)])

func pick(ed,point: Vector2) -> Vector3i:
	var c: Vector2i=ed.ground_cell_at(point)
	var best:=Vector3i(-1,-1,-1)
	if not ed.map.in_bounds(c): return best
	var distance:=INF
	for key: Vector3i in [Vector3i(c.x,c.y,0),Vector3i(c.x-1,c.y,0),Vector3i(c.x,c.y,1),Vector3i(c.x,c.y-1,1)]:
		if not valid(ed,key): continue
		var line:=endpoints(ed,key)
		var d:=point.distance_squared_to(Geometry2D.get_closest_point_to_segment(point,line[0],line[1]))
		if d<distance:
			best=key
			distance=d
	return best

func valid(ed,key: Vector3i) -> bool:
	var c:=Vector2i(key.x,key.y)
	return ed.map.in_bounds(c) and ed.map.in_bounds(c+(Vector2i.RIGHT if key.z==0 else Vector2i.DOWN))

func record(ed,k: Vector3i,straight: bool) -> void:
	if k.z<0: return
	if straight:
		changed.clear()
		last=first
		k=Vector3i(first.x,k.y,0) if first.z==0 else Vector3i(k.x,first.y,1)
	var length:=maxi(1,maxi(absi(k.x-last.x),absi(k.y-last.y)))
	for step in range(1,length+1):
		var p:=Vector2i(Vector2(last.x,last.y).lerp(Vector2(k.x,k.y),float(step)/length).round())
		var entry:=Vector3i(p.x,p.y,k.z)
		if valid(ed,entry): changed[entry]=value
	last=k
	ed._overlay.queue_redraw()

func pointer(ed,event: InputEvent) -> bool:
	var world: Vector2=ed.get_canvas_transform().affine_inverse()*event.position
	var k:=pick(ed,world)
	if event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT:
		if event.pressed and k.z>=0:
			dragging=true
			first=k
			last=k
			changed={k:value}
		elif dragging:
			record(ed,k,event.shift_pressed)
			dragging=false
			commit(ed)
		return true
	if dragging and event is InputEventMouseMotion:
		record(ed,k,event.shift_pressed)
		return true
	return false

func commit(ed) -> void:
	if changed.is_empty(): return
	var before: Dictionary={}
	for k: Vector3i in changed:
		var a:=Vector2i(k.x,k.y)
		before[k]=ed.map.borders.get_value(a,a+(Vector2i.RIGHT if k.z==0 else Vector2i.DOWN),ed.map.width)
	var after:=changed.duplicate()
	changed.clear()
	if before==after: return
	write(ed,after)
	ed.push_custom("坂/崖の指定",write.bind(ed,before),write.bind(ed,after))

func write(ed,values: Dictionary) -> void:
	var cells: Array[Vector2i]=[]
	for k: Vector3i in values:
		var table: Dictionary=ed.map.borders.horizontal if k.z==0 else ed.map.borders.vertical
		var a:=Vector2i(k.x,k.y)
		var i: int=ed.map.idx(a)
		if values[k]==0: table.erase(i)
		else: table[i]=values[k]
		cells.append(a)
		cells.append(a+(Vector2i.RIGHT if k.z==0 else Vector2i.DOWN))
	ed.map._edges.clear()
	ed.view.terrain_changed(cells)
	ed.display.invalidate(cells)
	ed.top_view.queue_redraw()
	ed._overlay.queue_redraw()

func draw(ed,node: Node2D) -> void:
	if not (ed.display.flags & 32) and not dragging: return
	if ed.display.flags & 32:
		var bounds: Rect2i=ed.display._bounds(ed)
		for y in range(bounds.position.y,bounds.end.y):
			for x in range(bounds.position.x,bounds.end.x):
				for axis in 2:
					var k:=Vector3i(x,y,axis)
					if not valid(ed,k): continue
					var a:=Vector2i(x,y)
					var b:=a+(Vector2i.RIGHT if axis==0 else Vector2i.DOWN)
					var v:int=ed.map.borders.get_value(a,b,ed.map.width)
					if v==0 and not ed.map.looks_steep(a,b): continue
					var points:=endpoints(ed,k)
					node.draw_line(points[0],points[1],COLORS[v],2.0/ed.camera.zoom.x)
	for k: Vector3i in changed:
		var line:=endpoints(ed,k)
		node.draw_line(line[0],line[1],Color.WHITE,3.0/ed.camera.zoom.x)
