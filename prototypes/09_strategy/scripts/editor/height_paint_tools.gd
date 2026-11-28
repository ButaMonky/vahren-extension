# 高さのエアブラシ・塗りつぶし・グラデーション・ぼかし。一筆を離した時だけ履歴に加える。
extends RefCounted

const Stroke := preload("height_stroke.gd")
const Similarity := preload("selection_similarity.gd")
const TITLES := {"airbrush":"エアブラシ", "fill":"塗りつぶし", "gradient":"グラデーション", "blur":"ぼかし／シャープ"}
const MAX_SPRAYS_PER_SECOND := 30.0

var active_id := ""
var _stroke := Stroke.new()
var _options := {}
var _size := Vector2i.ZERO
var _start := Vector2.ZERO
var _position := Vector2.ZERO
var _phase := 0.0
var _air_previous := Vector2.ZERO
var _base := PackedInt32Array()
var _values := PackedInt32Array()
var _weights := PackedFloat32Array()
var _changed := Rect2i()
var _background := 0
var _sea := 0
var _blur_mask
var _zero := PackedInt32Array()
var _gradient_image: ImageTexture


# 設定・元の高さ・選択は最初の一押しで覚える。
func press(ed, id: String, cell: Vector2i, ground: Vector2, ctrl: bool) -> bool:
	if not TITLES.has(id) or not ed.map.in_bounds(cell) or _stroke._engine() == null: return false
	if active_id != "": release(ed)
	if ed.layer_stack.locked(ed): return false
	active_id = id
	_options = ed._height_ui.extra_options().duplicate()
	_options.target = ed._height_ui.foreground_height
	_options.symmetry = ed.symmetry_mode
	_options.symmetry_center = ed.symmetry_center + Vector2(0.5,0.5)
	_options.tool = "brush"
	_background = ed._height_ui.background_height
	_sea = ed._height_ui.sea_level()
	_size = Vector2i(ed.map.width,ed.map.height)
	_start = ground
	_position = ground
	_phase = 0.0
	_changed = Rect2i()
	_base = ed.map.heights
	if id != "airbrush" and ed.layer_stack.layers.size() > 1:
		ed.layer_stack.touched.clear()
		_base = _base.duplicate()
		for y in _size.y:
			for x in _size.x: _base[y*_size.x+x] = roundi(ed.layer_stack.field_height(Vector2i(x,y),_sea))
	_values = _base.duplicate()
	_weights = _selection(ed)
	_stroke.label = TITLES[id]
	match id:
		"airbrush":
			if not _stroke.prepare(ed,_weights,_options):
				active_id = ""
				return false
			_stroke.position = _brush_center(ground)
			_air_previous = _stroke.position
			_stroke.stamp(ed)
		"fill":
			var similar: EditorSelectionMask
			if _options.fill_scope == "similar":
				similar = Similarity.select(ed.map,cell,"height",_options.threshold,true,_options.diagonal,false,_base)
			_fill_field(ed,similar)
		"blur":
			if _blur_mask == null: _blur_mask = ClassDB.instantiate("PaintNative")
			_zero.resize(_base.size())
			_zero.fill(0)
			_blur(ed,ground,ground,ctrl)
	return true


# 守りは0、未選択は全域1。空配列はネイティブの全域指定。
func _selection(ed) -> PackedFloat32Array:
	var mask := PackedFloat32Array()
	if ed.selection_mask.active: mask = ed.selection_mask.values
	if ed.mask_enabled and ed.mask.has(1):
		mask = mask.duplicate()
		if mask.is_empty():
			mask.resize(_base.size())
			mask.fill(1.0)
		for i in ed.mask.size():
			if ed.mask[i]: mask[i] = 0.0
	return mask


# 偶数幅の筆先は従来どおり半マスずらす。
func _brush_center(ground: Vector2) -> Vector2:
	return ground + (Vector2(0.5,0.5) if int(_options.diameter) % 2 == 0 else Vector2.ZERO)


# エアブラシは位置だけを更新し、吹く回数はフレーム数に依存させない。
func move(ed, cell: Vector2i, ground: Vector2, ctrl: bool) -> bool:
	if active_id == "": return false
	if not ed.map.in_bounds(cell): return true
	if active_id == "blur" and ground != _position: _blur(ed,_position,ground,ctrl)
	if active_id == "gradient" and ground != _position: _gradient_image = null
	_position = ground
	if active_id == "airbrush": _stroke.position = _brush_center(ground)
	return true


# 秒の端数を次へ持ち越す。時間をまとめて進めても同じ回数だけ吹く。
func advance(ed, delta: float) -> void:
	if active_id != "airbrush" or delta <= 0.0: return
	var elapsed := delta * MAX_SPRAYS_PER_SECOND * float(_options.rate)
	if elapsed <= 0.0: return
	var previous_phase := _phase
	_phase += elapsed
	var pulses := floori(_phase + 1e-7)
	_phase = maxf(0.0,_phase - pulses)
	var dirty := Rect2i()
	for i in pulses:
		# 一コマの途中で吹いた分は、その時刻に通った線上に置く。
		var fraction := clampf((i + 1.0 - previous_phase) / elapsed,0.0,1.0)
		var area: Rect2i = _stroke.engine.dab(_air_previous.lerp(_stroke.position,fraction) - _stroke.offset)
		if area.has_area(): dirty = dirty.merge(area) if dirty.has_area() else area
	_air_previous = _stroke.position
	if dirty.has_area(): _stroke._publish(ed,dirty)


# 勾配は離すまで地図に書かない。押しただけなら何も記録しない。
func release(ed) -> bool:
	if active_id == "": return false
	if active_id == "gradient" and not _start.is_equal_approx(_position): _fill_field(ed,null)
	if active_id == "airbrush":
		_stroke.finish(ed)
	elif ed.layer_stack.layers.size() > 1:
		ed.layer_stack.finish_cells(ed,TITLES[active_id])
	elif _changed.has_area():
		var before := _packed_rect(_base,_changed)
		var after := _packed_rect(_values,_changed)
		if before != after:
			ed.layer_stack.preview.emit()
			ed.history.push(TITLES[active_id],_stroke.restore.bind(ed,_changed,before),_stroke.restore.bind(ed,_changed,after))
			ed.dirty = true
			ed._update_title()
	_clear()
	return true


# 道具・地図の切り替えでは未確定の勾配を捨てる。
func cancel(ed) -> void:
	if active_id == "gradient": _clear()
	else: release(ed)


func _clear() -> void:
	active_id = ""
	_base = PackedInt32Array()
	_values = PackedInt32Array()
	_weights = PackedFloat32Array()
	_gradient_image = null


# 目標と選択量は一回だけ掛ける。塗りつぶしと勾配には筆先の流量や形を使わない。
func _blend_args() -> Dictionary:
	return {"target":_options.target, "mode":_options.mode, "factor":_options.factor, "opacity":_options.opacity}


func _weight(index: int) -> float:
	return 1.0 if _weights.is_empty() else _weights[index]


# 同じ高さ・目標・選択量の結果は再利用し、式と丸めはC++の筆にそろえる。
func _blend(base: int, target: float, alpha: float, args: Dictionary, cache: Dictionary) -> int:
	if alpha <= 0.0: return base
	var key := Vector3(base,target,alpha)
	if not cache.has(key):
		args.target = target
		cache[key] = _stroke.engine.preview(base,_sea,alpha,args)
	return cache[key]


# 線の長さを1とし、四角は二つの軸の距離の大きい方で決める。
func _gradient_target(point: Vector2) -> float:
	var direction := _position - _start
	var relative := point - _start
	var length_sq := direction.length_squared()
	if length_sq <= 0.0: return _options.target
	var t := relative.dot(direction) / length_sq
	match _options.gradient_shape:
		"bilinear": t = absf(t)
		"radial": t = sqrt(relative.length_squared() / length_sq)
		"square": t = maxf(absf(t),absf(relative.cross(direction) / length_sq))
	match _options.repeat_mode:
		"saw":
			var fraction := fposmod(t,1.0)
			t = 1.0 if t > 0.0 and is_zero_approx(fraction) else fraction
		"triangle": t = 1.0 - absf(fposmod(t,2.0) - 1.0)
		_: t = clampf(t,0.0,1.0)
	if _options.reverse: t = 1.0 - t
	if _options.has("gradient_curve"): t=_options.gradient_curve.sample(t)
	if _options.has("gradient_heights"):
		var heights:PackedInt32Array=_options.gradient_heights
		return mini(255,heights[clampi(roundi(t*256),0,256)])
	return lerpf(_options.target,_background,t)


# 選択・似た高さ・勾配を同じ手順で調べ、変化した矩形だけを地図に戻す。
func _fill_field(ed, similar: EditorSelectionMask) -> void:
	var args := _blend_args()
	var cache := {}
	var dirty := Rect2i()
	var count := 0
	for y in _size.y:
		for x in _size.x:
			var i := y * _size.x + x
			var alpha := _weight(i)
			if alpha <= 0.0 or (similar != null and similar.values[i] == 0.0): continue
			var target: float = _gradient_target(Vector2(x+0.5,y+0.5)) if active_id == "gradient" else _options.target
			if ed.layer_stack.layers.size() > 1:
				ed.layer_stack.paint_field(Vector2i(x,y),target,alpha,_sea,_options)
				continue
			var value := _blend(_base[i],target,alpha,args,cache)
			if value == _values[i]: continue
			_values[i] = value
			var cell := Rect2i(x,y,1,1)
			dirty = dirty.merge(cell) if count > 0 else cell
			count += 1
	_publish(ed,dirty,count)


# 隣接平均は一動作の前の写しから読む。右へなぞっても左へなぞっても同じ式になる。
func _blur(ed, a: Vector2, b: Vector2, sharpen: bool) -> void:
	var brush:=_options.duplicate()
	brush.merge({"tool":"brush","mode":"normal","target":255,"opacity":1.0},true)
	if not _blur_mask.begin(_size,_zero,0,PackedFloat32Array(),brush): return
	var rect: Rect2i = _blur_mask.line(_brush_center(a),_brush_center(b))
	if not rect.has_area(): return
	var stamp: PackedByteArray = _blur_mask.get_height_bytes(rect)
	var before := _values.duplicate()
	var layered: bool = ed.layer_stack.layers.size() > 1
	var plane: Dictionary = ed.layer_stack.layers[ed.layer_stack.selected] if layered else {}
	var prior: PackedFloat32Array = plane.heights.duplicate() if layered else PackedFloat32Array()
	var coverage: PackedFloat32Array = plane.influence.duplicate() if layered else PackedFloat32Array()
	var args := _blend_args()
	var cache := {}
	var count := 0
	var dirty := Rect2i()
	for y in range(rect.position.y,rect.end.y):
		for x in range(rect.position.x,rect.end.x):
			var i := y * _size.x + x
			var ink := stamp[(y - rect.position.y) * rect.size.x + x - rect.position.x] / 255.0
			var alpha: float = ink * _weight(i) * _options.blur_strength
			if alpha <= 0.0: continue
			var li: int = ed.layer_stack.local_index(plane,Vector2i(x,y)) if layered else -1
			if layered and (li < 0 or (not coverage.is_empty() and coverage[li] <= 0.0)): continue
			var total := 0.0
			var neighbors := 0
			for ny in range(maxi(0,y - 1),mini(_size.y,y + 2)):
				for nx in range(maxi(0,x - 1),mini(_size.x,x + 2)):
					if nx == x and ny == y: continue
					if layered:
						var ni: int = ed.layer_stack.local_index(plane,Vector2i(nx,ny))
						if ni < 0 or (not coverage.is_empty() and coverage[ni] <= 0): continue
						total += prior[ni]
					else: total += before[ny * _size.x + nx]
					neighbors += 1
			if neighbors == 0: continue
			var average := float(total) / neighbors
			var target := 2.0 * before[i] - average if sharpen else average
			if layered:
				ed.layer_stack.paint_field(Vector2i(x,y),2.0*prior[li]-average if sharpen else average,alpha,_sea,_options)
				continue
			var value := _blend(before[i],target,alpha,args,cache)
			if value == before[i]: continue
			_values[i] = value
			var cell := Rect2i(x,y,1,1)
			dirty = dirty.merge(cell) if count > 0 else cell
			count += 1
	_publish(ed,dirty,count)


func _packed_rect(values: PackedInt32Array, rect: Rect2i) -> PackedInt32Array:
	var result := PackedInt32Array()
	for y in range(rect.position.y,rect.end.y):
		var start := y * _size.x + rect.position.x
		result.append_array(values.slice(start,start + rect.size.x))
	return result


func _publish(ed, rect: Rect2i, count: int) -> void:
	if ed.layer_stack.layers.size() > 1:
		ed.layer_stack.flush_cells(ed)
		return
	if count == 0: return
	_changed = _changed.merge(rect) if _changed.has_area() else rect
	ed.map.heights = _values
	ed.refresh_height_patch(rect,PackedByteArray(Array(_packed_rect(_values,rect))),count)


# 地図に書く前に勾配の向きと選択内の高さを半透明の明暗で見せる。
func draw_preview(node: Node2D, ed) -> void:
	if active_id != "gradient" or _start.is_equal_approx(_position): return
	if _gradient_image == null:
		var scale_down := maxf(1.0,maxi(_size.x,_size.y) / 96.0)
		var w := maxi(1,ceili(_size.x / scale_down))
		var h := maxi(1,ceili(_size.y / scale_down))
		var img := Image.create_empty(w,h,false,Image.FORMAT_RGBA8)
		var cache := {}
		var args := _blend_args()
		for y in h:
			for x in w:
				var cx := mini(_size.x-1,floori((x+0.5)*_size.x/w))
				var cy := mini(_size.y-1,floori((y+0.5)*_size.y/h))
				var i := cy * _size.x + cx
				var alpha := _weight(i)
				if alpha <= 0.0: continue
				var target := _gradient_target(Vector2(cx+0.5,cy+0.5))
				var tone := _blend(_base[i],target,alpha,args,cache)/255.0
				img.set_pixel(x,y,Color(tone,tone,tone,0.65))
		_gradient_image = ImageTexture.create_from_image(img)
	var corners := PackedVector2Array([ed._g(0,0),ed._g(_size.x,0),ed._g(_size.x,_size.y),ed._g(0,_size.y)])
	var uv := PackedVector2Array([Vector2.ZERO,Vector2.RIGHT,Vector2.ONE,Vector2.DOWN])
	node.draw_primitive(corners,PackedColorArray([Color.WHITE]),uv,_gradient_image)
	var a: Vector2 = ed._g(_start.x,_start.y)
	var b: Vector2 = ed._g(_position.x,_position.y)
	node.draw_line(a,b,Color.BLACK,3.5/ed.camera.zoom.x)
	node.draw_line(a,b,Color.WHITE,1.5/ed.camera.zoom.x)
