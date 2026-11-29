# レイヤーの枠・補間・向き。元の配列は履歴のために保持する。
extends RefCounted

const MENU := ["レイヤーの拡大・縮小","レイヤーサイズの変更","レイヤーをキャンバスに合わせる","レイヤーを内容で切り抜き","左右反転","上下反転","90度回転（時計回り）","90度回転（反時計回り）","180度回転"]

static func available(ed) -> bool:
	return ed.map != null and ed.layer_stack.selected > 0 and not ed.layer_stack.layers[ed.layer_stack.selected].lock_content

static func refresh_menu(ed, menu: PopupMenu) -> void:
	for i in menu.item_count:
		if menu.get_item_text(i) in MENU: menu.set_item_disabled(i,not available(ed))

static func index_at(size: Vector2i,x: int,y: int) -> int:
	return clampi(y,0,size.y-1)*size.x+clampi(x,0,size.x-1)

static func sample(values: PackedFloat32Array,size: Vector2i,p: Vector2,method: int) -> float:
	var x := floori(p.x)
	var y := floori(p.y)
	if method == 0: return values[index_at(size,roundi(p.x),roundi(p.y))]
	var fx := p.x-x
	var fy := p.y-y
	if method == 1:
		return lerpf(lerpf(values[index_at(size,x,y)],values[index_at(size,x+1,y)],fx),
			lerpf(values[index_at(size,x,y+1)],values[index_at(size,x+1,y+1)],fx),fy)
	var rows := PackedFloat32Array()
	for j in range(y-1,y+3):
		rows.append(cubic_interpolate(values[index_at(size,x,j)],values[index_at(size,x+1,j)],values[index_at(size,x-1,j)],values[index_at(size,x+2,j)],fx))
	return cubic_interpolate(rows[1],rows[2],rows[0],rows[3],fy)

static func transform(ed,action: String,size := Vector2i.ZERO,shift := Vector2i.ZERO,method := 1) -> void:
	if not available(ed): return
	var s = ed.layer_stack
	var old: Dictionary = s.layers[s.selected]
	var src: Vector2i = old.size
	var at: Vector2i = old.offset
	var op := MENU.find(action)
	match op:
		0: pass
		1: at -= shift
		2:
			size = Vector2i(ed.map.width,ed.map.height)
			shift = at
			at = Vector2i.ZERO
		3:
			var lo := src
			var hi := Vector2i(-1,-1)
			for i in old.influence.size():
				if old.influence[i] > 0 or old.terrain[i] != "" or old.cover.has(i) or old.side.has(i):
					var c := Vector2i(i%src.x,i/src.x)
					lo = lo.min(c)
					hi = hi.max(c)
			if hi.x < 0: return
			size = hi-lo+Vector2i.ONE
			shift = -lo
			at += lo
		4,5,8: size = src
		6,7:
			size = Vector2i(src.y,src.x)
			at += Vector2i((Vector2(src-size)/2).floor())
		_: return
	if size.x < 1 or size.y < 1: return
	var result: Dictionary = s.sheet(old.name,size)
	for key in ["visible","lock_content","lock_position","mode","opacity","has_terrain"]: result[key] = old[key]
	result.offset = at
	for y in size.y:
		for x in size.x:
			var i := y*size.x+x
			var c := Vector2i(x,y)
			if op == 0:
				var p := (Vector2(c)+Vector2(0.5,0.5))*Vector2(src)/Vector2(size)-Vector2(0.5,0.5)
				result.heights[i] = clampf(sample(old.heights,src,p,method),0,255)
				result.influence[i] = clampf(sample(old.influence,src,p,method),0,1)
				var nearest := index_at(src,roundi(p.x),roundi(p.y))
				result.terrain[i] = old.terrain[nearest]
				for key in s.Surfaces.KEYS:
					if old[key].has(nearest): result[key][i] = old[key][nearest]
				continue
			match op:
				1,2,3: c -= shift
				4: c.x = src.x-1-x
				5: c.y = src.y-1-y
				6: c = Vector2i(y,src.y-1-x)
				7: c = Vector2i(src.x-1-y,x)
				8: c = src-Vector2i.ONE-c
			if not Rect2i(Vector2i.ZERO,src).has_point(c): continue
			var j := c.y*src.x+c.x
			for key in ["heights","terrain","influence"]: result[key][i] = old[key][j]
			for key in s.Surfaces.KEYS:
				if old[key].has(j): result[key][i] = old[key][j]
	var layers: Array[Dictionary] = s.layers.duplicate()
	layers[s.selected] = result
	s.structure_edit(ed,layers,s.selected,s.area(old).merge(s.area(result)),action)

static func command(ed,title: String) -> void:
	if not available(ed): return
	if title not in [MENU[0],MENU[1]]:
		transform(ed,title)
		return
	var dialog := ConfirmationDialog.new()
	dialog.title = title
	var box := VBoxContainer.new()
	dialog.add_child(box)
	var layer: Dictionary = ed.layer_stack.layers[ed.layer_stack.selected]
	var src: Vector2i = layer.size
	var scale_mode := title == MENU[0]
	var w: SpinBox = ed._spin(1,4096,src.x)
	var h: SpinBox = ed._spin(1,4096,src.y)
	var units := OptionButton.new()
	units.add_item("マス")
	units.add_item("%")
	var chain := CheckButton.new()
	chain.text = "鎖（縦横の比率を保つ）"
	chain.button_pressed = true
	var method := OptionButton.new()
	for label in ["最近傍","線形","3次"]: method.add_item(label)
	method.select(1)
	var dx: SpinBox = ed._spin(-4096,4096,0)
	var dy: SpinBox = ed._spin(-4096,4096,0)
	var center := Button.new()
	center.text = "真ん中に置く"
	var preview := TextureRect.new()
	preview.custom_minimum_size = Vector2(144,108)
	preview.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	preview.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	var extent := func() -> Vector2i:
		var dims := Vector2(w.value,h.value)
		if units.selected == 1: dims = dims*Vector2(src)/100
		return Vector2i(dims.round()).clamp(Vector2i.ONE,Vector2i(4096,4096))
	var draw_preview := func():
		var dims: Vector2i = extent.call()
		var thumb := Vector2i((Vector2(dims)*minf(1,144.0/maxi(dims.x,dims.y))).round()).max(Vector2i.ONE)
		var img := Image.create_empty(thumb.x,thumb.y,false,Image.FORMAT_RGBA8)
		for y in thumb.y:
			for x in thumb.x:
				var c := ((Vector2(x,y)+Vector2(0.5,0.5))*Vector2(dims)/Vector2(thumb)).floor()
				var p := (c+Vector2(0.5,0.5))*Vector2(src)/Vector2(dims)-Vector2(0.5,0.5)
				var v := clampf(sample(layer.heights,src,p,method.selected)/255,0,1)
				img.set_pixel(x,y,Color(v,v,v,clampf(sample(layer.influence,src,p,method.selected),0,1)))
		preview.texture = ImageTexture.create_from_image(img)
	for pair in [["幅",w],["高さ",h]]:
		box.add_child(ed.make_label(pair[0]))
		box.add_child(pair[1])
	for unused in ([dx,dy,center] if scale_mode else [units,chain,method,preview]):
		box.add_child(unused)
		unused.hide()
	if scale_mode:
		for control in [units,chain,method,preview]: box.add_child(control)
		for axis in 2:
			var a: SpinBox = [w,h][axis]
			var b: SpinBox = [h,w][axis]
			a.value_changed.connect(func(v):
				if chain.button_pressed:
					var ratio := 1.0 if units.selected == 1 else float(src[1-axis])/src[axis]
					b.set_value_no_signal(roundf(v*ratio))
				draw_preview.call())
		units.item_selected.connect(func(unit):
			var factor := Vector2(100,100)/Vector2(src)
			if unit == 0: factor = Vector2.ONE/factor
			w.set_value_no_signal(roundf(w.value*factor.x))
			h.set_value_no_signal(roundf(h.value*factor.y))
			draw_preview.call())
		method.item_selected.connect(func(_i): draw_preview.call())
		draw_preview.call()
	else:
		for item in [["横のずらし",dx],["縦のずらし",dy]]:
			box.add_child(ed.make_label(item[0]))
			box.add_child(item[1])
		box.add_child(center)
		center.pressed.connect(func():
			var delta := (Vector2(extent.call()-src)/2).floor()
			dx.value = delta.x
			dy.value = delta.y)
	dialog.confirmed.connect(func(): transform(ed,title,extent.call(),Vector2i(int(dx.value),int(dy.value)),method.selected))
	ed.add_child(dialog)
	dialog.visibility_changed.connect(func(): if not dialog.visible: dialog.queue_free())
	dialog.popup_centered()
