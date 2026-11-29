extends RefCounted
const IDS := ["unified","rotate","scale","shear","flip","perspective","transform3d","handles"]
const Terrain := preload("terrain_transform.gd")
var target:=0
var method:=1
var clip:=false
var active:=false
var dragging:=false
var id: String
var original: Array[Dictionary]
var layers: Array[Dictionary]
var index: int
var image: Dictionary
var area: Rect2i
var base:=PackedVector2Array()
var quad:=PackedVector2Array()
var anchor:=Vector2.ZERO
var pivot:=Vector2.ZERO
var held:=-1
var prior:=PackedVector2Array()
var pins:=PackedVector2Array()
var moved:=PackedVector2Array()
var parameters:= {}
var window: Window
var fields:= {}
var mask_before: EditorSelectionMask
var mask_after: EditorSelectionMask
var valid:=false

static func corners(r: Rect2i) -> PackedVector2Array:
	return PackedVector2Array([r.position,Vector2i(r.end.x,r.position.y),r.end,Vector2i(r.position.x,r.end.y)])

func options(ed,box: Container) -> void:
	for key in ["target","method"]:
		var pick:=OptionButton.new()
		if key=="method" and ed.mode=="terrain":
			pick.free()
			box.add_child(ed.make_note("地形は最も近いマスの種類を使います。"))
			continue
		for label in (["レイヤー","選択範囲の中身","選択範囲の形だけ"] if key=="target" else ["最近傍","線形","3次"]): pick.add_item(label)
		pick.select(get(key))
		box.add_child(ed.make_label("対象" if key=="target" else "補間"))
		box.add_child(pick)
		pick.item_selected.connect(func(i):
			if key=="target": cancel(ed)
			set(key,i)
			if active: preview(ed))
	var check:=CheckButton.new()
	check.text="元の枠で切る"
	check.button_pressed=clip
	box.add_child(check)
	check.toggled.connect(func(on):
		clip=on
		if active: preview(ed))
	box.add_child(ed._button("数字で変形",func(): if begin(ed): numeric(ed)))
	box.add_child(ed.make_note("Enter で確定、Esc で取消。統合変形は角で拡大、Ctrl＋角で遠近、辺で剪断、枠の外で回転します。"))

func begin(ed) -> bool:
	if active: return true
	var s=ed.layer_stack
	if ed.map==null or (target!=2 and s.locked(ed)): return false
	id=ed._height_ui.selected_id
	s.sync_background()
	index=s.selected
	if ed.mode=="terrain" and target!=2 and not s.groups.group_id(s.layers[index]).is_empty():
		ed._message("変形する地形のレイヤーをグループの中から選んでください")
		return false
	original=s.layers.duplicate()
	layers=original.duplicate()
	image=original[index]
	mask_before=ed.selection_mask
	var selection:EditorSelectionMask=ed.edit_selection()
	if target!=0:
		if not selection.active or selection.is_empty():
			ed._message("先に範囲を選んでください")
			return false
		area=selection.bounds()
	else: area=s.area(image)
	if ed.mode=="terrain" and target!=2:
		var pieces:=Terrain.cut(ed,image,area,selection if target==1 else null,index==0)
		image=pieces[0]
		layers[index]=pieces[1]
	elif target!=0:
		var cut: Dictionary=s.sheet("変形した選択",area.size)
		cut.offset=area.position
		var left: Dictionary=image.duplicate(true)
		for i in cut.heights.size():
			var cell:=area.position+Vector2i(i%area.size.x,i/area.size.x)
			var w:=selection.value(cell)
			var j: int=s.local_index(image,cell)
			if target==2:
				cut.influence[i]=w
			elif j>=0 and w>0:
				cut.heights[i]=image.heights[j]
				cut.terrain[i]=image.terrain[j]
				if w>=0.5:
					for key in s.Surfaces.KEYS:
						if image[key].has(j):
							cut[key][i]=image[key][j]
							left[key].erase(j)
				cut.influence[i]=w if index==0 else w*image.influence[j]
				if index==0:
					left.heights[j]*=1-w
					if w>=0.5: left.terrain[j]="unset"
				else: left.influence[j]*=1-w
		cut.has_terrain=cut.terrain.count("")<cut.terrain.size()
		layers[index]=left
		image=cut
	base=corners(area)
	quad=base.duplicate()
	pivot=Vector2(area.position)+Vector2(area.size)*0.5
	pins.clear()
	moved.clear()
	parameters={"角度":0.0,"幅":float(area.size.x),"高さ":float(area.size.y),"横の剪断":0.0,"縦の剪断":0.0,"X回転":0.0,"Y回転":0.0,"Z回転":0.0,"距離":float(maxi(area.size.x,area.size.y)*3),"横移動":0.0,"縦移動":0.0}
	active=true
	valid=false
	return true

func numeric(ed) -> void:
	if is_instance_valid(window):
		window.grab_focus()
		return
	window=Window.new()
	window.title=ed._height_ui.Catalog.NAMES[id]
	window.wrap_controls=true
	window.transient=true
	var box:=VBoxContainer.new()
	window.add_child(box)
	fields.clear()
	var keys: Array
	match id:
		"rotate": keys=["角度"]
		"scale": keys=["幅","高さ"]
		"shear": keys=["横の剪断","縦の剪断"]
		"transform3d": keys=["X回転","Y回転","Z回転","距離"]
		_: keys=["横移動","縦移動","角度","幅","高さ","横の剪断","縦の剪断"]
	for key in keys:
		var row:=HBoxContainer.new()
		box.add_child(row)
		row.add_child(ed.make_label(key))
		var spin: SpinBox=ed._spin(1 if key in ["幅","高さ","距離"] else -4096,4096,parameters[key])
		fields[key]=spin
		row.add_child(spin)
		spin.value_changed.connect(func(v): parameters[key]=v; from_numbers(); preview(ed))
	box.add_child(ed._button("確定",commit.bind(ed)))
	box.add_child(ed._button("取消",cancel.bind(ed)))
	ed.add_child(window)
	window.close_requested.connect(cancel.bind(ed))
	window.window_input.connect(func(ev):
		if ev is InputEventKey and ev.pressed and ev.keycode in [KEY_ESCAPE,KEY_ENTER,KEY_KP_ENTER]:
			window.set_input_as_handled()
			if ev.keycode==KEY_ESCAPE: cancel(ed)
			else: commit(ed))
	window.popup()

func from_numbers() -> void:
	for i in 4:
		var p:=base[i]-pivot
		p*=Vector2(parameters["幅"]/area.size.x,parameters["高さ"]/area.size.y)
		p+=Vector2(p.y*parameters["横の剪断"]/area.size.y,p.x*parameters["縦の剪断"]/area.size.x)
		p=p.rotated(deg_to_rad(parameters["角度"]))
		if id=="transform3d":
			var v:=Vector3(p.x,p.y,0).rotated(Vector3.RIGHT,deg_to_rad(parameters["X回転"])).rotated(Vector3.UP,deg_to_rad(parameters["Y回転"])).rotated(Vector3.BACK,deg_to_rad(parameters["Z回転"]))
			var dist: float=parameters["距離"]
			p=Vector2(v.x,v.y)*dist/maxf(0.01,dist-v.z)
		quad[i]=pivot+p+Vector2(parameters["横移動"],parameters["縦移動"])

func preview(ed) -> void:
	var bounds:=Rect2(quad[0],Vector2.ZERO)
	for v in quad: bounds=bounds.expand(v)
	var r:=Rect2i(Vector2i(bounds.position.floor()),Vector2i(bounds.end.ceil()-bounds.position.floor()))
	if clip or (target==0 and index==0): r=area
	if not r.has_area() or r.get_area()>16777216:
		valid=false
		return
	var s=ed.layer_stack
	var warped: Dictionary=s.compositor().warp_layer(image,quad,r,0 if ed.mode=="terrain" else method)
	valid=not warped.is_empty()
	if not valid: return
	if target==2:
		mask_after=EditorSelectionMask.new(mask_before.dimensions)
		mask_after.active=true
		var visible:=r.intersection(Rect2i(Vector2i.ZERO,mask_before.dimensions))
		for y in range(visible.position.y,visible.end.y):
			for x in range(visible.position.x,visible.end.x):
				mask_after.values[y*mask_before.dimensions.x+x]=warped.influence[(y-r.position.y)*r.size.x+x-r.position.x]
		ed._restore_selection(mask_after,mask_after.bounds())
	else:
		var next:=layers.duplicate()
		var selected:=index
		if ed.mode=="terrain":
			var placed:=Terrain.place(ed,layers[index],warped,index==0)
			if placed.is_empty():
				valid=false
				return
			next[index]=placed
		elif target==1:
			next.insert(index+1,warped)
			selected+=1
		else:
			if index==0:
				for i in warped.terrain.size():
					if warped.terrain[i]=="": warped.terrain[i]="unset"
				warped.influence=PackedFloat32Array()
			next[index]=warped
		var dirty: Rect2i=s.area(s.layers[s.selected]).merge(r).merge(area)
		s._structure(ed,next,selected,dirty)
	ed._overlay.queue_redraw()

func restore(ed) -> void:
	if target==2: ed._restore_selection(mask_before,mask_before.bounds())
	else:
		var s=ed.layer_stack
		s._structure(ed,original,index,s.area(s.layers[s.selected]).merge(area))

func reset() -> void:
	active=false
	dragging=false
	if is_instance_valid(window): window.queue_free()
	window=null
	fields.clear()
	original.clear()
	layers.clear()
	image={}
	mask_before=null
	mask_after=null

func commit(ed) -> void:
	if not active: return
	if not valid:
		preview(ed)
		if not valid: return
	var s=ed.layer_stack
	var next: Array[Dictionary]=s.layers.duplicate()
	var selected: int=s.selected
	var r: Rect2i=s.area(next[selected]).merge(area)
	var mask:=mask_after
	restore(ed)
	if target==2: ed.apply_selection(mask,"選択の変形")
	else: s.structure_edit(ed,next,selected,r,"変形")
	reset()

func cancel(ed) -> void:
	if active:
		restore(ed)
		reset()

func screen(ed,p: Vector2) -> Vector2:
	return ed.screen_at_ground(p)

func on_canvas(ed,ev: InputEvent) -> bool:
	if not ed._height_ui.selected_id in IDS: return false
	if ev is InputEventKey and ev.pressed and active:
		if ev.keycode in [KEY_ENTER,KEY_KP_ENTER]: commit(ed); return true
		if ev.keycode==KEY_ESCAPE: cancel(ed); return true
	if not (ev is InputEventMouseButton or ev is InputEventMouseMotion): return false
	var world: Vector2=ed.get_canvas_transform().affine_inverse()*ev.position
	var cell: Vector2=ed.to_map(world)
	if ed.split_view.enabled:
		var pane=ed.split_view.pane(ed.split_view.active)
		cell=pane.ground(ev.position-pane.global_position)
	elif ed.view_mode!="top":
		var ground: Vector2i=ed.ground_cell_at(world)
		if ed.map.in_bounds(ground): cell=Vector2(ground)+Vector2(0.5,0.5)
	if ev is InputEventMouseButton:
		if ev.button_index!=MOUSE_BUTTON_LEFT: return false
		if not ev.pressed:
			var consumed:=dragging
			dragging=false
			return consumed
		if not begin(ed): return true
		anchor=cell
		prior=quad.duplicate()
		var best:=15.0
		held=-1
		for i in 9:
			var p:=pivot if i==8 else (quad[i] if i<4 else quad[i-4].lerp(quad[(i-3)%4],0.5))
			var distance:=screen(ed,p).distance_to(ev.position)
			if distance<best:
				held=i
				best=distance
		if id=="handles":
			held=-1
			for i in pins.size():
				if screen(ed,moved[i]).distance_to(ev.position)<15: held=i
			if held<0 and pins.size()<4:
				held=pins.size()
				# 新しい取っ手の元位置は現在の射影を逆に引く。
				var back: PackedVector2Array=ed.layer_stack.compositor().project_handles(quad,base,PackedVector2Array([cell]))
				if back.is_empty(): return true
				pins.append(back[0])
				moved.append(cell)
		if id=="flip":
			for i in 4:
				if ev.ctrl_pressed: quad[i].y=2*cell.y-prior[i].y
				else: quad[i].x=2*cell.x-prior[i].x
			preview(ed)
			return true
		dragging=true
		return true
	if not dragging: return false
	update_drag(ed,cell,ev.shift_pressed,ev.ctrl_pressed)
	preview(ed)
	return true

func update_drag(ed,cell: Vector2,shift: bool,ctrl: bool) -> void:
	var diff:=cell-anchor
	var op:=id
	if op=="unified":
		if held>=0 and held<4: op="perspective" if ctrl else "scale"
		elif held>=4 and held<8: op="shear"
		elif held<0 and not Geometry2D.is_point_in_polygon(anchor,prior): op="rotate"
		else: op="move"
	if op=="rotate" and held==8:
		pivot=cell
		return
	if op=="handles":
		if held<0: return
		moved[held]=cell
		if pins.size()==1:
			for i in 4: quad[i]=base[i]+moved[0]-pins[0]
		elif pins.size()==2:
			var a:=pins[1]-pins[0]
			var b:=moved[1]-moved[0]
			for i in 4: quad[i]=moved[0]+(base[i]-pins[0]).rotated(a.angle_to(b))*b.length()/maxf(0.001,a.length())
		else:
			var src:=pins.duplicate()
			var dst:=moved.duplicate()
			if src.size()==3:
				src.append(src[1]+src[2]-src[0])
				dst.append(dst[1]+dst[2]-dst[0])
			var proj: PackedVector2Array=ed.layer_stack.compositor().project_handles(src,dst,base)
			if proj.size()==4: quad=proj
		return
	if op=="transform3d":
		parameters["X回転"]=(cell.y-pivot.y)*3
		parameters["Y回転"]=(cell.x-pivot.x)*3
		from_numbers()
		return
	if op=="perspective" and held in [0,1,2,3]:
		quad[held]=prior[held]+diff
		return
	var angle:=(anchor-pivot).angle_to(cell-pivot)
	if shift: angle=snappedf(angle,PI/12)
	var fixed:=pivot
	if op=="scale" and held>=0 and held<8:
		fixed=prior[(held+2)%4] if held<4 else prior[(held-2)%4].lerp(prior[(held-1)%4],0.5)
	var dist:=anchor-fixed
	var ratio:=Vector2((cell.x-fixed.x)/dist.x if absf(dist.x)>0.001 else 1.0,(cell.y-fixed.y)/dist.y if absf(dist.y)>0.001 else 1.0)
	if op=="scale" and held in [4,6]: ratio.x=1
	if op=="scale" and held in [5,7]: ratio.y=1
	if shift: ratio=Vector2.ONE*(ratio.x if absf(ratio.x-1)>absf(ratio.y-1) else ratio.y)
	for i in 4:
		match op:
			"rotate": quad[i]=pivot+(prior[i]-pivot).rotated(angle)
			"scale": quad[i]=fixed+(prior[i]-fixed)*ratio
			"shear": quad[i]=prior[i]+Vector2(diff.x*(prior[i].y-pivot.y)/maxf(1,area.size.y*0.5),diff.y*(prior[i].x-pivot.x)/maxf(1,area.size.x*0.5))
			_: quad[i]=prior[i]+diff

func draw(node: Node2D,ed,projection=null) -> void:
	var s=ed.layer_stack
	if s.layers.is_empty(): return
	var surface=ed if projection==null else projection
	var points:=quad if active else corners(s.area(s.layers[s.selected]) if target==0 else ed.edit_selection().bounds())
	var line:=PackedVector2Array()
	for v in points: line.append(surface._g(v.x,v.y))
	line.append(line[0])
	node.draw_polyline(line,Color.SKY_BLUE,2/surface.camera.zoom.x)
	for i in 4:
		for p in [line[i],line[i].lerp(line[i+1],0.5)]: node.draw_circle(p,4/surface.camera.zoom.x,Color.WHITE)
	if active:
		for v in moved: node.draw_circle(surface._g(v.x,v.y),5/surface.camera.zoom.x,Color.GOLD)
		node.draw_circle(surface._g(pivot.x,pivot.y),3/surface.camera.zoom.x,Color.ORANGE)
