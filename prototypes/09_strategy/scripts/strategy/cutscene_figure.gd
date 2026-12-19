extends RefCounted

# 大きな図形の連続変更でも、保持する画像は合計約64 MiBまで。
const MAX_PIXELS := 16777216
const MAX_ENTRIES := 64
const SIDES := {"三角形": 3, "四角形": 4, "五角形": 5, "六角形": 6, "星型": 10}
var _cache := {}
var _pixels := 0


func art(frame: Dictionary) -> Dictionary:
	var figure: Dictionary = frame.figure
	if figure.has("polygon"):
		return _polygon_art(figure, frame.pose)
	var pose: Dictionary = frame.pose
	var kind: String = figure.type
	var rounded: bool = figure.get("rounded", false)
	var color: Color = pose.get("color", Color.WHITE)
	var size := Vector2(1920, 1080)
	var line := 4000
	if kind != "背景":
		var diameter := clampf(pose.get("figure_size", 100.0), 0.0, 4000.0)
		var ratio := clampf(pose.get("figure_ratio", 0.0), -100.0, 100.0) / 100.0
		size = (diameter * Vector2(1.0 - maxf(ratio, 0.0), 1.0 + minf(ratio, 0.0))).round()
		line = clampi(roundi(pose.get("figure_line", 4000.0)), 0, 4000)
		if size.x <= 0 or size.y <= 0 or line == 0:
			return {}
	var key := [kind, rounded, size, line, color.to_rgba32()]
	if _cache.has(key):
		return _cache[key]
	var path := _outline(kind, size, rounded)
	if path.is_empty():
		return {}
	var svg := '<svg xmlns="http://www.w3.org/2000/svg" width="%d" height="%d">' % [size.x, size.y]
	if line * 2 < minf(size.x, size.y):
		# 輪郭の内側だけに線を残す。斜辺でも辺に垂直な幅を保つ。
		svg += '<defs><clipPath id="edge"><path d="%s"/></clipPath></defs>' % path
		svg += '<path clip-path="url(#edge)" fill="none" stroke="#%s" stroke-opacity="%f" stroke-width="%d" d="%s"/></svg>' % [
			color.to_html(false), color.a, line * 2, path]
	else:
		svg += '<path fill="#%s" fill-opacity="%f" d="%s"/></svg>' % [color.to_html(false), color.a, path]
	var image := Image.new()
	if image.load_svg_from_string(svg) != OK:
		return {}
	var pixels := int(size.x * size.y)
	while not _cache.is_empty() and (_pixels + pixels > MAX_PIXELS or _cache.size() >= MAX_ENTRIES):
		var oldest: Array = _cache.keys()[0]
		var old_size: Vector2 = oldest[2]
		_pixels -= int(old_size.x * old_size.y)
		_cache.erase(oldest)
	var result := {"texture": ImageTexture.create_from_image(image),
		"region": Rect2(Vector2.ZERO, size), "foot": size * 0.5}
	_cache[key] = result
	_pixels += pixels
	return result


# 多角形（カスタムオブジェクト）：頂点 polygon（中心が原点）を、幅 line の線（角は丸く）でつなぐ。fill なら中も塗る。
func _polygon_art(figure: Dictionary, pose: Dictionary) -> Dictionary:
	var points: PackedVector2Array = figure.polygon
	var line := maxf(float(figure.get("line", 2.0)), 1.0)
	var fill := bool(figure.get("fill", false))
	var color: Color = pose.get("color", Color.WHITE)
	if points.size() < 2:
		return {}
	var half := Vector2.ZERO
	for point: Vector2 in points:
		half = Vector2(maxf(half.x, ceilf(absf(point.x) + line * 0.5 + 1.0)), maxf(half.y, ceilf(absf(point.y) + line * 0.5 + 1.0)))
	var size := half * 2.0
	var key := ["polygon", points, line, fill, color.to_rgba32()]
	if _cache.has(key):
		return _cache[key]
	var path := ""
	for i in points.size():
		path += ("M" if i == 0 else "L") + _point(points[i] + half)
	path += "Z"
	var svg := '<svg xmlns="http://www.w3.org/2000/svg" width="%d" height="%d">' % [size.x, size.y]
	svg += '<path fill="%s" fill-opacity="%f" stroke="#%s" stroke-opacity="%f" stroke-width="%f" stroke-linejoin="round" stroke-linecap="round" d="%s"/></svg>' % [
		"#" + color.to_html(false) if fill else "none", color.a, color.to_html(false), color.a, line, path]
	var image := Image.new()
	if image.load_svg_from_string(svg) != OK:
		return {}
	var result := {"texture": ImageTexture.create_from_image(image), "region": Rect2(Vector2.ZERO, size), "foot": half}
	_cache[key] = result
	_pixels += int(size.x * size.y)
	return result


static func _point(p: Vector2) -> String:
	return "%f %f " % [p.x, p.y]


static func _outline(kind: String, size: Vector2, rounded: bool, offset := Vector2.ZERO) -> String:
	if kind == "円":
		var radius := _point(size * 0.5)
		return "M" + _point(offset + Vector2(0, size.y * 0.5)) + "a" + radius + "0 1 0 %f 0 " % size.x \
			+ "a" + radius + "0 1 0 %f 0 Z" % -size.x
	if kind == "ハート":
		var path := "M" + _point(offset + size * Vector2(0.5, 1)) + "C"
		for p in [Vector2(0.42, 0.85), Vector2(0, 0.6), Vector2(0, 0.29),
				Vector2(0, 0), Vector2(0.31, -0.12), Vector2(0.5, 0.18),
				Vector2(0.69, -0.12), Vector2(1, 0), Vector2(1, 0.29),
				Vector2(1, 0.6), Vector2(0.58, 0.85), Vector2(0.5, 1)]:
			path += _point(offset + size * p)
		return path + "Z"
	var sides: int = SIDES.get(kind, 4 if kind == "背景" else 0)
	if sides == 0:
		return ""
	var points := PackedVector2Array()
	var bounds := Rect2()
	for i in sides:
		var angle := TAU * i / sides - PI / 2 + (PI / 4 if sides == 4 else 0.0)
		var point := Vector2.from_angle(angle)
		if kind == "星型" and i % 2 == 1:
			point *= 0.382
		points.append(point)
		bounds = bounds.expand(point)
	for i in sides:
		points[i] = offset + (points[i] - bounds.position) / bounds.size * size
	var result := ""
	var trim := 0.13 * minf(size.x, size.y) if rounded and kind != "背景" else 0.0
	for i in sides:
		var vertex := points[i]
		var before := points[(i + sides - 1) % sides]
		var after := points[(i + 1) % sides]
		result += ("M" if i == 0 else "L") + _point(vertex.move_toward(before, minf(trim, vertex.distance_to(before) * 0.4)))
		if trim > 0:
			result += "Q" + _point(vertex) + _point(vertex.move_toward(after, minf(trim, vertex.distance_to(after) * 0.4)))
	return result + "Z"
