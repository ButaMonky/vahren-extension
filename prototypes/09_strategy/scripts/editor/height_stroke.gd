# 高さの筆の計算と地図への反映をつなぐ。描き始めの設定と一筆分の履歴を保持する。
extends RefCounted
const Ground := preload("free_selection.gd")
var engine
var options := {}
var position := Vector2.ZERO
var label := ""
var layer := {}
var offset := Vector2.ZERO
var mask_before:=PackedFloat32Array()

func settings(ed) -> Dictionary:
	var config: Dictionary = ed._height_ui.paint_options()
	config.target = ed._height_ui.foreground_height
	config.symmetry = ed.symmetry_mode
	config.symmetry_center = ed.symmetry_center + Vector2.ONE * 0.5
	return config

func _engine():
	if engine == null and ClassDB.class_exists("PaintNative"):
		engine = ClassDB.instantiate("PaintNative")
	return engine

# 既存の偶数径は指したマスの右下側に半マスずれた円である。
func center(ed, cell: Vector2i, screen: Vector2) -> Vector2:
	var point := Ground._ground_point(ed,screen,cell)
	if ed._height_ui.selected_id == "pencil": point = Vector2(cell) + Vector2.ONE * 0.5
	return point + Vector2.ONE * (0.5 if ed.brush_diameter % 2 == 0 else 0.0)

func start(ed, point: Vector2, text: String) -> bool:
	if _engine() == null:
		ed._message("高さの筆を使うには、この版に対応する描画部品が必要です。")
		return false
	options = settings(ed)
	var weights := PackedFloat32Array()
	if ed.selection_mask.active: weights = ed.selection_mask.values
	if ed.mask_enabled and ed.mask.has(1):
		weights = weights.duplicate()
		if weights.is_empty():
			weights.resize(ed.map.heights.size())
			weights.fill(1.0)
		for i in ed.mask.size():
			if ed.mask[i]: weights[i] = 0.0
	if not prepare(ed,weights,options): return false
	label = text
	position = point
	stamp(ed)
	return true

# 複数枚のときはレイヤーの座標で筆を動かし、地図の外を選択から外す。
func prepare(ed, weights: PackedFloat32Array, config: Dictionary) -> bool:
	layer = {}
	offset = Vector2.ZERO
	if ed.layer_stack.locked(ed): return false
	if ed.layer_stack.layers.size() <= 1:
		return engine.begin(Vector2i(ed.map.width,ed.map.height),ed.map.heights,ed._height_ui.sea_level(),weights,config)
	layer = ed.layer_stack.layers[ed.layer_stack.selected]
	offset = Vector2(layer.offset)
	if layer.offset != Vector2i.ZERO or layer.size != Vector2i(ed.map.width,ed.map.height):
		var local := PackedFloat32Array()
		local.resize(layer.size.x * layer.size.y)
		var clip := Rect2i(layer.offset,layer.size).intersection(Rect2i(0,0,ed.map.width,ed.map.height))
		for y in range(clip.position.y,clip.end.y):
			for x in range(clip.position.x,clip.end.x):
				var i: int = (y-layer.offset.y)*layer.size.x+x-layer.offset.x
				local[i] = 1.0 if weights.is_empty() else weights[y*ed.map.width+x]
		weights = local
	config = config.duplicate()
	config.symmetry_center = Vector2(config.symmetry_center) - offset
	if is_same(ed.layer_stack.groups.editing,layer) and layer.has("mask"):
		mask_before=layer.mask.duplicate()
		var gray:=PackedInt32Array()
		gray.resize(mask_before.size())
		for i in gray.size(): gray[i]=roundi(255*mask_before[i])
		config.target=ed.layer_stack.groups.foreground
		if config.get("tool","brush")=="eraser": config.tool="brush"; config.target=ed.layer_stack.groups.background
		return engine.begin(layer.size,gray,0,weights,config)
	if ed.layer_stack.groups.group_id(layer)!="": return false
	return engine.begin_layer(layer,ed._height_ui.sea_level(),weights,config)

func stamp(ed) -> void:
	var rect: Rect2i = engine.dab(position - offset)
	_publish(ed,rect)

func move(ed, point: Vector2, smooth: bool) -> void:
	if smooth and options.get("smoothing",false):
		point = position.lerp(point,1.0 - 0.9 * float(options.smooth_strength))
	if point == position: return
	var rect: Rect2i = engine.line(position-offset,point-offset)
	position = point
	_publish(ed,rect)

func _publish(ed, rect: Rect2i) -> void:
	if not rect.has_area(): return
	if not layer.is_empty():
		if not mask_before.is_empty():
			var gray:PackedInt32Array=engine.get_heights()
			for y in range(rect.position.y,rect.end.y):
				for x in range(rect.position.x,rect.end.x):
					var i:int=y*layer.size.x+x
					layer.mask[i]=gray[i]/255.0
			ed._overlay.queue_redraw()
		else: engine.write_layer_rect(layer,rect)
		ed.layer_stack.compose(ed,Rect2i(rect.position+layer.offset,rect.size),layer.has_terrain and ed.layer_stack.selected > 0)
		return
	var tick := Time.get_ticks_usec()
	var bytes:PackedByteArray=engine.get_height_bytes(rect)
	if rect.get_area()<=256:
		for y in rect.size.y:
			for x in rect.size.x:ed.map.heights[(rect.position.y+y)*ed.map.width+rect.position.x+x]=bytes[y*rect.size.x+x]
	else:ed.map.heights=engine.get_heights()
	ed.refresh_height_patch(rect,bytes,engine.get_changed_count())
	ed.overview.last_update_ms = (Time.get_ticks_usec() - tick) / 1000.0

func finish(ed) -> void:
	if not mask_before.is_empty():
		engine.end()
		var g=ed.layer_stack.groups
		var after:PackedFloat32Array=layer.mask
		if after!=mask_before:
			ed.push_custom("マスクに描く",g.restore.bind(ed,layer,"mask",mask_before),g.restore.bind(ed,layer,"mask",after))
		mask_before=PackedFloat32Array()
		layer={}
		ed.layer_stack.preview.emit()
		return
	if not layer.is_empty():
		var diff: Dictionary = engine.end_layer()
		ed.layer_stack.record_patch(ed,layer,diff.rect,diff.before,diff.after,label)
		layer = {}
		return
	var patch: Dictionary = engine.end()
	var rect: Rect2i = patch.rect
	if not rect.has_area(): return
	ed.layer_stack.preview.emit()
	ed.history.push(label,restore.bind(ed,rect,patch.before),restore.bind(ed,rect,patch.after))
	ed.dirty = true
	ed._update_title()

func restore(ed, rect: Rect2i, values: PackedInt32Array) -> void:
	ed.map.heights = engine.apply_patch(ed.map.heights,Vector2i(ed.map.width,ed.map.height),rect,values)
	ed.refresh_height_patch(rect,PackedByteArray(Array(values)),rect.get_area())
	ed.layer_stack.preview.emit()

func preview(ed, cell: Vector2i) -> int:
	var height: int = ed.map.h_at(cell)
	if _engine() == null or (ed.mask_enabled and ed.mask[ed.map.idx(cell)] != 0): return height
	var config := settings(ed)
	var point := center(ed,cell,ed.get_viewport().get_mouse_position())
	config.sample_offset = Vector2(cell) + Vector2.ONE * 0.5 - point
	return engine.preview(height,ed._height_ui.sea_level(),ed.selection_weight(cell),config)


# 丸以外の筆先も、実際の縦横比・角度・対称位置で輪郭を示す。
func draw_shaped_outline(ed, node: Node2D) -> bool:
	var opt: Dictionary = ed._height_ui.paint_options()
	if opt.shape == "round" and is_equal_approx(opt.aspect,1.0): return false
	var radii: Vector2 = Vector2(minf(1.0,opt.aspect),1.0/maxf(1.0,opt.aspect)) * opt.diameter * 0.5
	var at := center(ed,ed._hover,ed.get_viewport().get_mouse_position())
	var axis: Vector2 = ed.symmetry_center + Vector2.ONE*0.5
	var mirrors := [Vector2.ONE]
	if ed.symmetry_mode in ["left_right","four"]: mirrors.append(Vector2(-1,1))
	if ed.symmetry_mode in ["up_down","four"]: mirrors.append(Vector2(1,-1))
	if ed.symmetry_mode == "four": mirrors.append(-Vector2.ONE)
	var path := PackedVector2Array()
	match opt.shape:
		"square": path = PackedVector2Array([Vector2(-1,-1),Vector2(1,-1),Vector2(1,1),Vector2(-1,1)])
		"diamond": path = PackedVector2Array([Vector2.LEFT,Vector2.UP,Vector2.RIGHT,Vector2.DOWN])
		_:
			for i in 120:
				var angle:=TAU*i/120.0
				var r:=1.0
				if opt.shape=="star": r=.7+.3*cos(5*(angle+PI/2))
				elif opt.shape=="rough": r=.78+.13*cos(13*angle)+.09*cos(23*angle)
				path.append(Vector2.from_angle(angle)*r)
	path.append(path[0])
	for mirror: Vector2 in mirrors:
		for scale_value: float in ([1.0,0.5] if opt.shape == "ring" else [1.0]):
			var pts := PackedVector2Array()
			for u in path:
				var point: Vector2 = axis + (at-axis + (u*radii*scale_value).rotated(deg_to_rad(opt.angle)))*mirror
				pts.append(ed._g(point.x,point.y))
			var bounds := Rect2(pts[0],Vector2.ZERO)
			for point in pts: bounds = bounds.expand(point)
			var minimum := 8.0*scale_value/float(ed.camera.zoom.x)
			var boost := Vector2(maxf(1,minimum/maxf(0.01,bounds.size.x)),maxf(1,minimum/maxf(0.01,bounds.size.y)))
			for i in pts.size(): pts[i] = bounds.get_center() + (pts[i]-bounds.get_center())*boost
			node.draw_polyline(pts,Color.BLACK,2.5/ed.camera.zoom.x)
			node.draw_polyline(pts,Color(1,1,.65),1.0/ed.camera.zoom.x)
	return true
