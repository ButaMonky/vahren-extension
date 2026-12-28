# 手置きと自動配置は、選ぶ対象を切り替えて同じ投影で選ぶ。
# 枠は画面上の四角。絵の透明部分を除いたクリックと、占有マスの枠判定を使い分ける。
extends RefCounted

const CORNERS := [Vector2i.ZERO, Vector2i.RIGHT, Vector2i.ONE, Vector2i.DOWN]
const HOVER := Color("#86f3ff")
const SELECTED := Color("#ffd666")
const CLICK_DISTANCE := 4.0
const Groups := preload("res://scripts/object_groups.gd")
const AUTO_ONLY := 4

var partial := false
var selected: Array[int] = []
var candidates: Array[int] = []
var current_candidate := -1
var dragging := false
var start := Vector2.ZERO
var endpoint := Vector2.ZERO
var _drag_surface
var _map_id := 0
var _revision := -1
var _size := -1
var _auto_visible := false
var _layouts := {}
var _art := {}
var _last_click := Vector2.INF
var _last_stack: Array[int] = []
var _last_surface
var _hover_key: Array = []
var _additive := false
# 選ぶ対象（0 すべて・1 立っている物・2 地面に描く物・3 浮かせた物）。ほかの物の下の道路などを選びやすくする
var filter := 0


# 自動の物の番号は、地図の自動配置が使う配置元のマス番号。
func is_automatic() -> bool:
	return filter == AUTO_ONLY


func item_at(ed, index: int) -> Dictionary:
	if is_automatic(): return ed.map.auto_object_at(index)
	if index >= 0 and index < ed.map.objects.size(): return ed.map.objects[index]
	return {}

func passes(ed, ob: Dictionary) -> bool:
	if ed.map.hidden_in_editor(ob): return false   # 隠している物は選ばない
	match filter:
		1: return not bool(ob.def.get("decal", false)) and ed.map.object_lift(ob) <= 0
		2: return bool(ob.def.get("decal", false))
		3: return ed.map.object_lift(ob) > 0 and not bool(ob.def.get("decal", false))
	return true


# 編集のあとも、同じ物を選んだままにする（番号は操作の側で求めて渡す）
func keep(ed, indices: Array) -> void:
	sync(ed)
	selected.clear()
	for k in indices:
		if int(k) >= 0 and int(k) < ed.map.objects.size() and not selected.has(int(k)): selected.append(int(k))


# 地図の物をまとめて選ぶ（すべて・同じ種類）
func select_where(ed, pred: Callable) -> void:
	sync(ed)
	selected.clear()
	if is_automatic():
		if not ed.map.show_auto_objects: return
		for k: int in ed.map.auto_object_indices():
			var ob: Dictionary = item_at(ed, k)
			if passes(ed, ob) and pred.call(ob): selected.append(k)
		return
	for k in ed.map.objects.size():
		if passes(ed, ed.map.objects[k]) and pred.call(ed.map.objects[k]): selected.append(k)


# 地図の交換や履歴の復元で、以前の番号が別の物を指すのを防ぐ。
func sync(ed) -> void:
	var map_id: int = ed.map.get_instance_id()
	var auto_visible: bool = is_automatic() and ed.map.show_auto_objects
	if map_id == _map_id and _revision == ed.revision and _size == ed.map.objects.size() and _auto_visible == auto_visible: return
	if map_id != _map_id: _art.clear()
	clear()
	_map_id = map_id
	_revision = ed.revision
	_size = ed.map.objects.size()
	_auto_visible = auto_visible
	_layouts.clear()


# 選択とドラッグを取り消す。地図の履歴や選択マスクには触れない。
func clear() -> void:
	selected.clear()
	candidates.clear()
	current_candidate = -1
	_last_stack.clear()
	_last_surface = null
	_hover_key.clear()
	drag_surface_end()


# 開始した側の画面を解放する。
func drag_surface_end() -> void:
	dragging = false
	_drag_surface = null


# ボタンやミニマップの上では、背後の物を選ばない。
func surface_at(ed, pixel: Vector2):
	if not ed._map_space.get_global_rect().has_point(pixel): return null
	if ed.minimap.is_visible_in_tree() and ed.minimap.get_global_rect().has_point(pixel): return null
	if ed.get_viewport().gui_get_hovered_control() != null: return null
	if ed.split_view.enabled:
		var kind: String = ed.split_view.kind_at(pixel)
		return null if kind.is_empty() else ed.split_view.pane(kind)
	return ed


# 投影した点と入力の点を同じ座標系にそろえる。
func _local(ed, surface, pixel: Vector2) -> Vector2:
	return ed.get_canvas_transform().affine_inverse() * pixel if surface == ed else pixel - surface.global_position


# 描画済みの素材の透明度と、その外周を一度だけ取り出す。
func _shape(ed, ob: Dictionary) -> Dictionary:
	var key: String = ed.view.ob_key(ob)
	if _art.has(key): return _art[key]
	var image: Image = ed.view._obj_img.get(key, ob.def.get("_img"))
	var foot: Vector2 = ed.view.batcher_foot(key, ob.def)
	if image == null or (key.ends_with("|F") and not ed.view._obj_img.has(key)):
		var art: Array = ed.view._ob_art(ob)
		image = art[0]
		foot = art[1]
	var shape := {}
	if image != null:
		var mask := BitMap.new()
		mask.create_from_image_alpha(image, 0.05)
		shape = {"mask":mask, "foot":foot, "size":Vector2(image.get_size()),
			"outlines":mask.opaque_to_polygons(Rect2i(Vector2i.ZERO,image.get_size()), 0.7)}
	_art[key] = shape
	return shape


# 絵の足元・回転・倍率を、物の描画と同じ順で適用する。
func _sprite(ed, surface, ob: Dictionary, record: Dictionary) -> void:
	var top: bool = surface.view_mode == "top"
	if top and not ob.def.get("scenery",false): return
	var shape := _shape(ed,ob)
	if shape.is_empty(): return
	var anchor: Array = ob.def.get("anchor",[0.5,0.5])
	var point: Vector2 = ed.map.object_plane_anchor(ob) if ob.has("prefab_pose") else Vector2(
		ob.x + ob.dx + anchor[0], ob.y + ob.dy + anchor[1])
	var base_height := float(ob.get("base",0)) + float(ed.map.object_lift(ob))
	if not top:
		if surface == ed or ob.has("prefab_pose") or ob.def.get("scenery",false): base_height += ed.view.renderer.ground_at(point.x,point.y)
		else: base_height += surface._height(point)
	var origin: Vector2 = surface.to_screen(point.x,point.y,base_height)
	var scale_factor := float(ob.get("scale",1))
	if surface != ed: scale_factor *= surface.zoom_value
	var foot: Vector2 = shape.foot
	if top:
		scale_factor *= float(ed.TOP_CELL) / maxf(shape.size.x,shape.size.y)
		foot = shape.size * 0.5
	if is_zero_approx(scale_factor): return
	var transform := Transform2D(deg_to_rad(float(ob.get("angle",0))), Vector2.ONE*scale_factor, 0.0, origin)
	transform.origin -= transform.basis_xform(foot)
	record.shape = shape
	record.transform = transform
	record.art_bounds = transform * Rect2(Vector2.ZERO,shape.size)


# 分割画面の投影済み座標を移すため、平行移動と拡大だけを取り出す。
func _camera_transform(ed, surface) -> Transform2D:
	if surface == ed:
		return Transform2D.IDENTITY
	var zoom: float = surface.zoom_value
	var origin: Vector2 = surface.size * 0.5 - surface._world_center * zoom
	return Transform2D(Vector2(zoom, 0), Vector2(0, zoom), origin)


# 保存時の画面から現在の画面へ。指した点の判定にはこの逆を使う。
func _layout_to_view(ed, surface) -> Transform2D:
	var original: Transform2D = _layouts[surface].camera
	return _camera_transform(ed, surface) * original.affine_inverse()


# 両画面の選択と輪郭に使う四隅を、地図や投影方式が変わるまで保持する。
func _layout(ed, surface) -> Array:
	sync(ed)
	var automatic := is_automatic()
	var signature := [surface.view_mode, ed.overview.visible, automatic, _auto_visible]
	var cache: Dictionary = _layouts.get(surface,{})
	if cache.get("key",[]) == signature: return cache.items
	var records := []
	var objects: Array = ed.map.objects
	var sources := PackedInt32Array()
	var indices := {}
	if automatic:
		objects = []
		if _auto_visible:
			sources = ed.map.auto_object_indices()
			for source: int in sources:
				indices[source] = objects.size()
				objects.append(ed.map.auto_object_at(source))
	for ob: Dictionary in objects:
		var polygons: Array[PackedVector2Array] = []
		var bounds := Rect2()
		for cell in ed.map.object_cells(ob):
			var heights: PackedFloat32Array = surface.corners(cell)
			var poly := PackedVector2Array()
			for j in 4:
				var corner: Vector2i = cell + CORNERS[j]
				var point: Vector2 = surface.to_screen(corner.x,corner.y,heights[j])
				if poly.is_empty() and polygons.is_empty(): bounds = Rect2(point,Vector2.ZERO)
				bounds = bounds.expand(point)
				poly.append(point)
			polygons.append(poly)
		var record := {"polygons":polygons,"bounds":bounds,"shape":{},
			"depth":ed.view.object_depth_order(ob)}
		if ob.def.get("scenery",false) and ob.get("state","")=="broken":
			record.polygons = []
		else: _sprite(ed,surface,ob,record)
		records.append(record)
	_layouts[surface] = {"key":signature,"items":records,"camera":_camera_transform(ed,surface),
		"sources":sources,"indices":indices,"objects":objects}
	return records


# 占有マスの境界や不透明な画素に触れた物を、手前から順に並べる。
func _hits(ed, surface, pixel: Vector2) -> Array[int]:
	var items := _layout(ed,surface)
	var transform := _layout_to_view(ed,surface).affine_inverse()
	var point := transform * _local(ed,surface,pixel)
	var margin := 0.001 * transform.x.x
	var found: Array[int] = []
	var automatic := is_automatic()
	var sources: PackedInt32Array = _layouts[surface].sources
	var objects: Array = _layouts[surface].objects
	for i in items.size():
		var record: Dictionary = items[i]
		if not passes(ed, objects[i]): continue
		if not record.shape.is_empty() and record.art_bounds.has_point(point):
			var src := Vector2i((record.transform.affine_inverse() * point).floor())
			if Rect2i(Vector2i.ZERO,record.shape.size).has_point(src) and record.shape.mask.get_bitv(src):
				found.append(i)
				continue
		if record.bounds.grow(margin).has_point(point):
			for poly: PackedVector2Array in record.polygons:
				if Geometry2D.is_point_in_polygon(point,poly):
					found.append(i)
					break
	found.sort_custom(func(a:int,b:int) -> bool:
		return a > b if is_equal_approx(items[a].depth,items[b].depth) else items[a].depth > items[b].depth)
	if automatic:
		for j in found.size(): found[j] = sources[found[j]]
	return found


# カメラ移動や画面の切替でも、指している物とカーソルを更新する。
func hover(ed, pixel: Vector2) -> bool:
	sync(ed)
	var surface = surface_at(ed,pixel)
	if dragging or surface == null:
		candidates.clear()
		current_candidate = -1
		_hover_key.clear()
		return false
	var at := _local(ed,surface,pixel)
	var key := [surface,at,surface.view_mode,ed.overview.visible,filter]
	if surface != ed: key.append_array([surface.size,surface._world_center,surface.zoom_value])
	if key != _hover_key:
		_hover_key = key
		candidates = _hits(ed,surface,pixel)
		var keep: bool = surface == _last_surface and pixel.distance_to(_last_click) <= CLICK_DISTANCE and candidates == _last_stack
		current_candidate = selected[0] if keep and selected.size()==1 and candidates.has(selected[0]) else (-1 if candidates.is_empty() else candidates[0])
	return current_candidate >= 0


# 四角の辺だけがひし形を横切った場合や、四角がひし形の中に収まった場合も含める。
func _touches(rect: Rect2, poly: PackedVector2Array) -> bool:
	if Geometry2D.is_point_in_polygon(rect.position,poly): return true
	var frame := PackedVector2Array()
	for corner: Vector2i in CORNERS: frame.append(rect.position + Vector2(corner)*rect.size)
	for j in 4:
		if rect.has_point(poly[j]): return true
		for k in 4:
			if Geometry2D.segment_intersects_segment(poly[j],poly[(j+1)%4],frame[k],frame[(k+1)%4]) != null: return true
	return false


# 足元全体は全占有マスの外接矩形で判定し、「一部」は各マスの実際の輪郭を調べる。
func _range(ed, surface, additive := false) -> void:
	var items := _layout(ed,surface)
	var transform := _layout_to_view(ed,surface).affine_inverse()
	var a := transform * _local(ed,surface,start)
	var b := transform * _local(ed,surface,endpoint)
	var rect := Rect2(a,b-a).abs().grow(0.001 * transform.x.x)
	var already_selected := {}
	if additive:
		for i in selected:
			already_selected[i] = true
	else:
		selected.clear()
	var automatic := is_automatic()
	var sources: PackedInt32Array = _layouts[surface].sources
	var objects: Array = _layouts[surface].objects
	for i in items.size():
		var record: Dictionary = items[i]
		if record.polygons.is_empty() or not rect.intersects(record.bounds,true): continue
		var index: int = sources[i] if automatic else i
		if already_selected.has(index) or not passes(ed, objects[i]): continue
		if rect.encloses(record.bounds):
			selected.append(index)
		elif partial:
			for poly: PackedVector2Array in record.polygons:
				if _touches(rect,poly):
					selected.append(index)
					break


# 一打目は手前、同じ所で続けて押すと背後の物を選ぶ。Shift を押しながらだと、選択に足す・外す。
func _click(ed, surface, pixel: Vector2, additive := false) -> void:
	var hits := _hits(ed,surface,pixel)
	if additive:
		if not hits.is_empty():
			var k: int = hits[0]
			if selected.has(k): selected.erase(k)
			else: selected.append(k)
		_last_stack.clear()
		return
	var index := 0
	var same_spot: bool = surface == _last_surface and pixel.distance_to(_last_click) <= CLICK_DISTANCE and hits == _last_stack and not hits.is_empty()
	if same_spot and selected.size() == 1:
		index = (hits.find(selected[0])+1) % hits.size()
	# 一組（object_groups.gd）：一打目は組の全部、同じ所でもう一度押すと、その物だけ
	var picked: Array[int] = []
	if not hits.is_empty():
		if is_automatic(): picked.append(hits[index])
		else: picked = Groups.click(ed.map.objects, hits[index], selected, same_spot)
	selected.clear()
	selected.append_array(picked)
	_last_stack = hits
	_last_surface = surface
	_last_click = pixel


# 左ボタンの確定まで地図データを変えず、始点の表示面で判定する。
func pointer(ed, event: InputEventMouse) -> bool:
	sync(ed)
	if event is InputEventMouseMotion:
		if not dragging: return false
		endpoint = event.position
		return true
	if not event is InputEventMouseButton or event.button_index != MOUSE_BUTTON_LEFT: return false
	if event.pressed:
		if event.alt_pressed or ed._ruler_held or ed._panning: return false
		_drag_surface = surface_at(ed,event.position)
		if _drag_surface == null: return false
		start = event.position
		endpoint = start
		dragging = true
		_additive = event.shift_pressed
		return true
	if not dragging: return false
	endpoint = event.position
	if start.distance_to(endpoint) <= CLICK_DISTANCE:
		_click(ed,_drag_surface,endpoint,_additive)
	else:
		_last_stack.clear()
		_range(ed,_drag_surface,_additive)
	drag_surface_end()
	_hover_key.clear()
	hover(ed,endpoint)
	return true


# 選んだ物・指した物の足元と絵の縁を、表示中のそれぞれの地図に描く。
func draw(ed, node: Node2D, surface) -> void:
	sync(ed)
	if selected.is_empty() and current_candidate < 0 and not dragging: return
	var items := _layout(ed,surface)
	var transform := _layout_to_view(ed,surface)
	var width := 1.0 / float(ed.camera.zoom.x) if surface == ed else 1.0
	var marked := selected.duplicate()
	if current_candidate >= 0 and not marked.has(current_candidate): marked.append(current_candidate)
	var automatic := is_automatic()
	var indices: Dictionary = _layouts[surface].indices
	for i in marked:
		var index: int = int(indices.get(i, -1)) if automatic else i
		if index < 0 or index >= items.size(): continue
		var record: Dictionary = items[index]
		var color := HOVER if current_candidate == i and not selected.has(i) else SELECTED
		for stored: PackedVector2Array in record.polygons:
			var poly: PackedVector2Array = transform * stored
			if absf((poly[1]-poly[0]).cross(poly[2]-poly[0])) > 0.01:
				node.draw_colored_polygon(poly, Color(color,0.18))
			var closed := poly.duplicate()
			closed.append(poly[0])
			node.draw_polyline(closed,color,width*2)
		if not record.shape.is_empty():
			for contour: PackedVector2Array in record.shape.outlines:
				var line: PackedVector2Array = (transform * record.transform) * contour
				if line.size() < 3: continue
				line.append(line[0])
				node.draw_polyline(line,color,width*1.5)
	if dragging and surface == _drag_surface and start.distance_to(endpoint) > CLICK_DISTANCE:
		var a := _local(ed,surface,start)
		var rect := Rect2(a,_local(ed,surface,endpoint)-a).abs()
		node.draw_rect(rect,Color(HOVER,0.12))
		node.draw_rect(rect,HOVER,false,width*2)
