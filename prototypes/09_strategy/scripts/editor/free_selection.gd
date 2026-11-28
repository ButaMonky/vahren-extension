# 手描きとクリックの頂点は地表上の小数座標で保持する。表示倍率を変えても形を保つ。
extends RefCounted

const Raster := preload("free_selection_raster.gd")
var points: Array[Vector2] = []
var _held := false
var _cursor := Vector2.ZERO
var _cursor_valid := false


# 道具・タブの切替や Esc では、まだ閉じていない軌跡だけを捨てる。
func reset() -> void:
	points.clear()
	_held = false
	_cursor_valid = false


# 真上では投影を戻すだけ。斜めではヒットしたマスの三角形の地表面にポインターを逆投影する。
# 崖の垂直面に当たった場合は、同じ画面Xにあるマスの端が地図上の位置になる。
static func _ground_point(ed, screen: Vector2, cell: Vector2i) -> Vector2:
	if ed.split_view.enabled:
		var pane = ed.split_view.pane(ed.split_view.active)
		return pane.ground(screen - pane.global_position)
	var world: Vector2 = ed.get_canvas_transform().affine_inverse()*screen
	if ed.view_mode == "top": return ed.to_map(world)
	var heights: PackedFloat32Array = ed.corners(cell)
	var origin: Vector2 = ed.to_screen(cell.x,cell.y,heights[0])
	var offset := world-origin
	var grad := Vector2(heights[1]-heights[0],heights[2]-heights[1]) if offset.x >= 0 else Vector2(heights[2]-heights[3],heights[3]-heights[0])
	var right: Vector2 = ed.to_screen(cell.x+1,cell.y,heights[0]+grad.x)-origin
	var down: Vector2 = ed.to_screen(cell.x,cell.y+1,heights[0]+grad.y)-origin
	var det := right.cross(down)
	var diff := clampf(offset.x/right.x,-1,1)
	var front := minf(1,1+diff)
	var x := front if is_zero_approx(det) else clampf(offset.cross(down)/det,maxf(0,diff),front)
	return Vector2(cell)+Vector2(x,x-diff)


# 同じ座標での押下・移動・解放を重ねず、同じマス内の異なる点はすべて保持する。
func _append(point: Vector2) -> void:
	if points.is_empty() or points.back() != point: points.append(point)


# 最初の画面座標を再クリックしたかを半ピクセルの入力精度で比べる。
func _at_start(ed, screen: Vector2) -> bool:
	if points.size() < 3: return false
	var first := points[0]
	if _cursor == first: return true
	var projected: Vector2 = ed.get_canvas_transform()*ed._g(first.x,first.y)
	return projected.distance_to(screen) <= 0.5


# クリックは頂点を増やす。最初の点の再クリックまたはダブルクリックで閉じる。
func button(ed, event: InputEventMouseButton, cell: Vector2i) -> bool:
	if event.button_index != MOUSE_BUTTON_LEFT: return false
	var valid: bool = ed.map.in_bounds(cell)
	if valid:
		_cursor = _ground_point(ed,event.position,cell)
		_cursor_valid = true
	if event.pressed:
		if not valid: return false
		if points.is_empty():
			if event.double_click: return true
			ed.selection_ui.start_tool(ed,event)
		elif _at_start(ed,event.position):
			_finish(ed)
			return true
		_append(_cursor)
		_held = true
		if event.double_click: _finish(ed)
	elif _held:
		_held = false
		if valid:
			if _at_start(ed,event.position): _finish(ed)
			else: _append(_cursor)
	ed._overlay.queue_redraw()
	return true


# 動いているポインターの位置までを下見に出し、ドラッグ中だけ点として残す。
func motion(ed, event: InputEventMouseMotion, cell: Vector2i) -> bool:
	_cursor_valid = ed.map.in_bounds(cell)
	if _cursor_valid:
		_cursor = _ground_point(ed,event.position,cell)
		if _held: _append(_cursor)
	if not points.is_empty(): ed._overlay.queue_redraw()
	return _held


# Enter で確定、Backspace で直前の点だけを戻し、Esc で輪郭の入力を取り消す。
func key(ed, event: InputEventKey) -> bool:
	if points.is_empty() or not event.pressed or event.echo: return false
	if event.ctrl_pressed or event.alt_pressed or event.meta_pressed: return false
	match event.keycode:
		KEY_ENTER, KEY_KP_ENTER: _finish(ed)
		KEY_BACKSPACE:
			_held = false
			points.pop_back()
		KEY_ESCAPE: reset()
		_: return false
	ed._overlay.queue_redraw()
	return true


# 直線上の点だけでは面を作らない。自分の輪郭を横切る八の字形は確定できる。
func _finish(ed) -> void:
	_held = false
	if points.size() < 3: return
	var first := points[0]
	var direction := points[1]-first
	for point in points:
		if not is_zero_approx(direction.cross(point-first)):
			var raw := Raster.raster(Vector2i(ed.map.width,ed.map.height),points,ed.selection_ui.antialias)
			ed.selection_ui.finish_tool(ed,raw)
			reset()
			ed._overlay.queue_redraw()
			return


# 斜め表示の下見はマス間も地面の高さに沿わせる。
static func _project_segment(path: PackedVector2Array, ed, a: Vector2, b: Vector2) -> void:
	var delta := (b-a).abs()
	var steps := maxi(1,ceili(maxf(delta.x,delta.y))) if ed.view_mode == "iso" else 1
	for i in range(1,steps+1):
		var pos := a.lerp(b,float(i)/steps)
		path.append(ed._g(pos.x,pos.y))


# 始点の輪と、最後の点からポインターまでの仮の辺を表示する。
func draw(node: Node2D, ed) -> void:
	if points.is_empty(): return
	var first := points[0]
	var start: Vector2 = ed._g(first.x,first.y)
	var path := PackedVector2Array([start])
	for i in range(1,points.size()): _project_segment(path,ed,points[i-1],points[i])
	if not _held and _cursor_valid and not _cursor.is_equal_approx(points.back()):
		_project_segment(path,ed,points.back(),_cursor)
	var pixel: float = 1.0/ed.camera.zoom.x
	if path.size() >= 2:
		node.draw_polyline(path,Color.BLACK,3.0*pixel)
		node.draw_polyline(path,Color.WHITE,pixel)
	node.draw_circle(start,4.0*pixel,Color.BLACK)
	node.draw_arc(start,3.0*pixel,0.0,TAU,16,Color.WHITE,pixel)
