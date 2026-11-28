# 選択量が半分以上の領域の境界に動く点線を描き、部分選択はマスに薄く色を重ねる。
# 境界の座標は選択が変わったときだけ再計算し、画面への投影は表示方式に合わせる。
extends RefCounted

const CORNERS := [Vector2i.ZERO, Vector2i.RIGHT, Vector2i.ONE, Vector2i.DOWN]
const NEIGHBORS := [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]
var _source: EditorSelectionMask
var _revision := -1
var _edges: Array[Vector2i] = []
var _partial: Array[Vector2i] = []


# 0.5以上の面の外側にある辺と、薄く塗るマスを記録する。
func _rebuild(mask: EditorSelectionMask) -> void:
	_source = mask
	_revision = mask.revision
	_edges.clear()
	_partial.clear()
	_tint_texture = null
	_partial_tiles.clear()
	_meshes.clear()
	var width := mask.dimensions.x
	var height := mask.dimensions.y
	var weights := mask.values
	# 一色の区間は Packed 配列同士で一括比較する。地図の内側は1マスずつ投影しない。
	const BLOCK := 64
	var empty := PackedFloat32Array()
	empty.resize(BLOCK)
	var solid := empty.duplicate()
	solid.fill(1)
	var blocks := ceili(float(width)/BLOCK)
	var previous := PackedInt32Array()
	previous.resize(blocks)
	for y in height:
		var row := y*width
		var left := false
		for block in blocks:
			var start := block*BLOCK
			var end := mini(start+BLOCK,width)
			var samples := weights.slice(row+start,row+end)
			var kind := -1
			if samples == empty or (end-start<BLOCK and samples == empty.slice(0,end-start)): kind = 0
			elif samples == solid or (end-start<BLOCK and samples == solid.slice(0,end-start)): kind = 1
			if kind >= 0 and kind == previous[block]:
				if left != (kind==1): _edge(Vector2i(start,y),Vector2i(start,y+1))
				left = kind==1
				if left and y == height-1:
					for x in range(start,end): _edge(Vector2i(x,y+1),Vector2i(x+1,y+1))
			else:
				for x in range(start,end):
					var i := row+x
					var w := weights[i]
					var inside := w>=0.5
					if w>0 and w<1: _partial.append(Vector2i(x,y))
					if inside != left: _edge(Vector2i(x,y),Vector2i(x,y+1))
					if inside != (y>0 and weights[i-width]>=0.5): _edge(Vector2i(x,y),Vector2i(x+1,y))
					if y==height-1 and inside: _edge(Vector2i(x,y+1),Vector2i(x+1,y+1))
					left = inside
			previous[block] = kind
		if left: _edge(Vector2i(width,y),Vector2i(width,y+1))

func _edge(a: Vector2i,b: Vector2i) -> void:
	_edges.append(a)
	_edges.append(b)

const TILE := 32
var _tint_texture: ImageTexture
var _partial_tiles := {}
var _meshes := {}
var _projection := []

# 斜め表示では地面の高さに沿う三角形を使い、選択や地形が変わるまで再利用する。
func _draw_iso_tint(node: Node2D,ed,mask: EditorSelectionMask) -> void:
	if _partial_tiles.is_empty():
		for cell in _partial:
			var tile := cell/TILE
			if not _partial_tiles.has(tile): _partial_tiles[tile] = []
			_partial_tiles[tile].append(cell)
	var projection := [ed.map.get_instance_id(),ed.revision,(ed.overview.visible or ed.split_view.enabled) and ed.overview.source==ed.map]
	if projection != _projection:
		_projection = projection
		_meshes.clear()
	var viewport := node.get_viewport_rect()
	var screen: Rect2 = node.get_canvas_transform().affine_inverse()*viewport
	for tile: Vector2i in _partial_tiles:
		var p := tile*TILE
		var extent := Vector2i(TILE,TILE).min(mask.dimensions-p)
		var box := Rect2(ed.to_screen(p.x,p.y,0),Vector2.ZERO)
		for corner: Vector2i in CORNERS:
			var v := p+extent*corner
			box = box.expand(ed.to_screen(v.x,v.y,0))
			box = box.expand(ed.to_screen(v.x,v.y,255))
		if not box.intersects(screen,true): continue
		if not _meshes.has(tile): _meshes[tile] = _tile_mesh(ed,mask,_partial_tiles[tile])
		var mesh: ArrayMesh = _meshes[tile]
		if mesh.get_surface_count()>0: node.draw_mesh(mesh,null)

func _tile_mesh(ed,mask: EditorSelectionMask,cells: Array) -> ArrayMesh:
	var vertices := PackedVector2Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()
	for cell: Vector2i in cells:
		var start := vertices.size()
		var tint := Color(0.4,0.75,1,0.30*mask.values[cell.y*mask.dimensions.x+cell.x])
		for offset: Vector2i in CORNERS:
			vertices.append(ed._g(cell.x+offset.x,cell.y+offset.y))
			colors.append(tint)
		for j in [1,2]:
			if absf((vertices[start+j]-vertices[start]).cross(vertices[start+j+1]-vertices[start]))>0.001:
				indices.append(start)
				indices.append(start+j)
				indices.append(start+j+1)
	var mesh := ArrayMesh.new()
	if not indices.is_empty():
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX]=vertices
		arrays[Mesh.ARRAY_COLOR]=colors
		arrays[Mesh.ARRAY_INDEX]=indices
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	return mesh

func _draw_top_tint(node: Node2D, ed, mask: EditorSelectionMask) -> void:
	if _tint_texture == null:
		var img := Image.create_empty(mask.dimensions.x,mask.dimensions.y,false,Image.FORMAT_RGBA8)
		for cell in _partial:
			img.set_pixelv(cell,Color(0.4,0.75,1.0,0.30*mask.values[cell.y*mask.dimensions.x+cell.x]))
		_tint_texture = ImageTexture.create_from_image(img)
	node.draw_texture_rect(_tint_texture,Rect2(Vector2.ZERO,Vector2(mask.dimensions)*ed.TOP_CELL),false)


# 真上と斜めで同じ地図の辺を示す。白と黒の切れ目を時間で送る。
func draw(node: Node2D, ed, mask: EditorSelectionMask) -> void:
	if mask == null or not mask.active: return
	if mask != _source or mask.revision != _revision: _rebuild(mask)
	if ed.view_mode == "top" and _partial.size() >= 256:
		_draw_top_tint(node,ed,mask)
	elif _partial.size() >= 256:
		_draw_iso_tint(node,ed,mask)
	else:
		_draw_partial(node,ed,mask)
	_draw_edges(node,ed)

func _draw_partial(node: Node2D, ed, mask: EditorSelectionMask) -> void:
	for cell in _partial:
		var corners := PackedVector2Array()
		for offset: Vector2i in CORNERS:
			corners.append(ed._g(cell.x + offset.x, cell.y + offset.y))
		var tint := Color(0.4, 0.75, 1.0, 0.30 * mask.value(cell))
		for j in [1, 2]:
			if absf((corners[j] - corners[0]).cross(corners[j + 1] - corners[0])) > 0.001:
				node.draw_colored_polygon(PackedVector2Array([corners[0], corners[j], corners[j + 1]]), tint)

func _draw_edges(node: Node2D, ed) -> void:
	var dark := PackedVector2Array()
	var light := PackedVector2Array()
	var zoom: float = ed.camera.zoom.x
	var dash := 4.0 / zoom
	var phase := fmod(Time.get_ticks_msec() * 0.016, 8.0) / zoom
	for i in range(0, _edges.size(), 2):
		var start: Vector2 = ed._g(_edges[i].x, _edges[i].y)
		var end: Vector2 = ed._g(_edges[i + 1].x, _edges[i + 1].y)
		dark.append(start)
		dark.append(end)
		var length := start.distance_to(end)
		if length <= 0.0: continue
		var direction := start.direction_to(end)
		var at := -phase
		while at < length:
			if at + dash > 0.0:
				light.append(start + direction * maxf(at, 0.0))
				light.append(start + direction * minf(at + dash, length))
			at += dash * 2.0
	if not dark.is_empty(): node.draw_multiline(dark, Color.BLACK, 1.5 / zoom)
	if not light.is_empty(): node.draw_multiline(light, Color.WHITE, 1.5 / zoom)
