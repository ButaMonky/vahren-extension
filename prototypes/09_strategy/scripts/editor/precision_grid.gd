extends RefCounted

# Cache map-space geometry so the two cameras can pan without rebuilding terrain.
const BLOCK:=16
var chunks:Dictionary={}
var source
var mode_key:=[]
var last_step:=1

func invalidate(rect:Rect2i) -> void:
	for area:Rect2i in chunks.keys():
		if area.grow(1).intersects(rect):chunks.erase(area)

func draw(ed,node:Node2D,pane,precision) -> void:
	if not ed.view.show_grid or ed.mode!="height" or (ed.view_mode!="iso" if pane==null else pane.projection!="iso"):return
	var opt:Dictionary=precision.options
	if not opt.ground and not opt.plane:return
	var zoom:float=ed.camera.zoom.x if pane==null else pane.zoom_value
	var stride:=int(opt.interval)
	while stride*ed.tileset.tile_h*zoom<10:stride*=2
	last_step=stride
	var h:int=precision.plane_height(ed)
	var key:=[ed.map,stride,h,opt.ground,opt.plane,ed.view.off]
	if key!=mode_key:mode_key=key;chunks.clear()
	var bounds:Rect2i=ed.display._bounds(ed) if pane==null else pane.visible_map_bounds()
	if not bounds.has_area():return
	var width:=1./zoom
	if pane!=null:
		var origin:Vector2=pane.project(Vector2.ZERO,0)-ed.view.world(0,0,0)*zoom
		node.draw_set_transform(origin,0,Vector2.ONE*zoom)
	var ground_color:=Color(String(opt.grid_color),float(opt.opacity))
	var plane_color:=Color(String(opt.plane_color),float(opt.opacity))
	var block:=maxi(BLOCK,stride)
	var end:Vector2i=(bounds.end-Vector2i.ONE)/block
	for y in range(bounds.position.y/block,end.y+1):
		for x in range(bounds.position.x/block,end.x+1):
			var area:=Rect2i(Vector2i(x,y)*block,Vector2i.ONE*block).intersection(Rect2i(0,0,ed.map.width,ed.map.height))
			if not chunks.has(area):chunks[area]=build(ed,area,stride,h,opt)
			var part:Array=chunks[area]
			if part[2]!=null:node.draw_mesh(part[2],null,Transform2D.IDENTITY,Color(0,0,0,.12*float(opt.opacity)))
			if not part[0].is_empty():node.draw_multiline(part[0],ground_color,width)
			if not part[1].is_empty():node.draw_multiline(part[1],plane_color,width)
	if pane!=null:node.draw_set_transform(Vector2.ZERO,0,Vector2.ONE)

func build(ed,area:Rect2i,stride:int,h:int,opt:Dictionary) -> Array:
	var ground:=PackedVector2Array();var plane:=PackedVector2Array();var shade:=PackedVector2Array()
	for y in range(area.position.y,area.end.y,stride):
		for x in range(area.position.x,area.end.x,stride):
			var a:=Vector2i(x,y)
			if ed.map.is_void(a):continue
			var b:=Vector2i(mini(x+stride,ed.map.width),mini(y+stride,ed.map.height))
			var points:=[a,Vector2i(b.x,y),b,Vector2i(x,b.y)]
			var hs:=PackedFloat32Array()
			if stride==1:hs=ed.view.renderer.corners_of(a)
			else:
				for p:Vector2i in points:hs.append(ed.map.h_at(p.min(Vector2i(ed.map.width-1,ed.map.height-1))))
			var corners:=PackedVector2Array()
			for i in 4:corners.append(ed.view.world(points[i].x,points[i].y,hs[i]))
			if opt.ground:
				for i in 4:ground.append(corners[i]);ground.append(corners[(i+1)%4])
			if opt.plane and ed.map.h_at(a)<h:
				for i in [0,1,2,0,2,3]:shade.append(corners[i])
	if opt.plane:
		for x in range(area.position.x,area.end.x+1,stride):plane.append(ed.view.world(x,area.position.y,h));plane.append(ed.view.world(x,area.end.y,h))
		for y in range(area.position.y,area.end.y+1,stride):plane.append(ed.view.world(area.position.x,y,h));plane.append(ed.view.world(area.end.x,y,h))
	var mesh:ArrayMesh
	if not shade.is_empty():
		var arrays:=[];arrays.resize(Mesh.ARRAY_MAX);arrays[Mesh.ARRAY_VERTEX]=shade
		mesh=ArrayMesh.new();mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	return [ground,plane,mesh]
