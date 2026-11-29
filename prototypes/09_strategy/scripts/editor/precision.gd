extends RefCounted

const Model:=preload("path_model.gd")
const Fields:=preload("point_fields.gd")
const LABELS:={"center":"マスの中心","corner":"マスの角","guides":"ガイド","align":"ほかの点と同じ X / Y","height":"高さの刻み","angle":"角度15度","plane_snap":"高さの面に吸着"}
var options:={"center":false,"corner":false,"guides":false,"align":false,"height":false,"angle":false,"plane_snap":false,"step":1,"ground":true,"plane":false,"plane_height":-1,"interval":1,"grid_color":"a3d8d3","plane_color":"eab065","opacity":.55,"labels":true,"slow_key":KEY_F7,"bypass_key":KEY_F8}
var grid:=preload("precision_grid.gd").new()
var panel
var tip:Label
var ed
var active_id:=""
var target:=""
var index:=0
var handle_side:=4
var edit_side:=0
var guide_start:Array=[]
var iso_guide:=-1
var anchor:=Vector2.ZERO
var raw_previous:=Vector2.ZERO
var filtered:=Vector2.ZERO
var dragging:=false
var bypass:=false
var fine:=false
var mark:=""
var pointer:=Vector2.ZERO
var grid_pitch:=1.
var gradient_points:=PackedVector2Array()
var snap_point:=Vector2.ZERO
var doc

func setup(editor) -> void:
	ed=editor
	var saved:Dictionary=ed._height_ui.settings.precision_settings
	for k in options:
		if saved.has(k):options[k]=saved[k]
	tip=Label.new();tip.z_index=100;tip.mouse_filter=Control.MOUSE_FILTER_IGNORE
	tip.add_theme_constant_override("outline_size",4);tip.add_theme_color_override("font_outline_color",Color.BLACK)
	ed._ui.add_child(tip);tip.hide()

func store_options() -> void:
	ed._height_ui.settings.precision_settings=options.duplicate()
	ed._height_ui.settings._save()
	ed._overlay.queue_redraw()

func plane_height(editor) -> int:
	return editor._height_ui.sea_level() if options.plane_height<0 else int(options.plane_height)

func menu(popup:PopupMenu) -> void:
	var names:=LABELS.keys()
	for k in names:popup.add_check_item(LABELS[k])
	popup.add_separator();popup.add_item("精密操作とマス目の設定…")
	popup.hide_on_checkable_item_selection=false
	popup.about_to_popup.connect(func():
		for i in names.size():popup.set_item_checked(i,options[names[i]]))
	popup.index_pressed.connect(func(i):
		if i>=names.size():settings();return
		var k:String=names[i];options[k]=not options[k];popup.set_item_checked(i,options[k]);store_options())

func settings() -> void:
	var d:=AcceptDialog.new();d.title="精密操作とマス目"
	var box:=GridContainer.new();box.columns=2;d.add_child(box)
	var toggles:=LABELS.duplicate();toggles.merge({"ground":"地面に沿うマス目","plane":"高さの面のマス目","labels":"マウスの横に値を表示"})
	for key in toggles:
		var cb:=CheckButton.new();cb.text=toggles[key];cb.button_pressed=options[key];box.add_child(cb)
		cb.toggled.connect(func(on):options[key]=on;store_options())
	for keys in [["高さの刻み","step",1,255],["面の絶対高度","plane_height",0,255],["マス目の濃さ（%）","opacity",0,100]]:
		var k:String=keys[1];box.add_child(ed.make_label(keys[0]))
		var f:SpinBox=ed._spin(keys[2],keys[3],plane_height(ed) if k=="plane_height" else options[k]*100 if k=="opacity" else options[k]);box.add_child(f)
		f.value_changed.connect(func(v):options[k]=v/100. if k=="opacity" else int(v);store_options())
	box.add_child(ed.make_label("間隔（マス）"));var spacing:=OptionButton.new();box.add_child(spacing)
	for v in [1,2,4,8]:spacing.add_item(str(v),v)
	spacing.select(spacing.get_item_index(options.interval));spacing.item_selected.connect(func(i):options.interval=spacing.get_item_id(i);store_options())
	for pair in [["地面の線色","grid_color"],["高さの面の線色","plane_color"]]:
		box.add_child(ed.make_label(pair[0]));var color:=ColorPickerButton.new();color.color=Color(String(options[pair[1]]));box.add_child(color)
		color.color_changed.connect(func(c):options[pair[1]]=c.to_html(false);store_options())
	for pair in [["低速の代替キー","slow_key"],["吸着解除の代替キー","bypass_key"]]:
		box.add_child(ed.make_label(pair[0]));var key:=OptionButton.new();box.add_child(key)
		for v in [KEY_F6,KEY_F7,KEY_F8,KEY_F9]:key.add_item(OS.get_keycode_string(v),v)
		key.select(key.get_item_index(options[pair[1]]));key.item_selected.connect(func(i):options[pair[1]]=key.get_item_id(i);store_options())
	d.confirmed.connect(d.queue_free);d.canceled.connect(d.queue_free);ed.add_child(d);d.popup_centered()

func snap(p:Vector2,start:Vector2,other:Array,guides:Array,tolerance:float,disabled:bool) -> Vector2:
	mark=""
	if disabled:return p
	var result:=p
	if options.angle and p.distance_to(start)>.001:
		result=start+Vector2.from_angle(snappedf((p-start).angle(),PI/12))*p.distance_to(start);mark="15°"
	var best:=Vector2.ONE*tolerance
	var pitch:=maxf(1.,grid_pitch)
	var nearest:=INF
	for candidate in [[p.snapped(Vector2.ONE*pitch),"角",options.corner],[(p/pitch).floor()*pitch+Vector2.ONE*pitch*.5,"中心",options.center]]:
		if not candidate[2]:continue
		var dist:float=p.distance_to(candidate[0])
		if dist<=tolerance and dist<nearest:
			nearest=dist;result=candidate[0];mark=candidate[1];best=(result-p).abs()
	for axis in 2:
		var candidates:Array=[]
		if options.align:
			for q:Vector2 in other:candidates.append([q[axis],"同じ "+"XY"[axis]])
		if options.guides:
			for g in guides:
				if int(g[0])==axis:candidates.append([float(g[1]),"ガイド"])
		for item in candidates:
			var delta:=absf(float(item[0])-p[axis])
			if delta<=best[axis]:best[axis]=delta;result[axis]=item[0];mark=item[1]
	return result

func snap_height(value:float,disabled:=false) -> float:
	return snappedf(value,maxi(1,int(options.step))) if options.height and not disabled else value

func coordinates(screen:Vector2,plane:bool) -> Vector2:
	var kind:String=ed.split_view.kind_at(screen)
	if kind!="":
		var pane=ed.split_view.pane(kind);var local:Vector2=screen-pane.global_position
		if plane and kind=="iso":return pane._unproject(pane._world_center+(local-pane.size*.5)/pane.zoom_value,plane_height(ed))
		return pane.ground(local)
	var world:Vector2=ed.get_canvas_transform().affine_inverse()*screen
	if plane and ed.view_mode=="iso":
		var offset:Vector2=world-ed.view.world(0,0,plane_height(ed))
		return Vector2(offset.x/ed.tileset.tile_w+offset.y/ed.tileset.tile_h,offset.y/ed.tileset.tile_h-offset.x/ed.tileset.tile_w)
	var c:Vector2i=ed.ground_cell_at(world)
	return preload("free_selection.gd")._ground_point(ed,screen,c) if ed.map.in_bounds(c) else ed.to_map(world)

func inspect_tools(box:Container,id:String,prepend:=true) -> void:
	active_id=id;target=id;index=0;edit_side=0;panel=null
	if id not in ["shape","path","rect","ellipse","gradient","move"] and id not in ed.transform_tools.IDS and not (is_instance_valid(ed._section) and ed._section.is_visible_in_tree()):return
	var point_box:=VBoxContainer.new();box.add_child(point_box)
	if prepend: box.move_child(point_box,0)
	box=point_box
	var choose:=OptionButton.new()
	var targets:=[id]
	if id=="move":targets=["guides"]
	targets.append("section")
	for k in targets:choose.add_item("断面線の端" if k=="section" else "ガイド" if k=="guides" else "道具の点")
	target=targets[0];box.add_child(choose)
	choose.item_selected.connect(func(i):target=targets[i];index=0;refresh())
	if id=="path":
		var part:=OptionButton.new()
		for text in ["点の座標","入る取っ手の座標","出る取っ手の座標"]:part.add_item(text)
		box.add_child(part);part.item_selected.connect(func(i):edit_side=i*2;handle_side=edit_side if edit_side else 4;refresh())
	if id in ed.transform_tools.IDS:
		box.add_child(ed._button("取っ手を数値で編集",func():ed.transform_tools.begin(ed);refresh()))
	if id=="gradient":
		box.add_child(ed._button("始点・終点を適用",apply_gradient))
	panel=Fields.new();panel.name="PrecisionPoint";box.add_child(panel);panel.setup(id in ["path","shape"],id=="path")
	if id in ["path","shape"]:panel.table_button.toggled.connect(func(_v):refresh())
	panel.edited.connect(edit);panel.picked.connect(pick)
	panel.row_changed.connect(func(i,k,v):pick(i);edit(k,v))
	refresh()

func points() -> Array:
	var out:Array=[]
	var tr=ed.transform_tools
	match target:
		"shape":
			var shape=ed.tools[ed.tool_i].shape
			for i in shape.curve.point_count:out.append(shape.curve.get_point_position(i))
		"path":
			for n in ed.path_tool.current_line().get("nodes",[]):out.append(Model.point(n))
		"guides":
			for g in ed.guides.items():out.append(Vector2(g[1],0) if int(g[0])==0 else Vector2(0,g[1]))
		"section":
			if ed._section.line_a.x>=0 and ed._section.line_b.x>=0:out.assign([Vector2(ed._section.line_a),Vector2(ed._section.line_b)])
		"rect","ellipse":
			var r:Rect2i=ed.selection_ui.rect
			if r.has_area():
				for direction:Vector2i in ed.selection_ui.DIRECTIONS:out.append(Vector2(r.position)+(Vector2(direction)+Vector2.ONE)*.5*Vector2(r.size))
		"gradient":out.assign(gradient_points)
		_:
			if active_id in tr.IDS and tr.active:
				out.assign(tr.moved if active_id=="handles" else tr.quad)
				if active_id!="handles" and tr.quad.size()==4:
					for i in 4:out.append(tr.quad[i].lerp(tr.quad[(i+1)%4],.5))
					out.append(tr.pivot)
	return out

func pick(i:int) -> void:
	index=i
	if target=="path":ed.path_tool.held=i;ed.path_tool.axis_handle=0;edit_side=0
	if target in ed.transform_tools.IDS:ed.transform_tools.held=i
	refresh()

func height_at(p:Vector2,i:int) -> float:
	var c:=Vector2i(p.floor()).clamp(Vector2i.ZERO,Vector2i(ed.map.width-1,ed.map.height-1))
	if target=="gradient":return ed._height_ui.foreground_height if i==0 else ed._height_ui.background_height
	if target=="path":
		var line:Dictionary=ed.path_tool.current_line()
		if line.has("absolute_height"):
			var limits := Model.height_range(line,false)
			var value: float = Model.profile(line,func(_p):return 0,false).sample(Model.station(line,i))
			return roundf(lerpf(limits.x,limits.y,value))
	return ed.map.h_at(c)

func refresh() -> void:
	if not is_instance_valid(panel) or not ed.map:return
	var list:=points()
	if target=="path" and ed.path_tool.held>=0:index=ed.path_tool.held
	if target in ed.transform_tools.IDS and ed.transform_tools.held>=0:index=ed.transform_tools.held
	panel.visible=not list.is_empty()
	if list.is_empty():return
	index=clampi(index,0,list.size()-1)
	var p:Vector2=list[index];var h:=height_at(p,index);var sea:int=ed._height_ui.sea_level()
	var values:={"x":p.x,"y":p.y,"h":h-sea}
	if target=="path":
		var n:Array=ed.path_tool.current_line().nodes[index];var side:int=ed.path_tool.axis_handle
		if ed.path_tool.drag=="handle" and side in [2,4]:edit_side=side;handle_side=side
		elif ed.path_tool.drag=="node":edit_side=0
		if edit_side!=0:values.x+=n[edit_side];values.y+=n[edit_side+1]
		var delta:=Vector2(n[handle_side],n[handle_side+1]);values.length=delta.length();values.angle=rad_to_deg(delta.angle())
	panel.show_values(values,h)
	if target=="shape":
		p=ed.tools[ed.tool_i].shape.curve.get_point_position(index)
		var height_scale:float=ed.tools[ed.tool_i].height
		panel.show_values({"x":p.x,"y":p.y,"h":p.y*height_scale},sea+p.y*height_scale)
		if panel.table.visible:
			var rows:=[]
			for i in list.size():rows.append([list[i].x,list[i].y,list[i].y*height_scale,ed.tools[ed.tool_i].shape.curve.get_point_left_mode(i)!=Curve.TANGENT_LINEAR])
			panel.rows(rows,index)
	if target=="path" and panel.table.visible:
		var rows:=[]
		for i in list.size():
			var n:Array=ed.path_tool.current_line().nodes[i]
			rows.append([list[i].x,list[i].y,height_at(list[i],i)-sea,smooth_node(n)])
		panel.rows(rows,index)

func smooth_node(n:Array) -> bool:
	var a:=Vector2(n[2],n[3]);var b:=Vector2(n[4],n[5])
	return a.length()>.0001 and b.length()>.0001 and a.normalized().dot(b.normalized())<-.999

func edit(k:String,v:float) -> void:
	var list:=points()
	if index<0 or index>=list.size():return
	var p:Vector2=list[index]
	if target=="shape":
		var tool=ed.tools[ed.tool_i];var shape=tool.shape
		if k=="smooth":shape.set_corner(index,v==0)
		else:
			if k=="x":p.x=v
			elif k=="y":p.y=v
			else:p.y=(v-(ed._height_ui.sea_level() if k=="h_absolute" else 0))/maxf(1,absf(tool.height))
			shape.move_point(index,p.x,p.y);index=shape.last_moved_index
		tool.curve_panel()._notify_change();refresh();return
	if k in ["h","h_absolute"]:
		var h:=clampi(roundi(snap_height(v+(ed._height_ui.sea_level() if k=="h" else 0))),0,255)
		if target=="path":ed.path_tool.held=index;ed.path_tool.edit_node_height(h,false)
		elif target=="gradient":ed._height_ui.set_paint_height(h,index==1)
		else:
			ed.begin_edit();ed.set_cell(Vector2i(p.floor()).clamp(Vector2i.ZERO,Vector2i(ed.map.width-1,ed.map.height-1)),"",h,-1);ed.end_edit("選んだ位置の地面の高さ")
	elif target=="path":
		var old:Array=ed.path_tool.paths().duplicate(true);var n:Array=ed.path_tool.current_line().nodes[index]
		if k in ["x","y"]:
			var axis:=0 if k=="x" else 1
			n[edit_side+axis]=v-(n[axis] if edit_side!=0 else 0.)
		elif k=="smooth":
			var delta:=Vector2(n[4],n[5])
			if delta.length()<.001:delta=Vector2.RIGHT
			if v!=0:n[2]=-delta.x;n[3]=-delta.y;n[4]=delta.x;n[5]=delta.y
			else:n[2]=0.;n[3]=0.;n[4]=0.;n[5]=0.
		elif k in ["length","angle"]:
			var off:=Vector2(n[handle_side],n[handle_side+1])
			off=Vector2.from_angle(deg_to_rad(v) if k=="angle" else off.angle())*(maxf(0,v) if k=="length" else off.length())
			n[handle_side]=off.x;n[handle_side+1]=off.y
		ed.path_tool.finish(old)
	elif k in ["x","y"]:
		var axis:=0 if k=="x" else 1;p[axis]=v
		match target:
			"guides":
				var next:Array=ed.guides.items().duplicate(true)
				if axis==int(next[index][0]):next[index][1]=v;ed.guides.edit(next)
			"section":
				var c:=Vector2i(p.round()).clamp(Vector2i.ZERO,Vector2i(ed.map.width-1,ed.map.height-1))
				ed._section._edit_coordinate(c[axis],("Start" if index==0 else "End")+("X" if axis==0 else "Y"))
			"rect","ellipse":
				var ui=ed.selection_ui;var dir:Vector2i=ui.DIRECTIONS[index];var r:Rect2i=ui.rect
				var lo:=r.position;var hi:=r.end
				if dir[axis]<0:lo[axis]=mini(roundi(v),hi[axis]-1)
				elif dir[axis]>0:hi[axis]=maxi(roundi(v),lo[axis]+1)
				r=Rect2i(lo,hi-lo).intersection(Rect2i(0,0,ed.map.width,ed.map.height))
				ed.apply_selection(preload("selection_shape.gd").raster(Vector2i(ed.map.width,ed.map.height),r,target=="ellipse",ui.corner_radius if ui.rounded and target=="rect" else 0,ui.antialias),"選択枠の座標")
				ui.rect=r
			"gradient":gradient_points[index]=p
			_:
				var tr=ed.transform_tools
				if tr.active:
					if active_id=="handles":
						tr.held=index;tr.update_drag(ed,p,false,false)
					elif index==8:tr.pivot=p
					elif index>=4:
						var j:=index-4;var delta:Vector2=p-list[index];tr.quad[j]+=delta;tr.quad[(j+1)%4]+=delta
					else:tr.quad[index]=p
					tr.preview(ed)
	refresh()

func apply_gradient() -> void:
	if gradient_points.size()!=2:return
	var tool=ed.paint_input.extra
	if tool.press(ed,"gradient",Vector2i(gradient_points[0].floor()),gradient_points[0],false):
		tool.move(ed,Vector2i(gradient_points[1].floor()),gradient_points[1],false);tool.release(ed)

var pending:=false
func later() -> void:
	if pending:return
	pending=true
	call_deferred("after_event")

func after_event() -> void:
	pending=false
	if not is_instance_valid(ed) or not ed.is_inside_tree() or ed.map==null:return
	if target=="guides" and ed.guides.index>=0:index=ed.guides.index
	if target=="section" and ed._section.is_moving_endpoint():index=0 if ed._section._moving_end=="start" else 1
	refresh()

func sync_document() -> void:
	if ed==null or not is_instance_valid(tip) or doc==ed.map:return
	doc=ed.map;dragging=false;gradient_points.clear();mark="";tip.hide();iso_guide=-1

func input(e:InputEvent) -> bool:
	if ed==null or not is_instance_valid(tip) or ed.map==null or ed.mode!="height":return false
	sync_document()
	if e is InputEventKey:
		if e.keycode==options.slow_key:fine=e.pressed;return dragging
		if e.keycode==options.bypass_key:bypass=e.pressed;return dragging
		if not e.pressed or ed.get_viewport().gui_get_focus_owner() is LineEdit:return false
		if e.keycode not in [KEY_TAB,KEY_LEFT,KEY_RIGHT,KEY_UP,KEY_DOWN,KEY_PAGEUP,KEY_PAGEDOWN]:return false
		var list:=points()
		if list.is_empty() or not is_instance_valid(panel) or not panel.visible or e.ctrl_pressed and e.keycode in [KEY_PAGEUP,KEY_PAGEDOWN]:
			if options.plane and ed.view_mode=="iso" and e.keycode in [KEY_PAGEUP,KEY_PAGEDOWN]:
				options.plane_height=clampi(plane_height(ed)+(1 if e.keycode==KEY_PAGEUP else -1)*(10 if e.shift_pressed else 1),0,255);store_options();return true
			return false
		index=clampi(index,0,list.size()-1)
		if e.keycode==KEY_TAB:pick(posmod(index+(-1 if e.shift_pressed else 1),list.size()));return true
		var amount:=10. if e.shift_pressed else .1 if e.alt_pressed else 1.
		if e.keycode in [KEY_PAGEUP,KEY_PAGEDOWN]:
			edit("h_absolute",height_at(list[index],index)+(1 if e.keycode==KEY_PAGEUP else -1)*(10 if e.shift_pressed else 1));return true
		var axis:=0 if e.keycode in [KEY_LEFT,KEY_RIGHT] else 1
		edit("x" if axis==0 else "y",list[index][axis]+amount*(-1 if e.keycode in [KEY_LEFT,KEY_UP] else 1));return true
	if not e is InputEventMouse:return false
	pointer=e.position
	if iso_guide>=0 and e is InputEventMouseButton and e.button_index==MOUSE_BUTTON_LEFT and not e.pressed:
		var next:Array=ed.guides.items().duplicate(true)
		ed.docs[ed.doc_i].guides=guide_start
		ed.guides.edit(next)
		iso_guide=-1
		ed.guides.queue_redraw()
		return true
	var inside:bool=ed._map_space.get_global_rect().has_point(pointer) and not (ed.minimap.is_visible_in_tree() and ed.minimap.get_global_rect().has_point(pointer))
	if not inside:
		tip.hide()
		if e is InputEventMouseButton and not e.pressed:dragging=false;mark=""
		return false
	if ed.split_view.enabled and ed.split_view.kind_at(pointer)=="":tip.hide();return false
	if active_id not in ["path","rect","ellipse","move","gradient"] and active_id not in ed.transform_tools.IDS and not ed._section.is_visible_in_tree():tip.hide();return false
	if e is InputEventMouseButton and e.button_index==MOUSE_BUTTON_LEFT and e.pressed and target in ["section","rect","ellipse","gradient"]:
		var existing:=points()
		for j in existing.size():
			var pane=ed.split_view.pane(ed.split_view.kind_at(pointer)) if ed.split_view.enabled else null
			var pt:Vector2=ed.screen_at_ground(existing[j]) if pane==null else pane.global_position+pane.project_ground(existing[j])
			if pt.distance_to(pointer)<=9:index=j;break
	var plane:bool=options.plane_snap and options.plane and ed.view.show_grid and not bypass and not e.ctrl_pressed
	var p:=coordinates(pointer,plane)
	if target=="guides" and (ed.split_view.kind_at(pointer)=="iso" or not ed.split_view.enabled and ed.view_mode=="iso"):
		if e is InputEventMouseButton and e.button_index==MOUSE_BUTTON_LEFT:
			if e.pressed:
				var picked:int=ed.guides.hit_guide(pointer)
				if picked>=0:
					ed.split_view.activate_at(pointer)
					index=picked;iso_guide=picked;guide_start=ed.guides.items().duplicate(true)
					raw_previous=p;filtered=p
					var g:Array=guide_start[picked]
					filtered[int(g[0])]=g[1]
					return true
		elif e is InputEventMouseMotion and iso_guide>=0:
			filtered+=(p-raw_previous)*(.1 if fine or e.shift_pressed else 1.);raw_previous=p
			var g:Array=ed.guides.items()[iso_guide];g[1]=snap(filtered,p,[],[],.3,bypass or e.ctrl_pressed)[int(g[0])]
			ed.guides.queue_redraw()
			later();return true
	if e is InputEventMouseButton and e.button_index==MOUSE_BUTTON_LEFT and e.pressed:
		anchor=p;raw_previous=p;filtered=p;dragging=true
		if target=="gradient":gradient_points=PackedVector2Array([p,p])
	if dragging and (e is InputEventMouseMotion or e is InputEventMouseButton):
		var incremental:=p-raw_previous
		var slow:bool=fine or (e.shift_pressed and (active_id in ["move","gradient"] or ed._section.is_moving_endpoint()) and not e.ctrl_pressed)
		filtered+=incremental*(.1 if slow else 1.);raw_previous=p
		var other:=points()
		var held:int=ed.path_tool.held if target=="path" else index
		if held>=0 and held<other.size():other.remove_at(held)
		var zoom:float=ed.split_view.zoom_for(ed.split_view.kind_at(pointer)) if ed.split_view.enabled else ed.camera.zoom.x
		grid_pitch=float(options.interval) if ed.view.show_grid and ed.view_mode=="iso" else 1.
		var result:=snap(filtered,anchor,other,ed.guides.items(),minf(grid_pitch*.72,8./(ed.TOP_CELL*zoom)),bypass or e.ctrl_pressed)
		grid_pitch=1.
		if plane and not bypass and not e.ctrl_pressed and mark=="":mark="高さの面"
		if mark!="" or slow or filtered.distance_to(p)>.0001 or plane:
			var pane=ed.split_view.pane(ed.split_view.kind_at(pointer)) if ed.split_view.enabled else null
			e.position=ed.screen_at_ground(result) if pane==null else pane.global_position+pane.project_ground(result)
		p=result;snap_point=result
		if target=="gradient" and gradient_points.size()==2:
			gradient_points[1]=p
			if e is InputEventMouseButton and e.pressed:gradient_points[0]=p
		if e is InputEventMouseButton and not e.pressed:dragging=false
	var near:=dragging
	if not near:
		mark=""
		for q:Vector2 in points():
			var pane=ed.split_view.pane(ed.split_view.kind_at(pointer)) if ed.split_view.enabled else null
			var where:Vector2=ed.screen_at_ground(q) if pane==null else pane.global_position+pane.project_ground(q)
			if where.distance_to(pointer)<10:near=true;p=q;break
	tip.visible=options.labels and near
	if tip.visible:
		var c:=Vector2i(p.floor()).clamp(Vector2i.ZERO,Vector2i(ed.map.width-1,ed.map.height-1))
		var h:int=ed.map.h_at(c)
		if target=="path":
			var ps:=points();var selected:=int(ed.path_tool.held) if dragging else ps.find(p)
			if selected>=0 and selected<ps.size():h=roundi(height_at(p,selected))
		tip.text="X %.1f　Y %.1f　高さ %+d〔%d〕 %s"%[p.x,p.y,h-ed._height_ui.sea_level(),h,mark]
		tip.position=pointer+Vector2(16,17)
	if dragging or e is InputEventMouseButton:later()
	return false

func draw_marker(node:Node2D,pane) -> void:
	if not dragging or mark=="":return
	var p:Vector2=pane.project_ground(snap_point) if pane!=null else ed._g(snap_point.x,snap_point.y)
	if options.plane and options.plane_snap:
		p=pane.project(snap_point,plane_height(ed)) if pane!=null else ed.to_screen(snap_point.x,snap_point.y,plane_height(ed))
	var scale:float=1. if pane!=null else 1./ed.camera.zoom.x
	node.draw_line(p-Vector2.RIGHT*8*scale,p+Vector2.RIGHT*8*scale,Color.GOLD,scale)
	node.draw_line(p-Vector2.DOWN*8*scale,p+Vector2.DOWN*8*scale,Color.GOLD,scale)
