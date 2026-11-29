extends RefCounted

const TOOLS:=["pencil","brush","ink","eraser","airbrush","blur","stamp","heal","smudge","dodge","mask","fix","footprint","edge_slope"]
const HARD:=["pencil","mask","footprint","edge_slope"]
var stamp_key:Array=[]
var offsets:Array[Vector2i]=[]
var projections:Dictionary={}
var outline_key:Array=[]
var loops:Array[PackedVector2Array]=[]

func terrain_brush(ed) -> bool:
	return ed.mode == "terrain" and ed.tool_i == ed._tool_numbers.tool_terrain and not ed.tools[ed.tool_i].uses_shape()

func options(ed) -> Dictionary:
	return ed.tools[ed.tool_i].tip_options() if terrain_brush(ed) else ed._height_ui.paint_options()

func enabled(ed) -> bool:
	if terrain_brush(ed): return true
	var id:String=ed._height_ui.selected_id
	return ed.mode=="height" and id in TOOLS and (id!="edge_slope" or ed.edge_slope.method==1)

func settings(wb) -> void:
	wb._paint_tip()
	wb._paint_geometry(wb._preview)
	wb._paint_number(wb._preview,"間隔","PaintSpacing","spacing",1,1000,1,"%")

func stamp_cells(ed,center:Vector2i,clip:=true) -> Array[Vector2i]:
	var opt:Dictionary=options(ed)
	var signature:=[ed.brush_diameter,opt.shape,opt.angle,opt.aspect]
	if signature!=stamp_key:
		stamp_key=signature;offsets.clear()
		var size:int=ed.brush_diameter
		var half:=size*.5
		var axes:Vector2=Vector2(minf(1,opt.aspect),1./maxf(1,opt.aspect))*half
		var angle:=deg_to_rad(float(opt.angle))
		var shift:=Vector2.ONE*.5 if size%2==0 else Vector2.ZERO
		var rx:=ceili(absf(cos(angle))*axes.x+absf(sin(angle))*axes.y)
		var ry:=ceili(absf(sin(angle))*axes.x+absf(cos(angle))*axes.y)
		for y in range(-ry,ry+2):
			for x in range(-rx,rx+2):
				var local:Vector2=(Vector2(x,y)-shift).rotated(-angle)/axes
				if contains_tip(opt.shape,local):offsets.append(Vector2i(x,y))
	var cells:Array[Vector2i]=[]
	for offset in offsets:
		var p:=center+offset
		if not clip or ed.map.in_bounds(p):cells.append(p)
	return cells

# 硬さまでは一定、外周までをなだらかに弱める。
func weight(opt:Dictionary,c:Vector2i,center:Vector2i) -> float:
	if opt.hardness>=1:return 1.
	var delta:=Vector2(c-center)-(Vector2.ONE*.5 if int(opt.diameter)%2==0 else Vector2.ZERO)
	var axes:Vector2=Vector2(minf(1,opt.aspect),1./maxf(1,opt.aspect))*float(opt.diameter)*.5
	var local:Vector2=delta.rotated(-deg_to_rad(opt.angle))/axes
	var r:float=local.length()/edge_radius(opt.shape,local.angle())
	if opt.shape=="ring":r=absf(r-.75)*4.
	return 1.-smoothstep(opt.hardness,1.,r)

func edge_radius(shape:String,angle:float) -> float:
	match shape:
		"square":return 1./maxf(absf(cos(angle)),absf(sin(angle)))
		"diamond":return 1./(absf(cos(angle))+absf(sin(angle)))
		"star":return .7+.3*cos(5.*(angle+PI*.5))
		"rough":return .78+.13*cos(13.*angle)+.09*cos(23.*angle)
	return 1.

func contains_tip(shape:String,point:Vector2) -> bool:
	var dist:=point.length()
	return dist<=edge_radius(shape,point.angle())+.00001 and (shape!="ring" or dist>=.5-.00001)

func contours(opt:Dictionary) -> Array[PackedVector2Array]:
	var key:=[opt.shape,opt.angle,opt.aspect,opt.diameter]
	if key==outline_key:return loops
	outline_key=key;loops.clear()
	var axes:Vector2=Vector2(minf(1,opt.aspect),1./maxf(1,opt.aspect))*float(opt.diameter)*.5
	var count:=clampi(ceili(PI*opt.diameter/8.)*8,64,4096)
	for radius:float in ([1.,.5] if opt.shape=="ring" else [1.]):
		var ring:=PackedVector2Array()
		for i in count:
			var angle:=TAU*i/count
			ring.append((Vector2.from_angle(angle)*edge_radius(opt.shape,angle)*radius*axes).rotated(deg_to_rad(opt.angle)))
		ring.append(ring[0]);loops.append(ring)
	return loops

func project(ed,canvas,point:Vector2) -> Vector2:
	return canvas._g(point.x,point.y) if canvas else ed._g(point.x,point.y)

func draw(ed,node:Node2D,canvas=null) -> Array[PackedVector2Array]:
	var lines:Array[PackedVector2Array]=[]
	if not ed.map.in_bounds(ed._hover):return lines
	var opt:Dictionary=options(ed)
	var center:=Vector2(ed._hover)+Vector2.ONE*(1. if ed.brush_diameter%2==0 else .5)
	if opt.tool in ["brush","airbrush","ink","eraser"] and not ed._height_ui.selected_id in HARD:
		# 実際の一筆と同じ小数の入力座標を使い、画面の整数画素への丸めを挟まない。
		var pointer: Vector2 = ed.tool_cursor.pos
		if not ed.get_viewport_rect().has_point(pointer): pointer = ed.get_viewport().get_mouse_position()
		center=ed.paint_input.stroke.center(ed,ed._hover,pointer)
	var axis:Vector2=ed.symmetry_center+Vector2.ONE*.5
	var mirrors:=[Vector2.ONE]
	if opt.tool == "terrain" or ed._height_ui.selected_id not in ["footprint","edge_slope"]:
		if ed.symmetry_mode in ["left_right","four"]:mirrors.append(Vector2(-1,1))
		if ed.symmetry_mode in ["up_down","four"]:mirrors.append(Vector2(1,-1))
		if ed.symmetry_mode=="four":mirrors.append(-Vector2.ONE)
	var scale_value:float=1. if canvas else 1./ed.camera.zoom.x
	var color:=Color("#fff394") if not canvas or canvas.active else Color("#74e5f5")
	var camera_key:Array=[canvas.map_center,canvas.zoom_value,canvas.size] if canvas else [ed.view_mode,ed.overview.visible]
	var slot:String=canvas.projection if canvas else "single"
	var key:=[ed.map.get_instance_id(),ed.revision,center,axis,mirrors,camera_key,opt.shape,opt.diameter,opt.aspect,opt.angle]
	var previous:Array=projections.get(slot,[])
	if not previous.is_empty() and previous[0]==key:
		lines=previous[1]
	else:
		for mirror:Vector2 in mirrors:
			for loop in contours(opt):
				var placement := Transform2D(Vector2(mirror.x,0),Vector2(0,mirror.y),axis+(center-axis)*mirror)
				var footprint: PackedVector2Array = placement * loop
				var path := PackedVector2Array()
				if canvas:
					path = canvas.project_ground_line(footprint)
				elif ed.view_mode == "top":
					path = Transform2D.IDENTITY.scaled(Vector2.ONE*ed.TOP_CELL) * footprint
				else:
					for point in footprint: path.append(ed._g(point.x,point.y))
				lines.append(path)
		projections[slot]=[key,lines]
	# 1マスの地形の筆では、輪郭に加えて実際に塗るマスの内側も示す。
	if opt.tool=="terrain" and opt.diameter==1:
		for cell in ed.symmetry_cells(stamp_cells(ed,ed._hover)):
			ed.draw_ground_rect(node,Rect2i(cell,Vector2i.ONE),Color.TRANSPARENT,Color(color,0.16),canvas)
	for path in lines:
		node.draw_polyline(path,Color("#25272b"),3.*scale_value)
		node.draw_polyline(path,color,1.4*scale_value)
	if not lines.is_empty():
		var extent:=Rect2(lines[0][0],Vector2.ZERO)
		for p in lines[0]:extent=extent.expand(p)
		if extent.size.length()<9.*scale_value:target(ed,node,canvas)
	return lines

# マウスカーソルがない側の画面でも、次に操作するマスの中心を示す。
func target(ed,node:Node2D,canvas=null) -> void:
	if not ed.map.in_bounds(ed._hover):return
	var p:=project(ed,canvas,Vector2(ed._hover)+Vector2.ONE*.5)
	var unit:float=1. if canvas else 1./ed.camera.zoom.x
	for direction:Vector2 in [Vector2.UP,Vector2.DOWN,Vector2.LEFT,Vector2.RIGHT]:
		node.draw_line(p+direction*3*unit,p+direction*9*unit,Color("#292929"),3*unit)
		node.draw_line(p+direction*3*unit,p+direction*9*unit,Color("#a9eee9"),1.2*unit)
