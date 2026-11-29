extends "../slope_renderer.gd"
# 詳細な地形の模様・岸・角のキャッシュは、画面と重なる地図の部分だけに持つ。
var patch
var bounds:=Rect2i()

func setup(source,tiles: TilesetRes,_climb: int) -> void:
	_map=source;_ts=tiles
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
	m.terrain_defs=_map.terrain_defs
	var size:=bounds.get_area()
	m.terrain.resize(size);m.heights.resize(size);m.edge.resize(size);m.blocked.resize(size)
	if not _map.void_cells.is_empty():m.void_cells.resize(size)
	for y in m.height:
		var j:int=_map.idx(bounds.position+Vector2i(0,y))
		for x in m.width:
			var i:=y*m.width+x
			m.terrain[i]=_map.terrain[j+x];m.heights[i]=_map.heights[j+x];m.edge[i]=_map.edge[j+x];m.blocked[i]=_map.blocked[j+x]
			if not m.void_cells.is_empty():m.void_cells[i]=_map.void_cells[j+x]
			if _map.cover.has(j+x): m.cover[i] = _map.cover[j+x]
			if _map.side.has(j+x): m.side[i] = _map.side[j+x]
	m.borders.read(_map.borders.export_at(_map.width,bounds.size,-bounds.position),bounds.size)
	patch=preload("../slope_renderer.gd").new()
	patch.setup(m,_ts,_map.visual_threshold)

func draw_rect(canvas:CanvasItem,rect:Rect2,off:Vector2,depth:bool) -> void:
	var needed:=local_view(rect,off)
	if not needed.has_area():return
	if not patch or not bounds.encloses(needed):build(needed)
	patch.draw_rect(canvas,rect,off+proj(bounds.position.x,bounds.position.y,0),depth)

func ground_at(x:float,y:float) -> float:
	if patch and bounds.has_point(Vector2i(floori(x),floori(y))):
		return patch.ground_at(x-bounds.position.x,y-bounds.position.y)
	return _map.h_at(Vector2i(floori(x),floori(y)).clamp(Vector2i.ZERO,Vector2i(_map.width-1,_map.height-1)))

func corners_of(c:Vector2i) -> PackedFloat32Array:
	if patch and bounds.has_point(c):return patch.corners_of(c-bounds.position)
	var h:=ground_at(c.x+0.5,c.y+0.5)
	return PackedFloat32Array([h,h,h,h])

func update_cells(cells:Array) -> Rect2i:
	if patch:
		for c in cells:
			if bounds.has_point(c):patch=null;break
	return bounds
