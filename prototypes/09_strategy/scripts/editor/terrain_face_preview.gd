# 筆やダイアログが対象にしたマスから、本当に段差のある辺だけを集める。
# 表示が二つある場合も同じ辺を投影し、ステータスの件数とそろえる。
extends RefCounted

var count := 0
var _faces: Array[Vector3i] = []
var _key := []
var _manual := false
var _cells: Array[Vector2i] = []
const DIRS := [Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT, Vector2i.UP]
const EDGES := [[1,2,0,3], [3,2,0,1], [0,3,1,2], [0,1,3,2]]
const CORNERS := [Vector2i.ZERO, Vector2i.RIGHT, Vector2i.ONE, Vector2i.DOWN]


func set_cells(_ed, cells) -> void:
	_manual = true
	_cells.clear()
	for c: Vector2i in cells: _cells.append(c)
	_key.clear()


func clear_cells(_ed) -> void:
	_manual = false
	_cells.clear()
	_key.clear()


func active(ed) -> bool:
	return ed.mode == "terrain" and ed._height_ui.terrain_target.side and (_manual or ed._height_ui.is_surface_tool()) and not ed.selection_tool().pasting


func refresh(ed) -> void:
	if not active(ed):
		_key.clear()
		count = 0
		_faces.clear()
		return
	var tool = ed.tools[ed._tool_numbers.tool_terrain]
	var similar: bool = tool.paint_kind == "fill" and tool.settings.get("fill") == "similar"
	var whole: bool = tool.paint_kind in ["fill", "gradient"] and not similar
	var anchor: Vector2i = Vector2i.ZERO if (_manual or whole) and ed.map.in_bounds(ed._hover) else ed._hover
	var layer: Dictionary = ed.layer_stack.layers[ed.layer_stack.selected]
	var key := [ed.map, ed.revision, anchor, ed._height_ui.selected_id, tool.shape, tool.start, ed._painting,
			ed.brush_diameter, tool.tip_index, ed.symmetry_mode, ed.symmetry_center, ed.layer_stack.selected, ed.selection_mask.revision,
			ed.mask_enabled, layer.lock_content, tool.settings.get("target"), tool.settings.get("ids", []).duplicate(),
			ed._height_ui.terrain_target.cover, tool.settings.get("fill", "selection"), Input.is_key_pressed(KEY_SHIFT)]
	if key == _key: return
	_key = key
	_faces.clear()
	if not layer.lock_content:
		for c: Vector2i in (_cells if _manual else _brush_cells(ed, tool)):
			if not ed.map.in_bounds(c) or (ed.mask_enabled and ed.is_masked(c)) or ed.selection_weight(c) < .5: continue
			if ed.layer_stack.local_index(layer, c) < 0: continue
			if not _manual and not tool.paint_engine._allowed(ed, c, "side"): continue
			for dir: Vector2i in ed._height_ui.terrain_target.face_edges(ed, c):
				_faces.append(Vector3i(c.x, c.y, DIRS.find(dir)))
	count = _faces.size()


func _brush_cells(ed, tool) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	if not ed.map.in_bounds(ed._hover) or not ed._height_ui.selected_id in ed._height_ui.Catalog.TERRAIN_PAINT: return result
	if tool.paint_kind in ["fill", "gradient"]:
		var region: Rect2i = tool.paint_engine._paint_bounds(ed)
		var similar: EditorSelectionMask
		if tool.paint_kind == "fill" and tool.settings.get("fill", "selection") == "similar":
			similar = ed.selection_ui.range_result(ed, ed._hover, true)
			region = region.intersection(similar.bounds())
		var heights: PackedInt32Array = ed.map.heights
		var width: int = ed.map.width
		var height: int = ed.map.height
		for y in range(region.position.y, region.end.y):
			for x in range(region.position.x, region.end.x):
				# 平地は一括走査で通過し、大きな地図でも候補に全マスを保存しない。
				var i := y * width + x
				var h := heights[i]
				if x > 0 and x + 1 < width and y > 0 and y + 1 < height and heights[i-1] >= h and heights[i+1] >= h and heights[i-width] >= h and heights[i+width] >= h: continue
				var c := Vector2i(x,y)
				if similar == null or similar.value(c) >= .5: result.append(c)
		return result
	if ed._painting and tool.uses_shape():
		tool._prepare()
		if tool.shape == 1:
			var rect: Rect2i = tool.outline.intersection(Rect2i(0,0,ed.map.width,ed.map.height))
			for y in range(rect.position.y, rect.end.y):
				for x in range(rect.position.x, rect.end.x): result.append(Vector2i(x,y))
		else: result.assign(tool.cells)
	else: result = ed.brush_cells(ed._hover)
	return ed.symmetry_cells(result) if ed._uses_symmetry() else result


func _corners(ed, view, c: Vector2i, split: bool) -> PackedFloat32Array:
	if view.view_mode == "iso" and not split and not ed.overview.visible:
		return ed._height_ui.terrain_target.face_corners(ed, c)
	# 縮小図と二画面は平らな段で描画し、台の下と空白を高さ0に置く。
	var h: float = ed.map.h_at(c) if ed.map.in_bounds(c) and not ed.map.is_void(c) else 0.0
	return PackedFloat32Array([h,h,h,h])


func draw(ed, node: Node2D, pane = null) -> void:
	refresh(ed)
	if count == 0: return
	var view = pane if pane != null else ed
	var scale: float = 1.0 if pane != null else ed.camera.zoom.x
	var edges := PackedVector2Array()
	for face in _faces:
		var c := Vector2i(face.x,face.y)
		if pane != null and not pane.visible_map_bounds().has_point(c): continue
		var ids: Array = EDGES[face.z]
		var a: Vector2i = c + CORNERS[ids[0]]
		var b: Vector2i = c + CORNERS[ids[1]]
		var top := _corners(ed, view, c, pane != null)
		var p: Vector2 = view.to_screen(a.x, a.y, top[ids[0]])
		var q: Vector2 = view.to_screen(b.x, b.y, top[ids[1]])
		edges.append(p)
		edges.append(q)
		# 手前向きの面は縦の面積も光らせる。真上・奥向きはその上端を示す。
		if view.view_mode == "iso" and face.z < 2:
			var neighbor: Vector2i = c + DIRS[face.z]
			var lower := _corners(ed, view, neighbor, pane != null)
			var r: Vector2 = view.to_screen(b.x,b.y,minf(top[ids[1]],lower[ids[3]]))
			var s: Vector2 = view.to_screen(a.x,a.y,minf(top[ids[0]],lower[ids[2]]))
			if p.distance_squared_to(s) + q.distance_squared_to(r) > .01:
				if p.distance_squared_to(s) < .001: node.draw_colored_polygon(PackedVector2Array([p,q,r]), Color(.25,1,.84,.48))
				elif q.distance_squared_to(r) < .001: node.draw_colored_polygon(PackedVector2Array([p,q,s]), Color(.25,1,.84,.48))
				else: node.draw_colored_polygon(PackedVector2Array([p,q,r,s]), Color(.25,1,.84,.48))
	if not edges.is_empty(): node.draw_multiline(edges, Color("#8affdf"), 2.0 / scale)
