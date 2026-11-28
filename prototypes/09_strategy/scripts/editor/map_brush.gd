# 地図上の直径で丸い筆先を作る。偶数幅は、指したマスと右下のマスの間を中心にする。
extends RefCounted

const Shapes := preload("shapes.gd")


# 一行に入る筆先の左右端。マス中心の距離を2倍にして、半マス中心も整数で判定する。
static func _span(center: Vector2i, diameter: int, y: int, width: int) -> Vector2i:
	var offset := 1 - diameter % 2
	var dy := (y - center.y) * 2 - offset
	var dx := floori(sqrt(float(diameter * diameter - dy * dy)))
	var cx := center.x * 2 + offset
	return Vector2i(maxi(0, ceili((cx - dx) * 0.5)), mini(width - 1, floori((cx + dx) * 0.5)))


# 筆先が地図内で占める上下の行（終端を含む）。
static func _rows(center: Vector2i, diameter: int, height: int) -> Vector2i:
	var first := center.y - floori((diameter - 1) * 0.5)
	return Vector2i(maxi(0, first), mini(height - 1, first + diameter - 1))


# 一筆の対象を行ごとに列挙し、地図外のマスを作らない。
static func cells(center: Vector2i, diameter: int, map) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	var rows := _rows(center, diameter, map.height)
	for y in range(rows.x, rows.y + 1):
		var span := _span(center, diameter, y, map.width)
		for x in range(span.x, span.y + 1): result.append(Vector2i(x, y))
	return result


# 直線上の円盤の重なりは一行につき一つの連続区間になる。各マスは一度だけ返す。
static func line(a: Vector2i, b: Vector2i, diameter: int, map) -> Array[Vector2i]:
	if a == b: return cells(a, diameter, map)
	var path := Shapes.line_cells(a, b, 0, map)
	if diameter == 1: return path
	var left := PackedInt32Array()
	var right := PackedInt32Array()
	left.resize(map.height)
	right.resize(map.height)
	left.fill(map.width)
	right.fill(-1)
	for center in path:
		var rows := _rows(center, diameter, map.height)
		for y in range(rows.x, rows.y + 1):
			var span := _span(center, diameter, y, map.width)
			left[y] = mini(left[y], span.x)
			right[y] = maxi(right[y], span.y)
	var result: Array[Vector2i] = []
	for y in map.height:
		for x in range(left[y], right[y] + 1): result.append(Vector2i(x, y))
	return result


# 塗られる各行の左右端だけを投影する。筆先が大きくても内側のマスは描き直さない。
static func outline(ed, center: Vector2i, mirror := Vector2i.ZERO) -> PackedVector2Array:
	var left := PackedVector2Array()
	var right := PackedVector2Array()
	var diameter: int = ed.brush_diameter
	var axis := Vector2i((2.0 * ed.symmetry_center).round())
	var rows := _rows(center, diameter, ed.map.height)
	if mirror.y:
		rows.x = maxi(rows.x, axis.y - ed.map.height + 1)
		rows.y = mini(rows.y, axis.y)
	for y in range(rows.x, rows.y + 1):
		var span := _span(center, diameter, y, ed.map.width)
		if mirror.x:
			span.x = maxi(span.x, axis.x - ed.map.width + 1)
			span.y = mini(span.y, axis.x)
		if span.x > span.y: continue
		var x1 := axis.x + 1 - span.x if mirror.x else span.x
		var x2 := axis.x - span.y if mirror.x else span.y + 1
		for dy in 2:
			var py := axis.y + 1 - y - dy if mirror.y else y + dy
			left.append(_project(ed, x1, py))
			right.append(_project(ed, x2, py))
	if left.is_empty(): return left
	right.reverse()
	left.append_array(right)
	left.append(left[0])
	var bounds := Rect2(left[0], Vector2.ZERO)
	for point in left: bounds = bounds.expand(point)
	var center_px := bounds.get_center()
	var minimum: float = 8.0 / ed.camera.zoom.x
	var scale := Vector2(maxf(1.0, minimum / maxf(0.01, bounds.size.x)), maxf(1.0, minimum / maxf(0.01, bounds.size.y)))
	if scale != Vector2.ONE:
		for i in left.size(): left[i] = center_px + (left[i] - center_px) * scale
	return left


# 真上は高さを必要としない。斜めの輪郭はその地面に沿わせる。
static func _project(ed, x: int, y: int) -> Vector2:
	if ed.view_mode == "top": return ed.to_screen(x, y, 0)
	return ed._g(x, y)
