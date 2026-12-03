# 物の配置予定を、各画面の地面と既存の足場に合わせて描く。
extends RefCounted

const SIDES := [Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT, Vector2i.UP]
const SIDE_NAMES := ["東","南","西","北"]
const CORNERS := [Vector2i.ZERO, Vector2i.RIGHT, Vector2i.ONE, Vector2i.DOWN]
const OK_COLOR := Color("#65ecc0")
const NG_COLOR := Color("#ff7972")
const ENTRY_COLOR := Color("#89e6ff")
var _index_key := []
var _index := {}


# 手置きの門に押し出される自動の物だけを除いて、戦闘と同じ can_step を呼ぶ。
class GateGround extends "res://scripts/battle_map.gd":
	var original
	var removed: PackedInt32Array

	func _init(source, cells: PackedInt32Array) -> void:
		original = source
		removed = cells
		width = source.width
		height = source.height
		void_cells = source.void_cells
		borders = source.borders
		moves = source.moves
		rules = source.rules

	# 自動の物が消えるマスでは、下にある地形の通行可否を使う。
	func _open(c: Vector2i) -> bool:
		if idx(c) in removed: return not is_void(c) and original.terrain_def(c).get("passable",true)
		return original._open(c)

	# 自動の足場が消えるマスでは、上乗せする前の地面の高さに戻る。
	func surface_at(i: int) -> int:
		return original.heights[i] if i in removed else original.surface_at(i)


# マウスの移動だけでは、地図上の物をもう一度数えない。
func index_for(ed, id: String, h: int, skip: int) -> Dictionary:
	var key := [ed.map.get_instance_id(), ed.revision, ed.map.objects.size(), id, skip]
	if key != _index_key:
		_index_key = key
		_index = ed._placement_index(id, h, skip)
	_index.level = h if h >= 0 else int(ed.map.object_defs[id].get("height",0))
	return _index


# 東・南・西・北から門へ入れるか。出発マスも歩ける場所に限る。
func gate_entries(ed, cell: Vector2i) -> Array[bool]:
	var entries: Array[bool] = []
	var ground = ed.map
	if not ground._auto_physical.is_empty():
		var source: int = ground.auto_source_at(cell)
		if ground._auto_physical.has(source):
			ground = GateGround.new(ed.map,ground._auto_physical[source].cells)
	for side: Vector2i in SIDES:
		var other := cell + side
		entries.append(ground.in_bounds(other) and ground._open(other) and ground.can_step(other,cell,"foot"))
	return entries


# 占有マスと絵に同じ足場を使い、複数マスの物も一つの物として判定する。
func draw_site(ed, node: Node2D, surface, ob: Dictionary, index: Dictionary, caption: bool, reserve: bool, source_reason := "", prefab := false) -> void:
	var c := Vector2i(ob.x,ob.y)
	var cells: Array[Vector2i] = ed.map.object_cells(ob)
	var reason: String = source_reason if prefab or source_reason != "" else ed._placement_reason(index,c,cells)
	var tint := OK_COLOR if reason.is_empty() else NG_COLOR
	var support := int(ob.base) if prefab else 0
	if not prefab:
		for cell in cells: support = maxi(support, int(index.support.get(cell,0)))
	support += ed.map.object_lift(ob)   # 浮かせて置く物は、その高さに下見を出す
	var scale_factor: float = 1.0 if surface == ed else surface.zoom_value
	var pixel: float = 1.0 / node.get_global_transform_with_canvas().get_scale().x
	for cell in cells: _draw_cell(ed,node,surface,cell,support,tint,pixel)
	var anchor: Array = ob.def.get("anchor",[0.5,0.5])
	var posed := ob.has("prefab_pose")
	var p: Vector2 = ed.map.object_plane_anchor(ob) if posed else Vector2(
		ob.x + ob.get("dx", 0.0) + anchor[0], ob.y + ob.get("dy", 0.0) + anchor[1])
	var foot: Vector2 = surface._g(p.x,p.y) + surface.to_screen(p.x,p.y,support) - surface.to_screen(p.x,p.y,0)
	if posed and surface.view_mode != "top":
		foot = surface.to_screen(p.x, p.y, ed.view.renderer.ground_at(p.x, p.y) + support)
	var paint := Color(1,1,1,0.60) if reason.is_empty() else Color(1,0.52,0.48,0.48)
	var shared_art: bool = prefab and not ed.map.is_decal(ob)
	if shared_art:
		ed.view.draw_projected_object(node, ob, foot, scale_factor,
			ed.TOP_CELL if surface.view_mode == "top" else 0, paint)
	var tex: Texture2D = null if shared_art else ed.object_texture(ob.id,ob.h,ob.dir)
	if tex != null:
		var art_scale := scale_factor * float(ob.get("scale",1.0))
		var offset: Vector2 = ed.object_foot(ob.id,ob.h,ob.dir)
		if surface.view_mode == "top":
			art_scale *= float(ed.TOP_CELL) / maxf(tex.get_width(),tex.get_height())
			offset = tex.get_size()*0.5
		node.draw_set_transform(foot,deg_to_rad(float(ob.get("angle",0.0))),Vector2.ONE*art_scale)
		node.draw_texture(tex,-offset,paint)
		node.draw_set_transform(Vector2.ZERO,0.0,Vector2.ONE)
	var label := "配置可" if reason.is_empty() else "配置不可・" + reason
	var label_point := foot
	if ob.def.get("directional",false):
		var d := posmod(int(ob.dir),4)
		var side := Vector2(SIDES[d])
		var tip: Vector2 = foot + surface.to_screen(p.x+side.x*0.85,p.y+side.y*0.85,0)-surface.to_screen(p.x,p.y,0)
		_arrow(node,foot,tip,pixel,tint)
		label += "　向き " + SIDE_NAMES[d]
	if ob.id == "gate_wood" and reason.is_empty():
		var entries := gate_entries(ed,c)
		for i in SIDES.size():
			var neighbor: Vector2i = c + SIDES[i]
			var start: Vector2 = surface._g(neighbor.x+0.5,neighbor.y+0.5)
			label_point.y = maxf(label_point.y,start.y)
			if entries[i]: _arrow(node,start,start.lerp(foot,0.65),pixel,ENTRY_COLOR)
			else:
				var mark := start.lerp(foot,0.32)
				node.draw_line(mark-Vector2(3,3)*pixel,mark+Vector2(3,3)*pixel,NG_COLOR,2*pixel)
				node.draw_line(mark-Vector2(-3,3)*pixel,mark+Vector2(-3,3)*pixel,NG_COLOR,2*pixel)
		label += "　歩兵の入口 %d方向" % entries.count(true)
	if caption: _label(ed,node,surface,label_point,label,tint,pixel)
	if reserve and reason.is_empty(): ed._record_placement(index,ob,cells)


# 各マスの四隅をそのマスの斜面で投影する。地図の外には端の高さを延長する。
func _draw_cell(ed, node: Node2D, surface, cell: Vector2i, support: int, tint: Color, pixel: float) -> void:
	var safe := cell.clamp(Vector2i.ZERO,Vector2i(ed.map.width-1,ed.map.height-1))
	var heights: PackedFloat32Array = surface.corners(safe)
	if ed.map.is_void(safe): heights.fill(0.0)
	var points := PackedVector2Array()
	for i in 4:
		var corner: Vector2i = cell+CORNERS[i]
		points.append(surface.to_screen(corner.x,corner.y,heights[i]+support))
	for i in [1,2]:
		var tri := PackedVector2Array([points[0],points[i],points[i+1]])
		if absf((tri[1]-tri[0]).cross(tri[2]-tri[0])) > 0.0001:
			node.draw_colored_polygon(tri,Color(tint,0.28))
	points.append(points[0])
	node.draw_polyline(points,Color("#162c31"),3.5*pixel)
	node.draw_polyline(points,tint,1.8*pixel)


# 画面上の長さに合わせて矢じりを縮め、倍率が低くても向きが分かるようにする。
func _arrow(node: Node2D, start: Vector2, tip: Vector2, pixel: float, color: Color) -> void:
	var dir := start.direction_to(tip)
	var size := minf(5*pixel,start.distance_to(tip)*0.5)
	if size < 0.1*pixel: return
	var across := dir.orthogonal()*size*0.70
	var head := PackedVector2Array([tip-dir*size+across,tip,tip-dir*size-across])
	node.draw_line(start,tip,Color("#183438"),4*pixel,true)
	node.draw_line(start,tip,color,2*pixel,true)
	node.draw_polyline(head,Color("#183438"),4*pixel,true)
	node.draw_polyline(head,color,2*pixel,true)


# 足元の少し下に説明を置き、表示面の端でも文字がはみ出さないようにする。
func _label(ed, node: Node2D, surface, point: Vector2, label: String, color: Color, pixel: float) -> void:
	var transform := node.get_global_transform_with_canvas()
	var bounds: Rect2 = ed._map_space.get_global_rect() if surface == ed else surface.get_global_rect()
	var font: Font = ed._font
	var text_size := font.get_string_size(label,HORIZONTAL_ALIGNMENT_LEFT,-1,14)
	var size := Vector2(text_size.x+14,24)
	var screen := transform*point + Vector2(-size.x*0.5,24)
	screen = screen.clamp(bounds.position+Vector2.ONE*3,(bounds.end-size-Vector2.ONE*3).max(bounds.position))
	node.draw_set_transform(transform.affine_inverse()*screen,0.0,Vector2.ONE*pixel)
	node.draw_rect(Rect2(Vector2.ZERO,size),Color("#19292eef"))
	node.draw_rect(Rect2(0,0,3,size.y),color)
	node.draw_string(font,Vector2(8,17),label,HORIZONTAL_ALIGNMENT_LEFT,-1,14,Color.WHITE)
	node.draw_set_transform(Vector2.ZERO,0.0,Vector2.ONE)
