# 自由選択の手描きの軌跡と、クリックで置いた頂点を一つの輪郭として扱う。
# 閉じるまでは地図の選択を保ち、確定時にだけ選択率を計算する。
extends RefCounted

const Mask := preload("selection_mask.gd")
var points: Array[Vector2i] = []
var _held := false


# 道具・タブの切替や Esc では、まだ閉じていない軌跡だけを捨てる。
func reset() -> void:
	points.clear()
	_held = false


# 同じマスを続けて通った時は点を重ねず、離れた二点は一本の線分で結ぶ。
func _append(cell: Vector2i) -> void:
	if points.is_empty() or points.back() != cell: points.append(cell)


# クリックは頂点を増やす。最初のマスの再クリックまたはダブルクリックで閉じる。
func button(ed, event: InputEventMouseButton, cell: Vector2i) -> bool:
	if event.button_index != MOUSE_BUTTON_LEFT: return false
	if event.pressed:
		if not ed.map.in_bounds(cell): return false
		if points.is_empty():
			if event.double_click: return true
			ed.selection_ui.start_tool(ed, event)
		elif points.size() >= 3 and points.front() == cell:
			_finish(ed)
			return true
		_append(cell)
		_held = true
		if event.double_click: _finish(ed)
	elif _held:
		_held = false
		if ed.map.in_bounds(cell):
			if points.size() >= 3 and points.front() == cell: _finish(ed)
			else: _append(cell)
	ed._overlay.queue_redraw()
	return true


# ドラッグの途中で受け取ったマスを順に頂点にし、間のマスには直線を通す。
func motion(ed, _event: InputEventMouseMotion, cell: Vector2i) -> bool:
	if not _held: return false
	if ed.map.in_bounds(cell): _append(cell)
	ed._overlay.queue_redraw()
	return true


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
	var direction := Vector2(points[1] - first)
	var has_area := false
	for cell in points:
		if direction.cross(Vector2(cell - first)) != 0.0:
			has_area = true
			break
	if not has_area: return
	var raw = raster(Vector2i(ed.map.width, ed.map.height), points, ed.selection_ui.antialias)
	ed.selection_ui.finish_tool(ed, raw)
	reset()
	ed._overlay.queue_redraw()


# 左右の交点に挟まれた区間を塗る。滑らかな縁は8×8の中心点の被覆率を使う。
static func raster(dimensions: Vector2i, vertices: Array[Vector2i], antialias: bool) -> EditorSelectionMask:
	var result := Mask.new(dimensions)
	result.active = true
	if vertices.size() < 3: return result
	var samples := 8 if antialias else 1
	var low := dimensions.y
	var high := -1
	for vertex in vertices:
		low = mini(low, vertex.y)
		high = maxi(high, vertex.y)
	for y in range(maxi(0, low), mini(dimensions.y, high + 1)):
		for sy in samples:
			var line_y := y + (sy + 0.5) / samples
			var crossings := PackedFloat64Array()
			var a := Vector2(vertices.back()) + Vector2(0.5, 0.5)
			for vertex in vertices:
				var b := Vector2(vertex) + Vector2(0.5, 0.5)
				# 各辺の上端を含み、下端を除くと、同じ頂点を二重に数えない。
				if (a.y <= line_y and line_y < b.y) or (b.y <= line_y and line_y < a.y):
					crossings.append(a.x + (line_y - a.y) * (b.x - a.x) / (b.y - a.y))
				a = b
			crossings.sort()
			for i in range(1, crossings.size(), 2):
				_fill_span(result, y, crossings[i-1], crossings[i], samples)
	return result


# 区間に中心点が含まれる小区画を数え、同じマスの分をひとまとめに足す。
static func _fill_span(mask: EditorSelectionMask, row: int, left: float, right: float, samples: int) -> void:
	var start := clampi(ceili(left * samples - 0.5), 0, mask.dimensions.x * samples)
	var end := clampi(ceili(right * samples - 0.5), 0, mask.dimensions.x * samples)
	if start >= end: return
	var first_x := start / samples
	var last_x := (end - 1) / samples
	var strength := 1.0 / (samples * samples)
	for x in range(first_x, last_x + 1):
		var count := mini(end, (x + 1) * samples) - maxi(start, x * samples)
		mask.values[row * mask.dimensions.x + x] += count * strength


# 手描きで通った点もクリックした点も、斜め表示では地面の高さに沿って線で結ぶ。
static func _project_segment(path: PackedVector2Array, ed, a: Vector2i, b: Vector2i) -> void:
	var delta := (b - a).abs()
	var steps := maxi(delta.x, delta.y) if ed.view_mode == "iso" else 1
	for i in range(1, steps + 1):
		var pos := Vector2(a).lerp(Vector2(b), float(i) / steps) + Vector2(0.5, 0.5)
		path.append(ed._g(pos.x, pos.y))


# 始点の輪と、最後の点から現在地までの仮の辺で、閉じる前の形を示す。
func draw(node: Node2D, ed) -> void:
	if points.is_empty(): return
	var first := points[0]
	var start: Vector2 = ed._g(first.x + 0.5, first.y + 0.5)
	var path := PackedVector2Array([start])
	for i in range(1, points.size()):
		_project_segment(path, ed, points[i-1], points[i])
	if not _held and ed.map.in_bounds(ed._hover) and ed._hover != points.back():
		_project_segment(path, ed, points.back(), ed._hover)
	var pixel: float = 1.0 / ed.camera.zoom.x
	if path.size() >= 2:
		node.draw_polyline(path, Color.BLACK, 3.0 * pixel)
		node.draw_polyline(path, Color.WHITE, pixel)
	node.draw_circle(start, 4.0 * pixel, Color.BLACK)
	node.draw_arc(start, 3.0 * pixel, 0.0, TAU, 16, Color.WHITE, pixel)
