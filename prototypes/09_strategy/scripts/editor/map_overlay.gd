# 表示範囲の地形を色と線に変換し、同じ範囲なら描画データを再利用する。
extends RefCounted
var flags := 0
const BLOCK := 6
const FLAG_MASK := 8          # 守った所（TASK-033）
const FLAG_CONTOUR := 16      # 等高線（TASK-035）
const Contours := preload("contours.gd")
const TopView := preload("top_view.gd")
var contour_step := 6
var clines := PackedVector2Array()
var cmajor := PackedVector2Array()
var cache := {}
var last_bounds := Rect2i()
var last_flags := 0
var mesh: ArrayMesh
var border_lines:Array=[]
var lines := PackedVector2Array()
var height_revision := -1
var aux_dirty:=Rect2i()
var aux_reset:=true
var peak := 0
var elapsed_us := 0

# 表示メニューを作る。
func menu(ed = null) -> MenuButton:
	var button := MenuButton.new()
	button.text = "表示"
	button.set_disable_shortcuts(true)
	var popup := button.get_popup()
	popup.hide_on_checkable_item_selection = false
	var titles := ["高さの色分け","通れない所","崖","守った所","等高線","坂/崖の指定"]
	for title in titles: popup.add_check_item(title)
	popup.add_separator("等高線の間隔")
	var first := popup.item_count
	for st in Contours.STEPS: popup.add_radio_check_item("高さ %d ごと" % st)
	var split_start := popup.item_count
	if ed != null:
		popup.add_separator()
		split_start = popup.item_count
		popup.add_radio_check_item("1 画面")
		popup.add_radio_check_item("2 画面（左に真上・右に斜め）")
		popup.add_check_item("見ている所を合わせる")
		popup.add_check_item("境目のなじませ")
	var refresh := func():
		if ed != null:
			for i in 2:
				var target := split_start + i
				popup.set_item_accelerator(target, KEY_MASK_SHIFT | KEY_F2 if (i == 1) != ed.split_view.enabled else 0)
				popup.set_item_tooltip(target, "1画面と2画面を切り替える（Shift+F2）")
			popup.set_item_checked(split_start,not ed.split_view.enabled)
			popup.set_item_checked(split_start+1,ed.split_view.enabled)
			popup.set_item_checked(split_start+2,ed.split_view.linked)
			popup.set_item_checked(split_start+3,ed.terrain_blend_enabled)
		for i in titles.size(): popup.set_item_checked(i,(flags & (1 << i)) != 0)
		for k in Contours.STEPS.size(): popup.set_item_checked(first+k,Contours.STEPS[k] == contour_step)
	popup.index_pressed.connect(func(i: int):
		if i < titles.size():
			flags ^= 1 << i
		elif ed != null and i >= split_start:
			if i == split_start+3: ed.set_terrain_blend_enabled(not ed.terrain_blend_enabled)
			elif i == split_start+2: ed.split_view.set_linked(not ed.split_view.linked)
			else: ed.split_view.set_enabled(i == split_start+1)
		elif i >= first and i < first+Contours.STEPS.size():
			set_contour_step(Contours.STEPS[i-first])
		refresh.call())
	popup.about_to_popup.connect(refresh)
	return button

# 高さを青・緑・黄・赤の間で補間する。
func _color(h: int) -> Color:
	var t := 3.0*h/maxi(1,peak)
	var colors := [Color.BLUE,Color.GREEN,Color.YELLOW,Color.RED]
	var i := mini(2,floori(t))
	return Color(colors[i].lerp(colors[i+1],t-i),0.35)

# 画面の四隅を地図に逆投影する。
func _bounds(ed) -> Rect2i:
	if ed.has_method("visible_map_bounds"):return ed.visible_map_bounds()
	if ed.view_mode == "top":
		return TopView.visible_cells(ed)
	var screen: Rect2 = ed.view.cull_rect
	var box := Rect2(ed.to_map(screen.position),Vector2.ZERO)
	for point in [screen.end,Vector2(screen.position.x,screen.end.y),Vector2(screen.end.x,screen.position.y)]:
		box = box.expand(ed.to_map(point))
	var lo := Vector2i(box.position.floor())-Vector2i(2,2)
	var hi := Vector2i(box.end.ceil())+Vector2i(3,3)
	return Rect2i(lo,hi-lo).intersection(Rect2i(0,0,ed.map.width,ed.map.height))

# 地形の頂点をまとめ、面と崖線を一括描画する。
func draw(ed,node: Node2D) -> void:
	if flags == 0: return
	var tick := Time.get_ticks_usec()
	var bounds := _bounds(ed)
	if flags != last_flags:
		clear()
		last_flags = flags
	if flags & 1 and height_revision != ed.revision:
		height_revision = ed.revision
		var maximum := 0
		for h in ed.map.heights: maximum = maxi(maximum,h)
		if maximum != peak: cache.clear()
		peak = maximum
	if bounds != last_bounds:
		for area in cache.keys():
			if not bounds.encloses(area) or area.size != Vector2i.ONE*BLOCK: cache.erase(area)
		last_bounds = bounds
	var first := bounds.position / BLOCK
	var last := (bounds.end - Vector2i.ONE) / BLOCK
	for y in range(first.y,last.y+1):
		for x in range(first.x,last.x+1):
			var area := Rect2i(Vector2i(x,y)*BLOCK,Vector2i.ONE*BLOCK).intersection(bounds)
			if not cache.has(area):
				if bounds.get_area()>1024 and Time.get_ticks_usec()-tick > 2400: continue
				_build(ed,area)
				cache[area] = [mesh,lines,clines,cmajor,border_lines]
			var part: Array = cache[area]
			if part[0] != null: node.draw_mesh(part[0],null)
			if not part[2].is_empty(): node.draw_multiline(part[2],Color(1,1,1,0.45),1.0)
			if not part[3].is_empty(): node.draw_multiline(part[3],Color(1,1,1,0.8),2.0)
			if not part[1].is_empty(): node.draw_multiline(part[1],Color.RED,1.5)
			if flags&32 and ed.camera.zoom.x*ed.TOP_CELL>=2:
				for v in 3:
					if not part[4][v].is_empty():node.draw_multiline(part[4][v],ed.edge_slope.COLORS[v],2./ed.camera.zoom.x)
	elapsed_us = Time.get_ticks_usec()-tick

# 等高線の間隔を変える（描き直す）
func set_contour_step(st: int) -> void:
	if st != contour_step:
		contour_step = st
		cache.clear()


# 地図の交換時には古い形状を解放する。
func clear() -> void:
	aux_reset=true
	cache.clear()
	height_revision = -1

# 高さが周囲の角にも影響するため、変更部分の周囲を作り直す。
func invalidate(changed: Array) -> void:
	if changed.is_empty(): return
	var r := Rect2i(changed[0],Vector2i.ONE)
	for c in changed: r = r.merge(Rect2i(c,Vector2i.ONE))
	invalidate_rect(r)

func invalidate_rect(r: Rect2i) -> void:
	aux_dirty=aux_dirty.merge(r) if aux_dirty.has_area() else r
	invalidate_height_rect(r)

func invalidate_height_rect(r:Rect2i) -> void:
	r = r.grow(2)
	for area in cache.keys():
		if r.intersects(area): cache.erase(area)

# 見えている範囲だけ頂点を作る。
func _build(ed,bounds: Rect2i) -> void:
	var m = ed.map
	border_lines=[PackedVector2Array(),PackedVector2Array(),PackedVector2Array()]
	var vertices := PackedVector2Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()
	lines = PackedVector2Array()
	clines = PackedVector2Array()
	cmajor = PackedVector2Array()
	var step: int = ed.data.rules.max_step
	for y in range(bounds.position.y,bounds.end.y):
		for x in range(bounds.position.x,bounds.end.x):
			var c := Vector2i(x,y)
			var i: int = m.idx(c)
			var hs: PackedFloat32Array = ed.corners(c)
			var pts := PackedVector2Array([ed.to_screen(x,y,hs[0]),ed.to_screen(x+1,y,hs[1]),ed.to_screen(x+1,y+1,hs[2]),ed.to_screen(x,y+1,hs[3])])
			if flags&32:
				for axis in 2:
					var b:=c+(Vector2i.RIGHT if axis==0 else Vector2i.DOWN)
					if not m.in_bounds(b):continue
					var value:int=m.borders.get_value(c,b,m.width)
					if value!=0 or m.looks_steep(c,b):border_lines[value].append_array(ed.edge_slope.endpoints(ed,Vector3i(x,y,axis)))
			var col := _color(m.heights[i]) if flags & 1 else Color.TRANSPARENT
			if flags & 2 and not m._open(c): col = col.blend(Color(1,0,0,0.45))
			if flags & FLAG_MASK and i < ed.mask.size() and ed.mask[i] == 1: col = col.blend(Color(0.2,0.45,1,0.45))
			if col.a > 0:
				var off := vertices.size()
				vertices.append_array(pts)
				for k in 4: colors.append(col)
				for k in [0,1,2,0,2,3]: indices.append(off+k)
			if flags & 4:
				if x+1 < m.width and absi(m.heights[i]-m.heights[i+1]) > step: lines.append_array([pts[1],pts[2]])
				if y+1 < m.height and absi(m.heights[i]-m.heights[i+m.width]) > step: lines.append_array([pts[2],pts[3]])
	if flags & FLAG_CONTOUR:
		for e in Contours.edges(m,bounds,contour_step):
			var c: Vector2i = e[0]
			var hs: PackedFloat32Array = ed.corners(c)
			var seg: PackedVector2Array
			if e[1] == 0: seg = PackedVector2Array([ed.to_screen(c.x+1,c.y,hs[1]),ed.to_screen(c.x+1,c.y+1,hs[2])])
			else: seg = PackedVector2Array([ed.to_screen(c.x+1,c.y+1,hs[2]),ed.to_screen(c.x,c.y+1,hs[3])])
			if e[2]: cmajor.append_array(seg)
			else: clines.append_array(seg)
	mesh = null
	if not indices.is_empty():
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = vertices
		arrays[Mesh.ARRAY_COLOR] = colors
		arrays[Mesh.ARRAY_INDEX] = indices
		mesh = ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
