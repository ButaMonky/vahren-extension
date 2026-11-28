extends RefCounted

const COLORS := [Color("#e7ac52"),Color("#51d6ab"),Color("#dd6092")]
var value:=1
var dragging:=false
var first:=Vector3i.ZERO
var last:=Vector3i.ZERO
var changed: Dictionary={}

func controls(ed,box: Container) -> void:
	box.add_child(ed.make_label("決め方"))
	var methods:=OptionButton.new()
	for text in METHODS:methods.add_item(text)
	methods.select(method);box.add_child(methods)
	var choice:=OptionButton.new()
	for text in ["指定なし","坂（階段・はしご）","崖"]: choice.add_item(text)
	choice.select(value)
	choice.item_selected.connect(func(i): value=i)
	box.add_child(choice)
	var act:Button=ed._button("選択範囲に適用",func():
		if method==4:rules(ed)
		else:selection_bulk(ed,method==3,value))
	box.add_child(act)
	var hint=ed.make_note("");box.add_child(hint)
	var update:=func(i):
		method=i;act.visible=i>=2;choice.visible=i!=4
		act.text="決まりと下見…" if i==4 else "選択範囲に適用"
		hint.text=["境目をなぞります。Shift で直線。","[ と ] でブラシの大きさを変更。","両側とも半分以上選んだ境目。","選択の内と外が接する境目。","高さの差か地形の組み合わせで決めます。"][i]
	update.call(method)
	methods.item_selected.connect(func(i): update.call(i);ed._height_ui._show_tool.call_deferred("edge_slope"))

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
	if method>=2:return false
	var cell:Vector2i=ed.ground_cell_at(world)
	var k:=pick(ed,world) if method==0 else Vector3i(cell.x,cell.y,0 if ed.map.in_bounds(cell) else -1)
	if event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT:
		if event.pressed and k.z>=0:
			dragging=true
			first=k
			last=k
			changed.clear()
			if method==0:changed[k]=value
			else:brush(ed,cell)
		elif dragging:
			if method==0:record(ed,k,event.shift_pressed)
			elif k.z>=0:brush_line(ed,cell)
			dragging=false
			commit(ed)
		return true
	if dragging and event is InputEventMouseMotion:
		if method==0:record(ed,k,event.shift_pressed)
		elif k.z>=0:brush_line(ed,cell)
		return true
	return false

func commit(ed) -> void:
	if changed.is_empty(): return
	var before: Dictionary={}
	var after:Dictionary={}
	var counts:=[0,0,0]
	for k: Vector3i in changed:
		var a:=Vector2i(k.x,k.y)
		var old:int=ed.map.borders.get_value(a,a+(Vector2i.RIGHT if k.z==0 else Vector2i.DOWN),ed.map.width)
		if old!=changed[k]:
			before[k]=old;after[k]=changed[k];counts[changed[k]]+=1
	changed.clear()
	if after.is_empty():return
	write(ed,after)
	ed.push_custom("坂/崖の指定",write.bind(ed,before),write.bind(ed,after))
	ed._message("坂 %d か所・崖 %d か所を変えました（指定なし %d か所）"%[counts[1],counts[2],counts[0]])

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
	if not ed.precision.grid.chunks.is_empty() and not cells.is_empty():
		var dirty:=Rect2i(cells[0],Vector2i.ONE)
		for c in cells:dirty=dirty.merge(Rect2i(c,Vector2i.ONE))
		ed.precision.grid.invalidate(dirty)
	ed.top_view.queue_redraw()
	ed._overlay.queue_redraw()

func draw(ed,node: Node2D) -> void:
	if not dragging and not previewing:return
	var visible:Rect2i=ed.display._bounds(ed)
	var keys:Array=[]
	if changed.size()>2*visible.get_area():
		for y in range(visible.position.y,visible.end.y):
			for x in range(visible.position.x,visible.end.x):
				for axis in 2:
					var k:=Vector3i(x,y,axis)
					if changed.has(k):keys.append(k)
	else:keys=changed.keys()
	for k:Vector3i in keys:
		if not visible.has_point(Vector2i(k.x,k.y)):continue
		var line:=endpoints(ed,k)
		node.draw_line(line[0],line[1],COLORS[changed[k]] if previewing else Color.WHITE,3.0/ed.camera.zoom.x)

const METHODS:=["なぞる","ブラシ","選択範囲の中","選択範囲の縁","決まりで"]
const LABELS:=["指定なし","坂","崖"]
var stamp_key:Array=[]
var stamp_offsets:Array[Vector2i]=[]
var method:=0
var previewing:=false

func selection_bulk(ed,perimeter:bool,v:int) -> void:
	if ed.map==null or not ed.selection_mask.active:return
	changed=matching(ed,1 if perimeter else 0,v)
	commit(ed)

# Each internal edge has exactly one owner (the upper or left cell).
func matching(ed,kind:int,v:int,threshold:=0,selected_only:=true,terrain_a:="",terrain_b:="") -> Dictionary:
	var result:={}
	var bounds:=Rect2i(0,0,ed.map.width,ed.map.height)
	if selected_only:
		if not ed.selection_mask.active:return result
		bounds=bounds.intersection(ed.selection_mask.bounds().grow(1))
	for y in range(bounds.position.y,bounds.end.y):
		for x in range(bounds.position.x,bounds.end.x):
			var a:=Vector2i(x,y)
			var inside:bool=not selected_only or ed.selection_weight(a)>=.5
			for axis in 2:
				var b:=a+(Vector2i.RIGHT if axis==0 else Vector2i.DOWN)
				if not ed.map.in_bounds(b):continue
				var other:bool=not selected_only or ed.selection_weight(b)>=.5
				if kind==1:
					if inside==other:continue
				elif not inside or not other:continue
				var delta:int=absi(ed.map.h_at(a)-ed.map.h_at(b))
				if kind==2 and delta<threshold or kind==3 and delta>threshold:continue
				if kind==4:
					var ta:String=ed.map.terrain[ed.map.idx(a)];var tb:String=ed.map.terrain[ed.map.idx(b)]
					if not (ta==terrain_a and tb==terrain_b or ta==terrain_b and tb==terrain_a):continue
				if ed.map.borders.get_value(a,b,ed.map.width)!=v:result[Vector3i(x,y,axis)]=v
	return result

func brush(ed,c:Vector2i) -> void:
	var cells:Dictionary={}
	var options:Dictionary=ed._height_ui.paint_options()
	if options.shape=="round" and is_equal_approx(options.aspect,1):
		for a in ed.brush_cells(c): cells[a]=true
	else:
		var signature:=[options.shape,options.aspect,options.angle,ed.brush_diameter]
		if signature!=stamp_key:
			stamp_key=signature
			stamp_offsets.clear()
			var side:int=ed.brush_diameter+4
			var middle:=Vector2i(side/2,side/2)
			var blank:=PackedInt32Array();blank.resize(side*side)
			options.merge({"hardness":1.0,"opacity":1.0,"tool":"brush","target":255,"mode":"normal"},true)
			var engine=ClassDB.instantiate("PaintNative")
			engine.begin(Vector2i(side,side),blank,0,PackedFloat32Array(),options)
			engine.dab(Vector2(middle)+Vector2.ONE*.5)
			var alpha:PackedByteArray=engine.get_height_bytes(Rect2i(0,0,side,side))
			for i in alpha.size():
				if alpha[i]>0:stamp_offsets.append(Vector2i(i%side,i/side)-middle)
		for offset in stamp_offsets:
			if ed.map.in_bounds(c+offset):cells[c+offset]=true
	for a:Vector2i in cells:
		for axis in 2:
			if cells.has(a+(Vector2i.RIGHT if axis==0 else Vector2i.DOWN)):
				changed[Vector3i(a.x,a.y,axis)]=value

func rules(ed) -> void:
	if ed.map==null:return
	var dialog:=ConfirmationDialog.new();dialog.title="決まりで坂/崖を決める"
	var box:=VBoxContainer.new();dialog.add_child(box)
	var rule:=OptionButton.new()
	for s in ["差が指定以上なら崖","差が指定以下なら坂","地形の組み合わせを崖"]:rule.add_item(s)
	box.add_child(rule)
	var number:=preload("number_slider.gd").new();number.max_value=255;number.value=ed.map.visual_threshold;box.add_child(number)
	var terrains:=HBoxContainer.new();box.add_child(terrains)
	var left:=OptionButton.new();var right:=OptionButton.new()
	for id in ed.data.terrains:
		for field in [left,right]:field.add_item(str(id))
	terrains.add_child(left);terrains.add_child(right);right.select(mini(1,right.item_count-1))
	var scope:=OptionButton.new();scope.add_item("地図全体");scope.add_item("選択範囲の中");box.add_child(scope)
	var count:Label=ed.make_label("");box.add_child(count)
	var original=ed.map
	var refresh:=func(_unused=0):
		if ed.map!=original:return
		terrains.visible=rule.selected==2;number.visible=rule.selected!=2
		changed=matching(ed,2+rule.selected,1 if rule.selected==1 else 2,int(number.value),scope.selected==1,left.get_item_text(left.selected),right.get_item_text(right.selected))
		count.text="下見　%d か所"%changed.size()
		ed._overlay.queue_redraw()
	for picker in [rule,left,right,scope]:picker.item_selected.connect(refresh)
	number.value_changed.connect(refresh)
	var close:=func(apply:bool):
		previewing=false
		if apply and ed.map==original:commit(ed)
		else:changed.clear()
		ed._overlay.queue_redraw();dialog.queue_free()
	dialog.confirmed.connect(close.bind(true));dialog.canceled.connect(close.bind(false))
	ed.add_child(dialog);previewing=true;refresh.call();dialog.popup_centered()

func brush_line(ed,to:Vector2i) -> void:
	var from:=Vector2i(last.x,last.y)
	var steps:=maxi(1,maxi(absi(to.x-from.x),absi(to.y-from.y)))
	for i in range(1,steps+1):brush(ed,Vector2i(Vector2(from).lerp(Vector2(to),float(i)/steps).round()))
	last=Vector3i(to.x,to.y,0)
