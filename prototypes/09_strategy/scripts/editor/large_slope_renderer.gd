extends "../slope_renderer.gd"
# 詳細な地形の模様・岸・角のキャッシュは、画面と重なる地図の部分だけに持つ。
var patch
var bounds:=Rect2i()
var _dirty_patch := Rect2i()

func setup(source,tiles: TilesetRes,_climb: int) -> void:
	_map=source;_ts=tiles
	_blend_enabled = source.show_terrain_blend
	_hw=tiles.tile_w/2;_hh=tiles.tile_h/2;_px=tiles.step_px
	patch=null
	bounds=Rect2i()

func local_view(rect:Rect2,off:Vector2) -> Rect2i:
	var lo:=Vector2i(_map.width,_map.height)
	var hi:=Vector2i.ZERO
	for p:Vector2 in [rect.position,rect.end,Vector2(rect.position.x,rect.end.y),Vector2(rect.end.x,rect.position.y)]:
		for height in [0,255]:
			var v:=p-off+Vector2(0,height*_px)
			var point:=Vector2((v.x/_hw+v.y/_hh)*0.5,(v.y/_hh-v.x/_hw)*0.5)
			lo=lo.min(Vector2i(point.floor()))
			hi=hi.max(Vector2i(point.ceil()))
	return Rect2i(lo,hi-lo+Vector2i.ONE).grow(2).intersection(Rect2i(0,0,_map.width,_map.height))

func build(needed:Rect2i) -> void:
	bounds=needed.grow(12).intersection(Rect2i(0,0,_map.width,_map.height))
	var m:=preload("../battle_map.gd").new()
	m.width=bounds.size.x;m.height=bounds.size.y
	m.visual_threshold=_map.visual_threshold
	m.show_terrain_blend=_blend_enabled
	m.terrain_defs=_map.terrain_defs
	m.visual_seed=_map.visual_seed
	m.variant_origin=_map.variant_origin+bounds.position
	m.refresh_variant_rules()
	var size:=bounds.get_area()
	m.terrain.resize(size);m.heights.resize(size);m.edge.resize(size);m.blocked.resize(size)
	if not _map.void_cells.is_empty():m.void_cells.resize(size)
	for y in m.height:
		var j:int=_map.idx(bounds.position+Vector2i(0,y))
		for x in m.width:
			var i:=y*m.width+x
			m.terrain[i]=_map.terrain[j+x];m.heights[i]=_map.heights[j+x];m.edge[i]=_map.edge[j+x];m.blocked[i]=_map.blocked[j+x]
			if _map.variant_pins.has(j+x): m.variant_pins[i] = _map.variant_pins[j+x]
			if not m.void_cells.is_empty():m.void_cells[i]=_map.void_cells[j+x]
			if _map.cover.has(j+x): m.cover[i] = _map.cover[j+x]
			if _map.side.has(j+x): m.side[i] = _map.side[j+x]
	m.borders.read(_map.borders.export_at(_map.width,bounds.size,-bounds.position),bounds.size)
	patch=preload("../slope_renderer.gd").new()
	patch.setup(m,_ts,_map.visual_threshold)
	_dirty_patch = Rect2i()

func draw_rect(canvas:CanvasItem,rect:Rect2,off:Vector2,depth:bool) -> void:
	var needed:=local_view(rect,off)
	if not needed.has_area():return
	if not patch or not bounds.encloses(needed): build(needed)
	elif _dirty_patch.has_area(): _update_dirty_patch()
	patch.draw_rect(canvas,rect,off+proj(bounds.position.x,bounds.position.y,0),depth)

func ground_at(x:float,y:float) -> float:
	var c := Vector2i(floori(x),floori(y))
	if patch and bounds.has_point(c) and not _dirty_patch.has_point(c):
		return patch.ground_at(x-bounds.position.x,y-bounds.position.y)
	return _map.h_at(Vector2i(floori(x),floori(y)).clamp(Vector2i.ZERO,Vector2i(_map.width-1,_map.height-1)))

func corners_of(c:Vector2i) -> PackedFloat32Array:
	if patch and bounds.has_point(c) and not _dirty_patch.has_point(c):return patch.corners_of(c-bounds.position)
	var h:=ground_at(c.x+0.5,c.y+0.5)
	return PackedFloat32Array([h,h,h,h])

# 大きな地図でも一筆だけで画面全体の模様を組み直さない。
func update_cells(cells:Array) -> Rect2i:
	if patch:
		for c: Vector2i in cells:
			if bounds.has_point(c): mark_dirty(Rect2i(c,Vector2i.ONE))
	return _dirty_patch


# 非表示の画面には、次に描くときの変更範囲だけ残す。
func mark_dirty(rect: Rect2i) -> void:
	if not patch: return
	var dirty := rect.intersection(bounds)
	if dirty.has_area():
		_dirty_patch = _dirty_patch.merge(dirty) if _dirty_patch.has_area() else dirty


# 表示区画の小さな地図に差分を反映し、通常の詳細描画と同じ変更処理を通す。
func _update_dirty_patch() -> void:
	var local = patch._map
	if not _map.void_cells.is_empty() and local.void_cells.is_empty():
		local.void_cells.resize(local.width*local.height)
	var cells: Array[Vector2i] = []
	for y in range(_dirty_patch.position.y,_dirty_patch.end.y):
		for x in range(_dirty_patch.position.x,_dirty_patch.end.x):
			var cell := Vector2i(x,y)
			var at := cell-bounds.position
			var target: int = local.idx(at)
			var src: int = _map.idx(cell)
			local.terrain[target] = _map.terrain[src]
			local.heights[target] = _map.heights[src]
			local.edge[target] = _map.edge[src]
			local.blocked[target] = _map.blocked[src]
			if _map.variant_pins.has(src): local.variant_pins[target] = _map.variant_pins[src]
			else: local.variant_pins.erase(target)
			if not local.void_cells.is_empty(): local.void_cells[target] = int(_map.is_void(cell))
			for key in ["cover","side"]:
				var values: Dictionary = local.get(key)
				if _map.get(key).has(src): values[target] = _map.get(key)[src]
				else: values.erase(target)
			for key in ["horizontal","vertical"]:
				var values: Dictionary = local.borders.get(key)
				if _map.borders.get(key).has(src): values[target] = _map.borders.get(key)[src]
				else: values.erase(target)
			cells.append(at)
	patch.update_cells(cells)
	_dirty_patch = Rect2i()


# 現在の区画と、次に作る区画の表示設定を合わせる。
func set_blend_enabled(enabled: bool) -> void:
	_blend_enabled = enabled
	if patch:
		patch._map.show_terrain_blend = enabled
		patch.set_blend_enabled(enabled)


# 今の区画の種と固定を同期する。画面の外は次にその区画を開いたときに読む。
func refresh_tile_variants(rect: Rect2i) -> void:
	if patch == null: return
	var area := rect.intersection(bounds) if rect.has_area() else bounds
	if not area.has_area(): return
	var m = patch._map
	m.visual_seed = _map.visual_seed
	for y in range(area.position.y,area.end.y):
		for x in range(area.position.x,area.end.x):
			var c := Vector2i(x,y)
			var index: int = _map.idx(c)
			var small: int = m.idx(c-bounds.position)
			if _map.variant_pins.has(index): m.variant_pins[small] = _map.variant_pins[index]
			else: m.variant_pins.erase(small)
	patch.refresh_tile_variants(Rect2i(area.position-bounds.position,area.size))
