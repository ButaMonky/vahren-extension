extends RefCounted
var ed
var list:=ItemList.new()
var name_field:=LineEdit.new()
var panel:=VBoxContainer.new()
enum Boundary { TERRAIN, CATEGORY, HEIGHT }
var boundary_by_mode := {"terrain": Boundary.TERRAIN, "height": Boundary.HEIGHT}
var strength:=0.85
var pins:Array[Vector2i]=[]
var contour:=PackedVector2Array()
var closed:=false
var held:=-1
var brush
var mask_gpu:=preload("quick_mask_texture.gd").new()
var previous_bounds:=Rect2i()
var before:EditorSelectionMask
var last:=Vector2.ZERO
var quick_button:CheckButton
var current_doc:WeakRef
var floating:Dictionary={}

func setup(editor,tabs) -> void:
	ed=editor
	panel.name="チャンネル"
	tabs.add_child(panel)
	var help: Label = ed.make_note("いまの選択範囲に名前を付けて保存できます。保存した範囲は、あとから呼び出したり、今の選択に足したり引いたりできます。")
	help.custom_minimum_size.x = 0
	panel.add_child(help)
	panel.add_child(list)
	list.size_flags_vertical=Control.SIZE_EXPAND_FILL
	panel.add_child(name_field)
	name_field.placeholder_text="チャンネル名"
	var row:=HFlowContainer.new()
	panel.add_child(row)
	for label in ["保存","置き換え","加算","減算","交差","複製","削除"]: row.add_child(ed._button(label,channel.bind(label)))
	panel.visibility_changed.connect(refresh)
	quick_button=CheckButton.new()
	quick_button.text="クイックマスク"
	quick_button.tooltip_text = ed._height_ui.Catalog.hint(quick_button.text, ed._height_ui.Catalog.menu_key(quick_button.text, ed.mode))
	ed._height_ui._left.add_child(quick_button)
	quick_button.pressed.connect(toggle)
	refresh()

func refresh() -> void:
	if not ed or ed.doc_i<0:return
	if not current_doc or current_doc.get_ref()!=ed.docs[ed.doc_i]:
		pins.clear(); contour.clear(); held=-1; closed=false; before=null; floating={}
		current_doc=weakref(ed.docs[ed.doc_i])
	var index:=list.get_selected_items()
	list.clear()
	for c in ed.docs[ed.doc_i].channels:list.add_item(c.name)
	if list.item_count:list.select(clampi(index[0] if index.size() else 0,0,list.item_count-1))
	if quick_button:quick_button.set_pressed_no_signal(quick())

func quick() -> bool:
	return ed!=null and ed.doc_i>=0 and ed.docs[ed.doc_i].quick_mask

func toggle() -> void:
	if ed.doc_i<0:return
	ed.docs[ed.doc_i].quick_mask=not quick()
	if quick():mask_gpu.sync(ed.selection_mask)
	ed._message("クイックマスク "+("オン" if quick() else "オフ"))
	ed._overlay.queue_redraw()
	ed._height_ui.refresh_paint_values()
	refresh()

func channel(action: String) -> void:
	if ed.doc_i<0:return
	var doc=ed.docs[ed.doc_i]
	var index:=list.get_selected_items()
	var items:Array=doc.channels.duplicate(true)
	var k:=index[0] if index.size() else 0
	if action=="保存":
		var label:=name_field.text.strip_edges()
		items.append({"name":label if label!="" else "チャンネル %d"%(items.size()+1),"size":[ed.map.width,ed.map.height],"weights":Marshalls.raw_to_base64(ed.selection_mask.values.to_byte_array())})
	elif items.is_empty():return
	elif action=="削除":items.remove_at(k)
	elif action=="複製":
		var copy:Dictionary=items[k].duplicate(true)
		copy.name+=" のコピー"
		items.insert(k+1,copy)
	else:
		var entry:Dictionary=items[k]
		var weights:=Marshalls.base64_to_raw(entry.weights).to_float32_array()
		var size:=Vector2i(entry.size[0],entry.size[1])
		if weights.size()!=size.x*size.y:return
		var restored:=EditorSelectionMask.new(Vector2i(ed.map.width,ed.map.height))
		for y in mini(size.y,restored.dimensions.y):
			for x in mini(size.x,restored.dimensions.x):restored.set_value(Vector2i(x,y),weights[y*size.x+x])
		var next:EditorSelectionMask=ed.selection_mask.copy()
		next.combine(restored,{"置き換え":"replace","加算":"add","減算":"subtract","交差":"intersect"}[action])
		ed.apply_selection(next,"チャンネルから選択")
		return
	var ref:=weakref(doc) as WeakRef
	var old:Array=doc.channels
	channels_set(ref,items)
	ed.push_custom("チャンネル",channels_set.bind(ref,old),channels_set.bind(ref,items))

func channels_set(ref: WeakRef,items: Array) -> void:
	var doc=ref.get_ref()
	if doc:doc.channels=items.duplicate(true)
	refresh()

func scissors_controls(box: Container) -> void:
	var picker := OptionButton.new()
	picker.name = "ScissorsBoundary"
	for title in ["地形の種類の境目", "分類の境目", "高さの段差"]:
		picker.add_item(title)
	picker.select(boundary_by_mode[ed.mode])
	ed._height_ui._row(box, "追う境目", picker)
	picker.item_selected.connect(func(index):
		boundary_by_mode[ed.mode] = index
		trace())
	var amount:SpinBox=ed._spin(0,100,strength*100)
	ed._height_ui._row(box,"境目に沿う強さ（%）",amount)
	amount.value_changed.connect(func(v):strength=v/100.0; trace())
	box.add_child(ed.make_note("境目のそばに点を置き、最初の点で閉じて Enter。"))
	if not pins.is_empty(): trace()


# 地図外の区間は直線で結ぶ。地形の境目は格子の辺、高さの段差は従来のマス中心をたどる。
func trace() -> void:
	contour.clear()
	var edges
	var boundary: int = boundary_by_mode.get(ed.mode, Boundary.HEIGHT)
	if boundary != Boundary.HEIGHT and strength > 0.0 and pins.size() >= 2:
		edges = preload("scissors_terrain_edges.gd").new()
		edges.setup(ed.map, ed.map.terrain_defs, boundary == Boundary.CATEGORY, strength)
	for i in pins.size()-(0 if closed else 1):
		var a := Vector2(pins[i])+Vector2(0.5,0.5)
		var b := Vector2(pins[(i+1)%pins.size()])+Vector2(0.5,0.5)
		var dims := Vector2i(ed.map.width,ed.map.height)
		var cut := _clip_segment(a,b,Vector2(dims))
		if edges != null and cut.x <= cut.y:
			var entry := a.lerp(b, cut.x)
			var exit_point := a.lerp(b, cut.y)
			if cut.x > 0:
				contour.append(a)
				contour.append(entry)
			contour.append_array(edges.segment(entry, exit_point))
			if cut.y < 1:
				contour.append(exit_point)
				contour.append(b)
			continue
		contour.append(a)
		if boundary != Boundary.HEIGHT:
			contour.append(b)
			continue
		if cut.x <= cut.y:
			var entry := a.lerp(b,cut.x)
			var exit_point := a.lerp(b,cut.y)
			if cut.x > 0: contour.append(entry)
			var last_cell := dims-Vector2i.ONE
			_trace_cells(Vector2i(entry.floor()).clamp(Vector2i.ZERO,last_cell),
				Vector2i(exit_point.floor()).clamp(Vector2i.ZERO,last_cell))
			if cut.y < 1: contour.append(exit_point)
		contour.append(b)
	ed._overlay.queue_redraw()


# 線分のうち地図の矩形と重なる区間を、始点からの比率で返す。
static func _clip_segment(a: Vector2, b: Vector2, dims: Vector2) -> Vector2:
	var delta := b-a
	var low := 0.0
	var high := 1.0
	for axis in 2:
		if is_zero_approx(delta[axis]):
			if a[axis] < 0 or a[axis] >= dims[axis]: return Vector2(1,0)
		else:
			var first := -a[axis]/delta[axis]
			var last := (dims[axis]-a[axis])/delta[axis]
			low = maxf(low,minf(first,last))
			high = minf(high,maxf(first,last))
	return Vector2(low,high)


# 探索範囲と高さの読み取りは、入口・出口付近の地図内だけに限る。
func _trace_cells(a: Vector2i, b: Vector2i) -> void:
	var rect:=Rect2i(a,Vector2i.ONE).merge(Rect2i(b,Vector2i.ONE)).grow(8).intersection(Rect2i(0,0,ed.map.width,ed.map.height))
	var grid:=AStarGrid2D.new()
	grid.region=rect
	grid.diagonal_mode=AStarGrid2D.DIAGONAL_MODE_ALWAYS
	grid.update()
	for y in range(rect.position.y,rect.end.y):
		for x in range(rect.position.x,rect.end.x):
			var p:=Vector2i(x,y)
			var steep:=0
			for d in [Vector2i.RIGHT,Vector2i.DOWN,Vector2i.LEFT,Vector2i.UP]:
				var n:Vector2i=p+d
				if ed.map.in_bounds(n):steep=maxi(steep,absi(ed.map.h_at(p)-ed.map.h_at(n)))
			grid.set_point_weight_scale(p,1+strength*12/(1.0+steep))
	for p in grid.get_id_path(a,b):contour.append(Vector2(p)+Vector2.ONE*0.5)

func commit_scissors() -> void:
	if pins.size()<3:return
	closed=true
	trace()
	var mask:=EditorSelectionMask.new(Vector2i(ed.map.width,ed.map.height))
	mask.active = true
	for y in ed.map.height:
		for x in ed.map.width:
			var c:=Vector2i(x,y)
			if Geometry2D.is_point_in_polygon(Vector2(c)+Vector2.ONE*0.5,contour):mask.set_value(c,1)
	ed.apply_selection(mask,"電脳はさみ")
	pins.clear();contour.clear();closed=false

func pointer(event: InputEvent) -> bool:
	if not event is InputEventMouse:return false
	var c:Vector2i=ed.ground_cell_at(ed.get_canvas_transform().affine_inverse()*event.position)
	if quick() and ed._height_ui.selected_id in ed._height_ui.Catalog.PAINT:
		if before == null and not ed.map.in_bounds(c): return false
		return quick_paint(event,c)
	if ed._height_ui.selected_id!="scissors":return false
	c = preload("selection_projection.gd").cell_at(ed,event.position,c)
	if event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT:
		if event.pressed:
			held=pins.find(c)
			if held==0 and pins.size()>=3:closed=true;held=-1
			elif held<0:pins.append(c);held=pins.size()-1
		else:
			if held >= 0: pins[held] = c
			held = -1
		trace()
		return true
	if held>=0 and event is InputEventMouseMotion:pins[held]=c;trace();return true
	return false

func quick_paint(event,c: Vector2i) -> bool:
	var p:=Vector2(c)+Vector2.ONE*0.5
	if event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT:
		if event.pressed:
			mask_gpu.sync(ed.selection_mask)
			previous_bounds=mask_gpu.bounds()
			before=ed.selection_mask.copy()
			var config:Dictionary=ed._height_ui.paint_options().duplicate()
			config.step_limit=0.0  # クイックマスクの濃さは一筆で決めた濃さにする（#809 の量の制限は高さだけ）
			config.target=ed.layer_stack.groups.background if ed._height_ui.selected_id=="eraser" else ed.layer_stack.groups.foreground
			config.tool="brush"
			brush=ClassDB.instantiate("PaintNative")
			brush.begin(before.dimensions,mask_gpu.pixels,0,PackedFloat32Array(),config)
			last=p
			update_mask(brush.dab(p))
		elif before:
			var next:EditorSelectionMask=ed.selection_mask.copy()
			var bounds:=mask_gpu.bounds()
			ed.selection_tool().rect=bounds
			if before.active!=next.active or before.values!=next.values:
				ed.history.push("クイックマスク",ed._restore_selection.bind(before,previous_bounds),ed._restore_selection.bind(next,bounds))
			before=null;brush=null
		return true
	if before and event is InputEventMouseMotion:
		update_mask(brush.line(last,p));last=p;return true
	return false

func update_mask(rect: Rect2i) -> void:
	if not rect.has_area():return
	var bytes:PackedByteArray=brush.get_height_bytes(rect)
	mask_gpu.update(rect,bytes)
	ed._overlay.queue_redraw()

func draw(node: Node2D,projection=null) -> void:
	var canvas=ed if projection==null else projection
	if not ed or ed.doc_i<0:return
	if ed._height_ui.selected_id=="scissors":
		var pts:=PackedVector2Array()
		for p in contour:pts.append(canvas._g(p.x,p.y))
		if pts.size()>1:node.draw_polyline(pts,Color.GOLD,2/canvas.camera.zoom.x)
		for p in pins:node.draw_circle(canvas._g(p.x+0.5,p.y+0.5),3/canvas.camera.zoom.x,Color.WHITE)

func float_selection() -> void:
	if ed.layer_ops.copy_cells(ed,false,true):
		ed.layer_ops.paste(ed,true)
		floating=ed.layer_stack.layers[ed.layer_stack.selected]
		floating.name="浮動選択"
		ed.layer_stack.changed.emit()

func distort(mask:EditorSelectionMask,amount:float,scale:float,seed_value:int) -> EditorSelectionMask:
	var noise:=FastNoiseLite.new()
	noise.seed=seed_value
	noise.frequency=1.0/maxf(scale,1)
	var result:=EditorSelectionMask.new(mask.dimensions)
	for y in mask.dimensions.y:
		for x in mask.dimensions.x:
			var d:=Vector2(noise.get_noise_2d(x,y),noise.get_noise_2d(x+691,y-829))*amount
			result.set_value(Vector2i(x,y),mask.value(Vector2i((Vector2(x,y)+d).round())))
	return result

func distortion_dialog() -> void:
	var d:=ConfirmationDialog.new()
	d.title="選択範囲を歪める"
	var box:=VBoxContainer.new()
	d.add_child(box)
	var fields:Array=[]
	for item in [["量",12,128],["細かさ",8,128],["種",1,2147483647]]:
		var v:SpinBox=ed._spin(1,item[2],item[1]);fields.append(v)
		ed._height_ui._row(box,item[0],v)
	var old:EditorSelectionMask=ed.selection_mask.copy()
	var preview:=func(_v): ed._restore_selection(distort(old,fields[0].value,fields[1].value,int(fields[2].value)),old.bounds())
	for field in fields:field.value_changed.connect(preview)
	d.confirmed.connect(func(): var v=distort(old,fields[0].value,fields[1].value,int(fields[2].value)); ed._restore_selection(old,old.bounds()); ed.apply_selection(v,d.title))
	d.canceled.connect(func():ed._restore_selection(old,old.bounds()))
	d.visibility_changed.connect(func():if not d.visible:d.queue_free())
	ed._ui.add_child(d);d.popup_centered()

func selection_editor() -> void:
	var w:=AcceptDialog.new()
	w.title="選択範囲エディター"
	var box:=VBoxContainer.new();w.add_child(box)
	var pic:=TextureRect.new();pic.custom_minimum_size=Vector2(160,120);pic.expand_mode=TextureRect.EXPAND_IGNORE_SIZE;pic.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	box.add_child(pic)
	var redraw:=func():
		var m:EditorSelectionMask=ed.selection_mask
		var bytes:=PackedByteArray();bytes.resize(m.values.size())
		for i in bytes.size():bytes[i]=roundi(255*m.values[i])
		var image:=Image.create_from_data(m.dimensions.x,m.dimensions.y,false,Image.FORMAT_R8,bytes)
		image.convert(Image.FORMAT_L8)
		pic.texture=ImageTexture.create_from_image(image)
	var row:=HFlowContainer.new();box.add_child(row)
	for item in [["すべて","select_all"],["解除","select_none"],["反転","invert"]]:
		row.add_child(ed._button(item[0],func():ed.height_command(item[1]);redraw.call()))
	ed._ui.add_child(w);w.confirmed.connect(w.queue_free);w.canceled.connect(w.queue_free);redraw.call();w.popup_centered()
