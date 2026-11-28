# 寸法変更の設定と、地図の各要素の移し替え。
extends RefCounted

# 地図の大きさ・固定する側・増えた部分の設定を聞く。
static func ask(ed) -> void:
	if ed._recording != null:
		ed._message("地形変化の記録を決定するか、やめてから大きさを変えてください")
		return
	var dialog := ConfirmationDialog.new()
	dialog.title = "地図の大きさ"
	var box := VBoxContainer.new()
	dialog.add_child(box)
	box.add_child(ed.make_label("いま：%d × %d マス" % [ed.map.width,ed.map.height]))
	var width: SpinBox = ed._spin(8,512,ed.map.width)
	var height: SpinBox = ed._spin(8,512,ed.map.height)
	for pair in [["新しい横",width],["新しい縦",height]]:
		box.add_child(ed.make_label(pair[0]))
		box.add_child(pair[1])
	box.add_child(ed.make_label("基準"))
	var grid := GridContainer.new()
	grid.columns = 3
	box.add_child(grid)
	var group := ButtonGroup.new()
	for label in ["左上","上","右上","左","真ん中","右","左下","下","右下"]:
		var b := Button.new()
		b.text = label
		b.toggle_mode = true
		b.button_group = group
		b.button_pressed = grid.get_child_count() == 0
		grid.add_child(b)
	var ids: Array = ed.terrain_ids()
	var terrain := OptionButton.new()
	for id in ids: terrain.add_item(ed.data.terrains[id].get("name",id))
	terrain.select(ids.find("grass"))
	var level: SpinBox = ed._spin(0,255,4)
	box.add_child(ed.make_label("増えた所の地形・高さ"))
	box.add_child(terrain)
	box.add_child(level)
	var extend := CheckBox.new()
	extend.text = "増えた所は、端のマスの地形と高さをのばす"
	extend.toggled.connect(func(on: bool):
		terrain.disabled = on
		level.editable = not on)
	box.add_child(extend)
	box.add_child(ed.make_note("マップギミックの台本の中の座標（氾濫の範囲など）は動きません。必要なら台本の画面で直してください"))
	var empty:=CheckBox.new()
	empty.text="増えた所を空白にする"
	box.add_child(empty)
	dialog.confirmed.connect(func():
		var k := group.get_pressed_button().get_index()
		resize(ed,Vector2i(width.value,height.value),Vector2i(k%3,k/3),ids[terrain.selected],int(level.value),extend.button_pressed,empty.button_pressed))
	dialog.visibility_changed.connect(func():
		if not dialog.visible: dialog.queue_free())
	ed._ui.add_child(dialog)
	dialog.popup_centered()

# 両端を含む四角を移動し、地図の端で切り詰める。
static func _clip(pair: Array,delta: Vector2i,bounds: Rect2i) -> Array:
	var a := Vector2i(pair[0][0],pair[0][1])+delta
	var b := Vector2i(pair[1][0],pair[1][1])+delta
	var r := Rect2i(a,b-a+Vector2i.ONE).intersection(bounds)
	if not r.has_area(): return []
	return [[r.position.x,r.position.y],[r.end.x-1,r.end.y-1]]

# 新しい寸法で地形、物、印を組み立て、まとめて履歴に積む。
static func resize(ed,size: Vector2i,anchor: Vector2i,id: String,level: int,extend: bool,holes:=false) -> void:
	if ed.tools[ed.tool_i].has_method("stop"): ed.tools[ed.tool_i].stop()
	var m = ed.map
	var old_size := Vector2i(m.width,m.height)
	if size == old_size: return
	var delta := Vector2i((Vector2((size-old_size)*anchor)/2.0).floor())
	var lost:=[0,0,0,0,0]
	var d:=model(m,size,delta,id,level,extend,holes,lost)
	apply(ed,d,delta)
	ed._message("地図の外に出たため削除：物 %d・地点 %d・区域 %d・効果範囲 %d・配置区域 %d" % lost)

static func model(m,size: Vector2i,delta: Vector2i,id: String,level: int,extend: bool,holes: bool,lost: Array) -> Dictionary:
	var old_size:=Vector2i(m.width,m.height)
	var bounds:=Rect2i(Vector2i.ZERO,size)
	var d: Dictionary=m.to_dict()
	var empty:=PackedByteArray()
	if holes or not m.void_cells.is_empty(): empty.resize(size.x*size.y)
	var pal: Dictionary = d.terrain_palette
	var symbol = pal.find_key(id)
	if symbol == null:
		symbol = "A"
		while pal.has(symbol): symbol = char(symbol.unicode_at(0)+1)
		pal[symbol] = id
	var symbols := {}
	for k in pal: symbols[pal[k]] = k
	d.size = [size.x,size.y]
	for field in ["terrain","height","edge"]: d[field] = []
	for y in size.y:
		var tr := ""
		var hr := ""
		var er := ""
		for x in size.x:
			var src := Vector2i(x,y)-delta
			var inside: bool = m.in_bounds(src)
			var i: int = m.idx(src.clamp(Vector2i.ZERO,old_size-Vector2i.ONE))
			if not empty.is_empty(): empty[y*size.x+x]=int(m.is_void(src) if inside else holes)
			tr += str(symbols[m.terrain[i]] if inside or extend else symbol)
			hr += "%02x" % (m.heights[i] if inside or extend else level)
			er += str(m.edge[i] if inside else 0)
		d.terrain.append(tr)
		d.height.append(hr)
		d.edge.append(er)
	var borders: Dictionary=m.borders.export_at(m.width,size,delta)
	if borders.is_empty(): d.erase("edges")
	else: d.edges=borders
	preload("../map_footprint.gd").set_ranges(d,empty)
	for j in range(d.objects.size()-1,-1,-1):
		var clipped := false
		for c in m.object_cells(m.objects[j]):
			if not bounds.has_point(c+delta): clipped = true
		if clipped:
			d.objects.remove_at(j)
			lost[0] += 1
		else:
			d.objects[j].x += delta.x
			d.objects[j].y += delta.y
	for k in d.points.keys():
		var pt: Vector2 = m.points[k]+Vector2(delta)
		if Rect2(bounds).has_point(pt): d.points[k] = [pt.x,pt.y]
		else:
			d.points.erase(k)
			lost[1] += 1
	for k in d.areas.keys():
		var clipped := _clip(d.areas[k],delta,bounds)
		if clipped.is_empty():
			d.areas.erase(k)
			lost[2] += 1
		else: d.areas[k] = clipped
	for field in ["zones","deploy"]:
		var items: Array = d[field]
		for j in range(items.size()-1,-1,-1):
			var item: Dictionary = items[j]
			if item.has("center"):
				var pt := Vector2(item.center[0],item.center[1])+Vector2(delta)
				item.center = [pt.x,pt.y]
				if Rect2(bounds).has_point(pt): continue
			else:
				item.rect = _clip(item.rect,delta,bounds)
				if not item.rect.is_empty(): continue
			items.remove_at(j)
			lost[3 if field == "zones" else 4] += 1
	return d

# 背景だけを新しい枠へ切り出し、他のレイヤーは地図の原点の移動に追従する。
static func layer_data(ed,size: Vector2i,delta: Vector2i) -> Dictionary:
	var data: Dictionary=ed.layer_stack.export_layers()
	var bg: Dictionary=ed.layer_stack.layers[0]
	var base: Dictionary=ed.layer_stack.sheet("背景",size,true)
	for y in size.y:
		for x in size.x:
			var c:=Vector2i(x,y)-delta
			var i:=y*size.x+x
			if ed.map.in_bounds(c):
				var j: int=ed.map.idx(c)
				base.heights[i]=bg.heights[j]
				base.terrain[i]=bg.terrain[j]
			else:
				base.heights[i]=ed.map.sea
				base.terrain[i]="grass"
	var row: Dictionary=data.layers[0]
	row.size=[size.x,size.y]
	row.heights=Marshalls.raw_to_base64(base.heights.to_byte_array())
	row.terrain=base.terrain
	for i in range(1,data.layers.size()):
		data.layers[i].offset[0]+=delta.x
		data.layers[i].offset[1]+=delta.y
	return data

static func apply(ed,d: Dictionary,delta: Vector2i) -> void:
	var before: Dictionary=ed.map.to_dict()
	var layers: Dictionary=ed.layer_stack.export_layers()
	if layers.layers.size()==1:
		ed.replace_map(d)
		return
	var next:=layer_data(ed,Vector2i(d.size[0],d.size[1]),delta) if layers.layers.size()>1 else {}
	var restore:=func(model,stack):
		ed.replace_map(model,false)
		if not stack.is_empty(): ed.layer_stack.import_layers(ed,stack)
	restore.call(d,next)
	ed.push_custom("地図の形",restore.bind(before,layers),restore.bind(d,next))
