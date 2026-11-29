# 地図に残すマスと空白にするマスを、一筆単位で編集する。
extends RefCounted

const DIRECTIONS := [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]
const CORNERS := [Vector2i.ZERO, Vector2i.RIGHT, Vector2i.ONE, Vector2i.DOWN]
var pending: Dictionary = {}
var painting := false
var erase := false
var erase_selected := false
var new_terrain := "grass"
var new_height := -1  # 選ぶまでは開いている地図の海面を使う。
var sampler := preload("cell_brush_stroke.gd").new()
var outline: Dictionary = {}
var preview_bounds := Rect2i()

# 選択したマスにも、筆と同じ履歴と部分更新を使う。
func set_selected(ed,value: bool) -> void:
	if not ed.selection_mask.active: return
	pending.clear()
	for i in ed.selection_mask.values.size():
		if ed.selection_mask.values[i]>=0.5: pending[Vector2i(i%ed.map.width,i/ed.map.width)]=value
	apply(ed)

# 筆跡の内側で重なる辺を消し、下見には外周だけを残す。
func stamp(ed, center: Vector2i) -> void:
	for p: Vector2i in ed.brush_tools.stamp_cells(ed, center, erase or not ed.expand_void):
		if pending.has(p): continue
		pending[p] = not erase
		preview_bounds = preview_bounds.merge(Rect2i(p,Vector2i.ONE)) if preview_bounds.has_area() else Rect2i(p,Vector2i.ONE)
		var bits := 15
		for side in 4:
			var neighbor: Vector2i = p + DIRECTIONS[side]
			if not pending.has(neighbor): continue
			bits &= ~(1 << side)
			var rest := int(outline[neighbor]) & ~(1 << ((side + 2) % 4))
			if rest == 0: outline.erase(neighbor)
			else: outline[neighbor] = rest
		if bits != 0: outline[p] = bits

# 前の入力から筆の間隔だけ進むごとに、次の形を重ねる。
func stroke(ed, cell: Vector2i) -> void:
	for center in sampler.advance(cell): stamp(ed,center)
	ed._overlay.queue_redraw()

# 地図の外へ描くときも、操作した画面の投影で座標を求める。
func pointer(ed,event: InputEvent) -> bool:
	var world: Vector2 = ed.get_canvas_transform().affine_inverse() * event.position
	var cell: Vector2i = ed.ground_cell_at(world)
	if not ed.map.in_bounds(cell):
		if ed.split_view.enabled:
			var pane = ed.split_view.pane(ed.split_view.active)
			cell = Vector2i(pane.ground_plane(event.position-pane.global_position).floor())
		else: cell = Vector2i(ed.to_map(world).floor())
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			pending.clear()
			outline.clear()
			preview_bounds = Rect2i()
			painting = true
			erase = erase_selected or event.ctrl_pressed
			sampler.begin(ed,cell)
			stamp(ed,cell)
			ed._overlay.queue_redraw()
		elif painting:
			stroke(ed,cell)
			painting = false
			apply(ed)
		return true
	if painting and event is InputEventMouseMotion:
		stroke(ed,cell)
		return true
	return false

# 地図の寸法が変わるときだけ、レイヤーや地点を含む全体を移す。
func apply(ed) -> void:
	outline.clear()
	if pending.is_empty(): return
	var size := Vector2i(ed.map.width,ed.map.height)
	var bounds := Rect2i(Vector2i.ZERO,size)
	for p: Vector2i in pending:
		if pending[p] and not bounds.has_point(p):
			bounds = bounds.merge(Rect2i(p,Vector2i.ONE))
	if bounds.size == size:
		apply_inside(ed,bounds)
		return
	var delta := -bounds.position
	var old_map = ed.map
	var previous: Dictionary = old_map.editor_snapshot()
	var terrain_id := growth_terrain(ed)
	var level := growth_height(ed)
	var d: Dictionary = preload("resize_map.gd").grow_footprint(ed.map, previous, bounds.size, delta, pending, terrain_id, level)
	var marks := pending
	pending = {}
	var reuse_images := true
	if ed.layer_stack.layers.size() == 1:
		ed.minimap.prepare_growth(ed,delta)
		ed.replace_map(d,true,previous,ed._height_ui.selected_id == "footprint")
	else:
		reuse_images = preload("resize_map.gd").apply_layered_growth(ed,previous,d,delta,terrain_id,level)
	if reuse_images and ed.split_view.enabled and ed.overview.source == old_map:
		ed.overview._build(ed, delta, marks, level)

# 変更のあるマスだけを履歴に保存する。各マスは必ず反対の値に戻せる。
func apply_inside(ed, bounds: Rect2i) -> void:
	var cells: Array[Vector2i] = []
	var values := PackedByteArray()
	var dirty := Rect2i()
	for p: Vector2i in pending:
		var make_void := not bool(pending[p])
		if not bounds.has_point(p) or ed.map.is_void(p) == make_void: continue
		dirty = Rect2i(p,Vector2i.ONE) if cells.is_empty() else dirty.merge(Rect2i(p,Vector2i.ONE))
		cells.append(p)
		values.append(int(make_void))
	pending.clear()
	if cells.is_empty(): return
	write_inside(ed,cells,values,dirty,false)
	ed.push_custom("地図の形",write_inside.bind(ed,cells,values,dirty,true),write_inside.bind(ed,cells,values,dirty,false))

# 空白の情報・通行判定・各画面を更新し、地形や他のレイヤーを保持する。
func write_inside(ed, cells: Array[Vector2i], values: PackedByteArray, dirty: Rect2i, reverse: bool) -> void:
	var m = ed.map
	if m.void_cells.is_empty(): m.void_cells.resize(m.width*m.height)
	var made_void := false
	for i in cells.size():
		var v := values[i] ^ int(reverse)
		m.void_cells[m.idx(cells[i])] = v
		if v != 0: made_void = true
	if not made_void and not m.void_cells.has(1): m.void_cells.clear()
	m._edges.clear()
	m.refresh_auto_objects(dirty)
	ed.revision += 1
	ed.display.invalidate_rect(dirty)
	ed.precision.grid.invalidate(dirty)
	ed.view.terrain_changed(cells)
	if ed.overview.source == m: ed.overview.update_footprint(cells)
	ed.top_view.queue_redraw()
	ed._overlay.queue_redraw()

# 筆跡の外周を一度に描き、空白の市松模様は見えている所だけ描く。
func draw(ed,node: Node2D) -> void:
	if not outline.is_empty():
		draw_fill(ed,node)
		var lines := PackedVector2Array()
		for p: Vector2i in outline:
			var bits: int = outline[p]
			for side in 4:
				if bits & (1 << side):
					var a: Vector2i = p+CORNERS[side]
					var b: Vector2i = p+CORNERS[(side+1)%4]
					lines.append(ed._g(a.x,a.y))
					lines.append(ed._g(b.x,b.y))
		if not lines.is_empty(): node.draw_multiline(lines,Color.SALMON if erase else Color.SKY_BLUE,2.0/ed.camera.zoom.x)
	if ed.has_method("visible_map_bounds") or not ed.show_void or ed.view_mode=="top" or ed.overview.visible or ed.map.void_cells.is_empty(): return
	var r: Rect2i=ed.display._bounds(ed)
	for y in range(r.position.y,r.end.y):
		for x in range(r.position.x,r.end.x):
			if not ed.map.is_void(Vector2i(x,y)): continue
			var points:=PackedVector2Array()
			for v in [Vector2i.ZERO,Vector2i.RIGHT,Vector2i.ONE,Vector2i.DOWN]: points.append(ed.to_screen(x+v.x,y+v.y,0))
			node.draw_colored_polygon(points,Color(0.6,0.6,0.6,0.16 if (x+y)%2 else 0.08))

# 大きな筆が画面を覆っても、予定範囲の内部に地面に沿った横線を出す。
func draw_fill(ed,node: Node2D) -> void:
	var visible: Rect2i = ed.display._bounds(ed).intersection(preview_bounds)
	var zoom: float = ed.zoom_value if ed.has_method("visible_map_bounds") else ed.camera.zoom.x
	var stride := maxi(1,ceili(4.0 / (16.0 * zoom)))
	var lines := PackedVector2Array()
	for y in range(visible.position.y,visible.end.y,stride):
		for x in range(visible.position.x,visible.end.x,stride):
			if not pending.has(Vector2i(x,y)): continue
			lines.append(ed._g(x+0.18,y+0.5))
			lines.append(ed._g(x+0.82,y+0.5))
	if not lines.is_empty():
		var tint := Color.SALMON if erase else Color.SKY_BLUE
		node.draw_multiline(lines,Color(tint,0.8),2.0/ed.camera.zoom.x)

func growth_height(ed) -> int:
	return ed.map.sea if new_height < 0 else new_height


func growth_terrain(ed) -> String:
	if ed.map.terrain_defs.has(new_terrain): return new_terrain
	if ed.map.terrain_defs.has("grass"): return "grass"
	return ed.map.terrain_defs.keys().front()


func controls(ed,box: Container) -> void:
	if ed.map == null: return
	var modes := HBoxContainer.new()
	box.add_child(modes)
	var group := ButtonGroup.new()
	for remove:bool in [false,true]:
		var button := Button.new()
		button.text = "足場を消す" if remove else "足場を戻す"
		button.name = "EraseGround" if remove else "RestoreGround"
		button.toggle_mode = true
		button.button_group = group
		button.button_pressed = erase_selected == remove
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.pressed.connect(func(): erase_selected = remove)
		modes.add_child(button)
	for pair in [["地図の外に描いたら広げる","expand_void"],["保存時に外周の空白を切る","trim_void"],["空白を市松模様で表示","show_void"]]:
		var b:=CheckButton.new()
		b.text=pair[0]
		b.button_pressed=ed.get(pair[1])
		box.add_child(b)
		b.toggled.connect(func(v):
			ed.set(pair[1],v)
			ed.top_view.queue_redraw()
			ed._overlay.queue_redraw()
			ed.overview.material.set_shader_parameter("show_void",ed.show_void))
	var settings := GridContainer.new()
	settings.columns = 2
	box.add_child(settings)
	settings.add_child(ed.make_label("外周に足す地形"))
	var terrain := OptionButton.new()
	terrain.name = "NewGroundTerrain"
	terrain.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var selected := growth_terrain(ed)
	for id: String in ed.map.terrain_defs:
		terrain.add_item(ed.map.terrain_defs[id].get("name", id))
		terrain.set_item_metadata(terrain.item_count - 1, id)
		if id == selected: terrain.select(terrain.item_count - 1)
	terrain.item_selected.connect(func(i: int): new_terrain = terrain.get_item_metadata(i))
	settings.add_child(terrain)
	settings.add_child(ed.make_label("外周に足す高さ"))
	var height: SpinBox = ed._spin(0, 255, growth_height(ed))
	height.name = "NewGroundHeight"
	height.tooltip_text = "絶対高度 0〜255（この地図の海面は %d）" % ed.map.sea
	height.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	height.value_changed.connect(func(v: float): new_height = int(v))
	settings.add_child(height)
	box.add_child(ed.make_note("高さは絶対高度です。消した足場は元の地形・高さに戻ります。"))
	box.add_child(ed.make_note("「足場を消す」でなぞると穴になります。「足場を戻す」でも Ctrl を押している間は消せます。"))
