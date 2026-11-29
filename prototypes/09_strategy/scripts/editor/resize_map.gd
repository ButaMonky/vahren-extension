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

# 既存の横一列をそのまま新しい枠に入れる。高さは一マス二文字のまま扱う。
static func _grow_rows(rows: Array, size: Vector2i, delta: Vector2i, old_size: Vector2i, fill: String) -> Array[String]:
	var result: Array[String] = []
	var left := fill.repeat(delta.x)
	var right := fill.repeat(size.x - old_size.x - delta.x)
	var full := fill.repeat(size.x)
	for y in size.y:
		var src_y := y - delta.y
		result.append(left + rows[src_y] + right if src_y >= 0 and src_y < old_size.y else full)
	return result

static func model(m,size: Vector2i,delta: Vector2i,id: String,level: int,extend: bool,holes: bool,lost: Array, previous: Dictionary = {}) -> Dictionary:
	var old_size:=Vector2i(m.width,m.height)
	var bounds:=Rect2i(Vector2i.ZERO,size)
	var d: Dictionary = m.to_dict() if previous.is_empty() else previous.duplicate(true)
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
	# 外周を広げるときは、保存済みの行をそのまま新しい行に挟む。
	if not extend and bounds.encloses(Rect2i(delta, old_size)):
		d.terrain = _grow_rows(d.terrain, size, delta, old_size, str(symbol))
		d.height = _grow_rows(d.height, size, delta, old_size, "%02x" % level)
		d.edge = _grow_rows(d.edge, size, delta, old_size, "0")
		if not empty.is_empty():
			var old_void: PackedByteArray = m.void_cells
			var fill := int(holes)
			empty.fill(fill)
			for y in old_size.y:
				var offset := (y + delta.y) * size.x + delta.x
				for x in old_size.x:
					empty[offset + x] = 0 if old_void.is_empty() else old_void[y * old_size.x + x]
	else:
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
	preload("../map_footprint.gd").set_ranges(d,empty)
	_move_features(m, d, size, delta, lost)
	return d


static func _move_features(m, d: Dictionary, size: Vector2i, delta: Vector2i, lost: Array) -> void:
	var bounds := Rect2i(Vector2i.ZERO, size)
	var borders: Dictionary=m.borders.export_at(m.width,size,delta)
	if borders.is_empty(): d.erase("edges")
	else: d.edges=borders
	for field in ["cover", "side", "variant_pins"]:
		if not d.has(field): continue
		var shifted := preload("../map_surface.gd").shifted(m.get(field), m.width, size, delta)
		if shifted.is_empty(): d.erase(field)
		else: d[field] = preload("../map_surface.gd").encode(shifted)
	if d.has("auto_exclusions"):
		var shifted := preload("../map_surface.gd").shifted(m.auto_exclusions, m.width, size, delta)
		if shifted.is_empty(): d.erase("auto_exclusions")
		else:
			var indices := shifted.keys()
			indices.sort()
			d.auto_exclusions = indices
	preload("../map_footprint.gd").set_version(d)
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


# 各行は配列の一括コピーで移す。地図外に描いた部分以外の新しいマスは空白。
static func grow_footprint(m, before: Dictionary, size: Vector2i, offset: Vector2i, marks: Dictionary, terrain_id: String, level: int) -> Dictionary:
	var result := before.duplicate(true)
	var grid = m.EditorGrid.new()
	var old_size := Vector2i(m.width, m.height)
	var old = before["_editor_grid"]
	grid.heights = _pad_bytes(old.heights.to_byte_array(), Image.FORMAT_RGBA8, old_size, size, offset, Color8(level,0,0,0)).to_int32_array()
	grid.edge = _pad_bytes(old.edge, Image.FORMAT_R8, old_size, size, offset, Color.BLACK)
	grid.holes = _pad_bytes(old.holes, Image.FORMAT_R8, old_size, size, offset, Color8(1,0,0))
	var row: Array[String] = []
	row.resize(size.x)
	row.fill(terrain_id)
	var left := row.slice(0, offset.x)
	var right := row.slice(offset.x + old_size.x)
	for y in size.y:
		var src := y - offset.y
		if src < 0 or src >= old_size.y:
			grid.terrain.append_array(row)
		else:
			grid.terrain.append_array(left)
			grid.terrain.append_array(old.terrain.slice(src * old_size.x, (src + 1) * old_size.x))
			grid.terrain.append_array(right)
	for p: Vector2i in marks:
		var c := p + offset
		if Rect2i(Vector2i.ZERO,size).has_point(c):
			grid.holes[c.y * size.x + c.x] = int(not marks[p])
	if not grid.holes.has(1): grid.holes.clear()
	result.size = [size.x,size.y]
	result["_editor_grid"] = grid
	_move_features(m, result, size, offset, [0,0,0,0,0])
	return result


static func _pad_bytes(data: PackedByteArray, format: Image.Format, old_size: Vector2i, size: Vector2i, offset: Vector2i, fill: Color) -> PackedByteArray:
	var image := Image.create_empty(size.x, size.y, false, format)
	image.fill(fill)
	if data.is_empty():
		image.fill_rect(Rect2i(offset, old_size), Color.BLACK)
	else:
		var old := Image.create_from_data(old_size.x, old_size.y, false, format, data)
		image.blit_rect(old, Rect2i(Vector2i.ZERO, old_size), offset)
	return image.get_data()


# 背景だけを新しい枠へ切り出し、他のレイヤーは地図の原点の移動に追従する。
static func layer_data(ed,size: Vector2i,delta: Vector2i, source: Dictionary = {}, fill_terrain := "grass", fill_height := -1) -> Dictionary:
	var data: Dictionary = ed.layer_stack.export_layers() if source.is_empty() else source.duplicate(true)
	var bg: Dictionary=ed.layer_stack.layers[0]
	var overlap := Rect2i(Vector2i.ZERO, size).intersection(Rect2i(delta, bg.size))
	var heights := PackedFloat32Array()
	heights.resize(size.x * size.y)
	heights.fill(ed.map.sea if fill_height < 0 else fill_height)
	var terrain: Array[String] = []
	terrain.resize(heights.size())
	terrain.fill(fill_terrain)
	var old_heights: PackedFloat32Array = bg.heights
	var old_terrain: Array[String] = bg.terrain
	for y in range(overlap.position.y, overlap.end.y):
		var src: int = (y - delta.y) * bg.size.x + overlap.position.x - delta.x
		var dest := y * size.x + overlap.position.x
		for x in overlap.size.x:
			heights[dest + x] = old_heights[src + x]
			terrain[dest + x] = old_terrain[src + x]
	var row: Dictionary = data.layers[0]
	row.size = [size.x, size.y]
	row.heights = Marshalls.raw_to_base64(heights.to_byte_array())
	row.terrain = terrain
	for key in ed.layer_stack.Surfaces.KEYS:
		var shifted: Dictionary = ed.layer_stack.SurfaceFile.shifted(bg[key],bg.size.x,size,delta)
		if shifted.is_empty(): row.erase(key)
		else: row[key] = ed.layer_stack.SurfaceFile.encode(shifted)
	for key in ["mask", "coverage"]:
		if not bg.has(key): continue
		var old_values: PackedFloat32Array = bg[key]
		var values := PackedFloat32Array()
		values.resize(heights.size())
		values.fill(1.0)
		for y in range(overlap.position.y, overlap.end.y):
			var src: int = (y - delta.y) * bg.size.x + overlap.position.x - delta.x
			var dest := y * size.x + overlap.position.x
			for x in overlap.size.x:
				values[dest + x] = old_values[src + x]
		row[key] = Marshalls.raw_to_base64(values.to_byte_array())
	for i in range(1,data.layers.size()):
		data.layers[i].offset[0]+=delta.x
		data.layers[i].offset[1]+=delta.y
	return data

static func apply(ed,d: Dictionary,delta: Vector2i, previous: Dictionary = {}, keep_footprint := false, fill_terrain := "grass", fill_height := -1) -> void:
	if ed.layer_stack.layers.size() == 1:
		ed.replace_map(d, true, previous, keep_footprint)
		return
	var before: Dictionary = ed.map.to_dict() if previous.is_empty() else previous
	var layers: Dictionary = ed.layer_stack.export_layers()
	var next:=layer_data(ed,Vector2i(d.size[0],d.size[1]),delta,layers,fill_terrain,fill_height)
	var restore:=func(model,stack):
		ed.replace_map(model,false)
		if not stack.is_empty(): ed.layer_stack.import_layers(ed,stack)
	ed.replace_map(d, false, {}, keep_footprint)
	ed.layer_stack.import_layers(ed,next)
	ed.push_custom("地図の形",restore.bind(before,layers),restore.bind(d,next))
