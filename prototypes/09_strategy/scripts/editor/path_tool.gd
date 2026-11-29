extends RefCounted
const TOOL_IDS := ["path", "path_height", "path_terrain"]
const TERRAIN_HINT := "地図に点を2つ以上置きます。ドラッグで道筋を曲げ、Enterで片幅を決めます。幅の内側に描画中の地形を塗ります。"
const HEIGHT_HINT := "地図に点を2つ以上置きます。ドラッグで曲げ、Enterで高さ曲線を開きます。"
const Model:=preload("path_model.gd")
const Edit:=preload("path_editing.gd")
const RoadOverlay:=preload("path_road_overlay.gd")
const SelectionProjection:=preload("selection_projection.gd")
var segment_index:=-1
var profile_window:Window
var last_brush:="brush"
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
var _geometry:Array[Dictionary]=[]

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
	rows.select_mode=ItemList.SELECT_MULTI
	rows.allow_rmb_select=true
	rows.multi_selected.connect(func(i,on):
		if on:selected=i;line_index=0;held=-1;name_box.text=active().name;ed._overlay.queue_redraw())
	rows.item_clicked.connect(func(i,_pos,button):
		if button==MOUSE_BUTTON_RIGHT:selected=i;popup_actions())
	var row:=HFlowContainer.new()
	panel.add_child(row)
	for label in ["新規","複製","削除","表示","選択範囲に","つなぐ"]: row.add_child(ed._button(label,command.bind(label)))
	panel.visibility_changed.connect(refresh)
	refresh()

func refresh() -> void:
	if not ed: return
	_geometry.clear()
	rows.clear()
	for path in paths():
		var image:=Image.create_empty(24,24,false,Image.FORMAT_RGBA8)
		for line in path.lines:
			var pts:PackedVector2Array=geometry(line).curve.get_baked_points()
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

# 地形の道は片幅の曲線と塗った結果を一つの履歴で復元する。
func restore_terrain_road(ref:WeakRef, saved_paths:Array, layers:Array[Dictionary], index:int, dirty_area:Rect2i) -> void:
	restore(ref,saved_paths)
	ed.layer_stack._structure(ed,layers,index,dirty_area,true)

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
	if action=="つなぐ":edit_action(action);return
	var old:=paths().duplicate(true)
	var path:=active()
	if action=="新規" or action=="選択範囲をパスに":
		paths().append({"name":"パス %d"%(paths().size()+1),"visible":true,"lines":Model.from_selection(ed.edit_selection()) if action=="選択範囲をパスに" else []})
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
	if ed.mode=="terrain":return
	if active().is_empty() or line_index<0 or line_index>=active().lines.size():return
	var line:Dictionary=active().lines[line_index]
	if held<0 or held>=line.nodes.size():return
	var old:=paths().duplicate(true)
	var shape=Model.profile(line,func(p):return ed.map.h_at(Vector2i(p.floor())),relative)
	var limits := Model.height_range(line,relative)
	var normalized := inverse_lerp(limits.x,limits.y,clampf(value,limits.x,limits.y)) if limits.x != limits.y else 0.0
	Model.profile_point(shape,Model.station(line,held),normalized)
	line["relative_height" if relative else "absolute_height"]=shape.to_dict()
	finish(old)

func current_line() -> Dictionary:
	if active().is_empty() or active().lines.is_empty():return {"pattern":next_pattern}
	return active().lines[clampi(line_index,0,active().lines.size()-1)]

func set_pattern(key:String,value) -> void:
	set_pattern_options({key:value})

# 道筋を選び直したとき、土台と波形をまとめて一度で元に戻せるようにする。
func set_pattern_options(values: Dictionary) -> void:
	var old:=paths().duplicate(true)
	var line:=current_line()
	var config:Dictionary=line.get("pattern",{}).merged(values,true)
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
	if ed.mode == "terrain":
		var tool = ed.tools[ed._tool_numbers.tool_terrain]
		tool.paint_engine.begin()
		ed.begin_edit()
		var terrain:String="unset" if tool.erasing else tool.current
		tool.paint_engine.stroke_path(ed, active().get("lines", []), terrain, ed.brush_diameter,tool.erasing)
		ed.end_edit("地形でパスをなぞる")
		return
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

# 専用道具から、新規の作図と選択中のパスの縦断編集を続けて行う。
func height_controls(box: Container) -> void:
	box.add_child(ed.make_note(TERRAIN_HINT if ed.mode=="terrain" else HEIGHT_HINT))
	box.add_child(ed._button("幅を決めて地形を塗る" if ed.mode=="terrain" else "高さを決める", open_height_profile))
	box.add_child(ed._button("別のパスを描く", command.bind("新規")))
	var wave_button := CheckButton.new()
	wave_button.text = "地図上の波形"
	wave_button.tooltip_text = "ベジェ、直線、サイン波、コサイン波、三角波などで道筋を作ります。"
	box.add_child(wave_button)
	var settings := VBoxContainer.new()
	box.add_child(settings)
	wave_button.toggled.connect(func(on: bool):
		for child in settings.get_children():
			settings.remove_child(child)
			child.queue_free()
		if on: preload("path_pattern.gd").controls(self,settings,true))

# 作図途中なら操作を案内し、線があれば従来の高さ曲線を開く。
func open_height_profile() -> void:
	var lines: Array = active().get("lines", [])
	if line_index < 0 and not lines.is_empty():
		line_index = lines.size() - 1
	if current_line().get("nodes", []).size() < 2:
		ed._message(TERRAIN_HINT if ed.mode=="terrain" else HEIGHT_HINT)
		return
	if ed.mode=="terrain":
		if ed._height_ui.palette.selected.is_empty():
			ed._message("パレットに地形を追加してください");return
		preload("path_carve.gd").show_for(ed,true)
	else: use_path("高さを決める")

func controls(box: Container) -> void:
	box.add_child(ed.make_label("このパスで…"))
	var uses:=HFlowContainer.new();box.add_child(uses)
	for title in available_uses():uses.add_child(ed._button(title,use_path.bind(title)))
	var edits:=HFlowContainer.new();box.add_child(edits)
	for title in Edit.OPERATIONS:edits.add_child(ed._button(title,edit_action.bind(title)))
	preload("path_pattern.gd").controls(self,box)
	if ed.mode!="terrain": _node_height_controls(box)
	var mode:=OptionButton.new()
	for label in ["作る","直す（Ctrl）","動かす（Alt）"]: mode.add_item(label)
	mode.select(tool_mode)
	mode.item_selected.connect(func(i): tool_mode=i)
	box.add_child(mode)
	box.add_child(ed.make_note("点を置いて引くと曲線。Ctrl＋始点で閉じ、Enterで確定。"))

# 地形の描画では標高や彫刻の項目を出さず、選択と地形でのなぞりを使う。
func available_uses() -> Array:
	return ["選択範囲にする","なぞって描く"] if ed.mode=="terrain" else Edit.USES

# 点の高さ指定は高さモードの道具欄から開く。
func _node_height_controls(box:Container) -> void:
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

# 描画中の全線から、画面上で一番近い点・取っ手を拾う。Enterで線を終えた後も選べる。
func visible_control_at(pos:Vector2, project:Callable) -> Vector3i:
	var path:=active()
	var best:=Vector3i(-1,-1,0)
	var best_distance:=81.0
	if not path.get("visible",false):return best
	for i in path.lines.size():
		var line:Dictionary=path.lines[i]
		var hit:Vector2i=ed.tool_cursor.path_hit(line,pos,project,true)
		if hit.x<0:continue
		var point:=Model.point(line.nodes[hit.x]) if hit.y==0 else Model.grip(line,hit.x,hit.y)
		var distance:=pos.distance_squared_to(project.call(point))
		if distance<best_distance or (distance==best_distance and i==line_index):
			best_distance=distance
			best=Vector3i(i,hit.x,hit.y)
	return best

func pointer(event: InputEvent) -> bool:
	if event is InputEventKey:
		if event.pressed and not event.echo and event.keycode==KEY_DELETE:
			edit_action("点を消す");return true
		if event.pressed and event.keycode in [KEY_ENTER,KEY_KP_ENTER]:
			if ed._height_ui.selected_id in ["path_height","path_terrain"]:
				if not event.echo: open_height_profile()
				return true
			line_index=-1
			return true
		return false
	if not event is InputEventMouse: return false
	var world:Vector2=ed.get_canvas_transform().affine_inverse()*event.position
	var cell:Vector2i=ed.ground_cell_at(world)
	var p:Vector2=preload("free_selection.gd")._ground_point(ed,event.position,cell) if ed.map.in_bounds(cell) else ed.to_map(world)
	if event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_RIGHT and event.pressed:
		var control:=visible_control_at(event.position,ed.screen_at_ground)
		if control.x>=0:line_index=control.x
		held=control.y;axis_handle=control.z
		var l:=current_line()
		if l.has("nodes"):
			segment_index=Edit.segment(l,p)
		popup_actions();return true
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
		var cursor=ed.tool_cursor
		if event.ctrl_pressed and not event.shift_pressed and line_index>=0 and line_index<path.lines.size() and held>=0 and held in [0,path.lines[line_index].nodes.size()-1]:
			for pi in paths().size():
				if not paths()[pi].visible:continue
				for li in paths()[pi].lines.size():
					if pi==selected and li==line_index:continue
					var other:Dictionary=paths()[pi].lines[li]
					var end:Vector2i=cursor.path_hit(other,event.position,ed.screen_at_ground,false)
					if end.x>=0 and end.x in [0,other.nodes.size()-1] and Edit.join(self,selected,line_index,held,pi,li,end.x):
						finish(before);return true
		var control:=visible_control_at(event.position,ed.screen_at_ground)
		if control.x>=0:line_index=control.x
		elif path.lines.is_empty() or line_index<0:
			path.lines.append({"closed":false,"nodes":[],"pattern":next_pattern.duplicate(true)})
			line_index=path.lines.size()-1
		line_index=clampi(line_index,0,path.lines.size()-1)
		var line:Dictionary=path.lines[line_index]
		held=control.y;axis_handle=control.z
		var pane=ed.split_view.pane(ed.split_view.active) if ed.split_view.enabled else null
		var near_line:bool=line.nodes.size()>1 and on_line(line,event.position,pane)
		segment_index=Edit.segment(line,p) if near_line else -1
		if held>=0:ed.precision.edit_side=axis_handle
		last=p
		if event.alt_pressed or tool_mode==2: drag="path"
		elif event.ctrl_pressed and event.shift_pressed:edit_action("点を消す" if held>=0 else "線を消す")
		elif event.ctrl_pressed and held==0 and axis_handle==0 and line.nodes.size()>=3: line.closed=true; finish(before)
		elif held>=0: drag="node" if axis_handle==0 else "handle"
		elif event.ctrl_pressed or tool_mode==1 or near_line: Model.split(line,p); finish(before)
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
				if event.shift_pressed or drag=="new" or n.size()>6 and n[6] in ["なめらか","左右対称"]:
					var other:=6-axis_handle
					var paired:Vector2=-delta.normalized()*Vector2(n[other],n[other+1]).length() if n.size()>6 and n[6]=="なめらか" else -delta
					n[other]=paired.x;n[other+1]=paired.y
		last=p
		ed._overlay.queue_redraw()
		return true
	return false

# 地図・断面・カーソルで焼き直した曲線を共有する。点や取っ手の直接編集も検出する。
func geometry(line:Dictionary) -> Dictionary:
	var entry:Dictionary={}
	for saved in _geometry:
		if is_same(saved.line,line):
			entry=saved
			break
	if entry.is_empty():
		entry={"line":line}
		_geometry.append(entry)
	var key:=[line.nodes,line.closed,line.get("pattern",{})]
	if entry.get("key",[])!=key:
		entry.key=key.duplicate(true)
		entry.curve=Model.curve(line)
		entry.projections={}
		entry.erase("section_cells")
	return entry

# 同じ地面と視点なら、線を描く時と線の挿入位置を探す時に同じ画面座標を使う。
func projected_line(line:Dictionary,pane) -> Dictionary:
	var entry:=geometry(line)
	var canvas=ed if pane==null else pane
	var key:=[ed.map,ed.revision,canvas.view_mode]
	if pane==null:
		key.append_array([ed.overview.visible,ed.view.patch_count])
		if ed.view.has_method("terrain_rect_changed"):key.append(ed.view.renderer.bounds)
	else:
		key.append_array([pane.size,pane._world_center,pane.zoom_value])
	var projected:Dictionary=entry.projections.get(canvas,{})
	if projected.get("key",[])==key:return projected
	var points:=PackedVector2Array()
	var offsets:=PackedFloat64Array()
	var ground_points:PackedVector2Array=entry.curve.get_baked_points()
	var blocks:Array[Rect2]=[]
	var rect:=Rect2()
	for p:Vector2 in ground_points:
		var q:Vector2=canvas._g(p.x,p.y)
		var i:=points.size()
		if i==0:rect=Rect2(q,Vector2.ZERO)
		else:
			if (i-1)%32==0:rect=Rect2(points[i-1],Vector2.ZERO)
			rect=rect.expand(q)
			if i%32==0:blocks.append(rect)
		points.append(q)
		offsets.append(0. if i==0 else offsets[i-1]+p.distance_to(ground_points[i-1]))
	if points.size()>1 and (points.size()-1)%32!=0:blocks.append(rect)
	projected={"key":key,"points":points,"blocks":blocks,"offsets":offsets}
	entry.projections[canvas]=projected
	return projected

# 32区間ごとの枠で遠い線を除く。描かれた線までの距離の二乗と地図上の弧長を返す。
func _line_hit(projected:Dictionary,local_point:Vector2,reach:float) -> Vector2:
	var points:PackedVector2Array=projected.points
	var offsets:PackedFloat64Array=projected.offsets
	var hit:=Vector2(reach*reach,-1.)
	for block in projected.blocks.size():
		var bounds:Rect2=projected.blocks[block]
		if not bounds.grow(reach).has_point(local_point):continue
		for i in range(block*32+1,mini((block+1)*32+1,points.size())):
			var a:=points[i-1]
			var delta:=points[i]-a
			if delta==Vector2.ZERO:continue
			var fraction:=clampf((local_point-a).dot(delta)/delta.length_squared(),0.,1.)
			var d:=local_point.distance_squared_to(a+fraction*delta)
			if d<=hit.x:
				hit=Vector2(d,lerpf(offsets[i-1],offsets[i],fraction))
	return hit

# 曲線の挿入判定は、どちらの表示面でも画面上で6ピクセル。
func on_line(line:Dictionary,screen:Vector2,pane) -> bool:
	var at:Vector2=screen-pane.global_position if pane!=null else ed.get_canvas_transform().affine_inverse()*screen
	var reach:float=6. if pane!=null else 6./ed.get_canvas_transform().get_scale().x
	return _line_hit(projected_line(line,pane),at,reach).y>=0.

# 地図に描いた中心線は画面上の距離で拾い、道路内は地表に戻して弧長を測る。
# 単画面は地図の描画座標、分割画面は各表示面の左上からの座標を受ける。
func pick_profile_station(local_point:Vector2,projection=null) -> bool:
	if not is_instance_valid(profile_window) or not profile_window.visible:return false
	var tracks=profile_window.tracks_panel
	if not is_instance_valid(tracks) or tracks.section_shown:return false
	var line:Dictionary=profile_window.selected_line()
	if line.is_empty() or not active().get("visible",false):return false
	var curve:Curve2D=geometry(line).curve
	var length:=curve.get_baked_length()
	if length<.01:return false
	var unit:float=1./ed.camera.zoom.x if projection==null else 1.
	var hit:=_line_hit(projected_line(line,projection),local_point,6.*unit)
	var offset:=hit.y
	if offset<0. or hit.x>unit*unit:
		var ground:=Vector2(-1,-1)
		if projection!=null:
			ground=projection.ground(local_point)
		else:
			var cell:Vector2i=ed.ground_cell_at(local_point)
			if ed.map.in_bounds(cell):
				ground=SelectionProjection.ground_point(ed,ed.get_canvas_transform()*local_point,cell)
		if ed.map.in_bounds(Vector2i(ground.floor())):
			var along:=curve.get_closest_offset(ground)
			var measure:Vector2=profile_window.sample_road_measures(along/length,profile_window.track_range("width"),Vector2.ZERO)
			if ground.distance_to(curve.sample_baked(along))<=measure.x:offset=along
	if offset<0.:return false
	tracks.charts[tracks.active_id].precision.hover.hide()
	tracks.select_station(clampf(offset/length,0.,1.))
	return true

func draw(node: Node2D, projection=null) -> void:
	var canvas=ed if projection==null else projection
	if not ed: return
	for path in paths():
		if not path.visible: continue
		for line in path.lines:
			var projected:=projected_line(line,projection)
			var pts:PackedVector2Array=projected.points
			var editing:bool=is_instance_valid(profile_window) and profile_window.visible and is_same(path,active()) and is_same(line,current_line())
			var tracks=profile_window.tracks_panel if editing else null
			var unit:float=1./canvas.camera.zoom.x
			if pts.size()>1: node.draw_polyline(pts,Color("#60d2e3"),1.5/canvas.camera.zoom.x,true)
			if is_instance_valid(tracks) and not tracks.section_shown and tracks.active_id in ["width","soft"]:
				RoadOverlay.draw(node,canvas,projected,geometry(line).curve,line.closed,profile_window,unit)
			if editing and not profile_window.terrain_path:
				var curve:Curve2D=geometry(line).curve
				for i in line.nodes.size():
					var point:=Model.point(line.nodes[i])
					var height:=roundi(profile_window.sample_profile_height(Model.station(line,i,curve),profile_window.level_at(point)))
					var pos:Vector2=canvas._g(point.x,point.y)+Vector2(4,-5)/canvas.camera.zoom.x
					node.draw_string(ThemeDB.fallback_font,pos,str(clampi(height,0,255)),HORIZONTAL_ALIGNMENT_LEFT,-1,maxi(10,roundi(16/canvas.camera.zoom.x)),Color.GOLD)
			if ed._height_ui.selected_id in TOOL_IDS and path==active():
				for i in line.nodes.size():
					var n:Array=line.nodes[i]
					var p:=Model.point(n)
					var center:Vector2=canvas._g(p.x,p.y)
					node.draw_circle(center,3/canvas.camera.zoom.x,Color.WHITE)
					for k in [2,4]:
						var grip:=Model.grip(line,i,k)
						var end:Vector2=canvas._g(grip.x,grip.y)
						node.draw_line(center,end,Color.LIGHT_BLUE,1)
						node.draw_circle(end,2/canvas.camera.zoom.x,Color.LIGHT_BLUE)

			if is_instance_valid(tracks) and tracks.station >= 0:
				var curve: Curve2D = geometry(line).curve
				var point := curve.sample_baked(curve.get_baked_length()*tracks.station)
				var position: Vector2 = canvas._g(point.x, point.y)
				node.draw_circle(position, 6*unit, Color("#171c20"), true, -1, true)
				node.draw_arc(position, 6*unit, 0, TAU, 24, tracks.active_color(), 2*unit, true)
				node.draw_circle(position, 2*unit, Color.WHITE)

# 曲線上の位置が動いたら、地形の再合成をせず両方の地図の印だけ更新する。
func refresh_profile_marker() -> void:
	if not is_instance_valid(ed): return
	ed._overlay.queue_redraw()
	if ed.split_view.enabled:
		for kind in ["top","iso"]:
			ed.split_view.pane(kind)._marks.queue_redraw()

func edit_action(title:String) -> void:
	if active().is_empty():return
	if title in ["複製","削除"]:command(title);return
	if title=="ふつうのパスにする":freeze_pattern();return
	if title=="名前を変更":
		var dialog:=ConfirmationDialog.new();dialog.title=title
		var field:=LineEdit.new();field.text=active().name;dialog.add_child(field)
		dialog.confirmed.connect(func():
			var old:=paths().duplicate(true);active().name=field.text;finish(old);dialog.queue_free())
		dialog.canceled.connect(dialog.queue_free);ed.add_child(dialog);dialog.popup_centered();field.grab_focus();return
	var l:=current_line()
	if not l.has("nodes"):return
	var old:=paths().duplicate(true)
	match title:
		"つなぐ":
			var chosen:=rows.get_selected_items()
			if chosen.size()==2:Edit.nearest_join(self,chosen[0],chosen[1])
			elif not Edit.nearest_join(self,selected,selected):ed._message("一覧で2本をCtrl＋クリックして選びます")
		"閉じる・開く":
			if l.nodes.size()>1:l.closed=not l.closed
		"向きを逆に":Edit.reverse(l);held=l.nodes.size()-1-held if held>=0 else -1
		"線を消す":Edit.cut(active(),line_index,segment_index if segment_index>=0 else held,false)
		"点で分ける":Edit.cut(active(),line_index,held,true)
		"点を消す":
			if held>=0 and held<l.nodes.size():
				l.nodes.remove_at(held);held=-1
				if l.nodes.is_empty():active().lines.remove_at(line_index);line_index=0
				elif l.nodes.size()<3:l.closed=false
		"なめらか","角","左右対称":
			if held>=0 and held<l.nodes.size():
				var n:Array=l.nodes[held]
				if n.size()==6:n.append(title)
				else:n[6]=title
				if title!="角":
					var a:=Model.grip(l,held,2)-Model.point(n);var b:=Model.grip(l,held,4)-Model.point(n)
					var direction:Vector2=b.normalized() if b.length()>0 else -a.normalized()
					if direction==Vector2.ZERO and l.nodes.size()>1:direction=(Model.point(l.nodes[mini(held+1,l.nodes.size()-1)])-Model.point(l.nodes[maxi(held-1,0)])).normalized()
					b=direction*maxf(1,b.length());a=-direction*(b.length() if title=="左右対称" else maxf(1,a.length()))
					n[2]=a.x;n[3]=a.y;n[4]=b.x;n[5]=b.y
	finish(old)

func popup_actions() -> void:
	var menu := PopupMenu.new()
	menu.name = "PathActions"
	ed._ui.add_child(menu)
	for title in available_uses():menu.add_item(title)
	menu.add_separator()
	for title in Edit.OPERATIONS:menu.add_item(title)
	menu.index_pressed.connect(func(i):
		var title:=menu.get_item_text(i)
		if title in Edit.USES:use_path(title)
		else:edit_action(title))
	menu.popup_hide.connect(menu.queue_free)
	menu.position = Vector2i(ed._ui.get_viewport().get_mouse_position()) if menu.is_embedded() else DisplayServer.mouse_get_position()
	menu.popup()

func use_path(title:String) -> void:
	if title not in available_uses():return
	if active().is_empty() or active().lines.is_empty():
		ed._message("地図に点を置いてパスを作るか、一覧でパスを選びます");return
	if title in ["高さを決める","彫る/盛る"]:
		preload("path_carve.gd").show_for(ed,title=="高さを決める");return
	var dialog:=ConfirmationDialog.new();dialog.title=title
	dialog.dialog_text="「%s」を選択範囲にします"%active().name if title=="選択範囲にする" else "「%s」を選んだ筆でなぞります"%active().name
	var picker: OptionButton
	if title=="なぞって描く" and ed.mode!="terrain":
		picker = OptionButton.new()
		for id in ["brush","pencil","ink","airbrush","eraser"]+ed.more_paint.IDS:
			picker.add_item(ed._height_ui.Catalog.NAMES[id]);picker.set_item_metadata(picker.item_count-1,id)
			if id==last_brush:picker.select(picker.item_count-1)
		dialog.add_child(picker)
	if title=="なぞって描く" and ed.mode=="terrain":
		var panel:=VBoxContainer.new()
		dialog.dialog_text=""
		dialog.add_child(panel)
		ed._height_ui.add_target_cube(panel)
		panel.add_child(ed.make_label("「%s」を選んだ筆でなぞります"%active().name))
		var engine = ed.tools[ed._tool_numbers.tool_terrain].paint_engine
		var cells: Array[Vector2i] = engine.path_cells(ed, active().lines, ed.brush_diameter)
		ed._height_ui.surface_preview.set_cells(ed, cells)
		dialog.tree_exiting.connect(ed._height_ui.surface_preview.clear_cells.bind(ed))
	dialog.confirmed.connect(func():
		if title=="選択範囲にする":command("選択範囲に")
		elif ed.mode=="terrain":stroke_path()
		else:
			var original:String=ed._height_ui.selected_id
			ed._height_ui.select_tool(picker.get_item_metadata(picker.selected));stroke_path();ed._height_ui.select_tool(original)
		dialog.queue_free())
	dialog.canceled.connect(dialog.queue_free);ed.add_child(dialog);dialog.popup_centered()
