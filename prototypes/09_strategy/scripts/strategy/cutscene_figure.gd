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
	if figure.has("wave"):
		return _wave_art(figure.wave, frame.pose)
	if figure.has("stripes"):
		return _stripe_art(figure.stripes, frame.pose)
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
	return _keep(key, {"texture": ImageTexture.create_from_image(image),
		"region": Rect2(Vector2.ZERO, size), "foot": size * 0.5})


# 作った絵を覚える。描いた後もテクスチャを手放さないため（手放すと画面では白い四角になる）でもある。
# 合計の画素数か数が上限を超えたら、古い物から捨てる。
func _keep(key: Array, result: Dictionary) -> Dictionary:
	var region: Rect2 = result.region
	var pixels := int(region.size.x * region.size.y)
	while not _cache.is_empty() and (_pixels + pixels > MAX_PIXELS or _cache.size() >= MAX_ENTRIES):
		var oldest: Variant = _cache.keys()[0]
		var old_region: Rect2 = _cache[oldest].region
		_pixels -= int(old_region.size.x * old_region.size.y)
		_cache.erase(oldest)
	_cache[key] = result
	_pixels += pixels
	return result


# 音声波形表示（カスタムオブジェクト）：列ごとの大きさ levels（0〜1）を棒にした絵。
# 波形は真ん中から上下へ、スペクトラムは下から上へ（ミラー表示なら真ん中から上下へ）伸ばす。
# 縦解像度があれば棒を段に区切り、横・縦スペース（％）で棒と段の間を空ける。
func _wave_art(wave: Dictionary, pose: Dictionary) -> Dictionary:
	var size := Vector2i(clampi(int(wave.size.x), 1, 4000), clampi(int(wave.size.y), 1, 4000))
	var levels: PackedFloat32Array = wave.get("levels", PackedFloat32Array())
	var color: Color = pose.get("color", Color.WHITE)
	var key := ["wave", levels, size, wave.get("rows", 0), wave.get("gap", Vector2.ZERO), wave.get("spectrum", false),
		wave.get("mirror", false), color.to_rgba32()]
	if _cache.has(key):
		return _cache[key]
	var image := Image.create_empty(size.x, size.y, false, Image.FORMAT_RGBA8)
	var columns := maxi(levels.size(), 1)
	var rows := int(wave.get("rows", 0))
	var gap: Vector2 = wave.get("gap", Vector2.ZERO)
	var cell := float(size.x) / columns
	var bar := maxf(cell * (1.0 - clampf(gap.x, 0.0, 99.0) / 100.0), 1.0)
	var centered := not bool(wave.get("spectrum", false)) or bool(wave.get("mirror", false))
	for c in levels.size():
		var height := levels[c] * size.y
		if rows > 0:
			var step := float(size.y) / rows
			var lit := roundi(levels[c] * rows)
			var block := maxf(step * (1.0 - clampf(gap.y, 0.0, 99.0) / 100.0), 1.0)
			for r in lit:
				var y := size.y - (r + 1) * step if not centered else size.y * 0.5 - lit * step * 0.5 + r * step
				image.fill_rect(Rect2i(roundi(c * cell), roundi(y), roundi(bar), roundi(block)), color)
		elif height >= 0.5:
			var top := size.y * 0.5 - height * 0.5 if centered else size.y - height
			image.fill_rect(Rect2i(roundi(c * cell), roundi(top), roundi(bar), maxi(roundi(height), 1)), color)
	return _keep(key, {"texture": ImageTexture.create_from_image(image), "region": Rect2(Vector2.ZERO, Vector2(size)), "foot": Vector2(size) * 0.5})


# 走査線（画面効果）：画面の大きさの絵に、中央の行から上下へ横線を並べる。
# 線の幅は width、線と線の間は width + gap（gap は間隔補正。幅 + 補正が 0 以下にならないよう収める）。
# 中央から下へ「線・すき間」と置き、同じ間隔で上へも置く。線の始まりは (幅 + 補正) / 2 の切り捨てだけ下にずらす。
# 濃さ density（0〜1）を線の透明度に掛ける。半端な画素は線が覆う割合で薄く塗る。
func _stripe_art(stripes: Dictionary, pose: Dictionary) -> Dictionary:
	var screen: Vector2 = stripes.get("screen", Vector2(1920, 1080))
	var half := Vector2i(ceili(screen.x / 2.0), ceili(screen.y / 2.0))
	var size := half * 2
	var width := maxf(float(stripes.get("width", 2.0)), 1.0)
	var gap := float(stripes.get("gap", 0.0))
	if width + gap <= 0.0:
		gap = -width
	var density := clampf(float(stripes.get("density", 0.4)), 0.0, 1.0)
	var color: Color = pose.get("color", Color.BLACK)
	var key := ["stripes", size, width, gap, density, color.to_rgba32()]
	if _cache.has(key):
		return _cache[key]
	var shift := floorf((width + gap) / 2.0)
	var cover := PackedFloat32Array()
	cover.resize(size.y)
	var lines: Array[float] = []
	var y := 0.0
	while y < half.y:
		lines.append(y + shift)
		y += width * 2.0 + gap
		lines.append(-y + shift)
	for top: float in lines:
		# 線の上端・下端（画素の行は、中央が 0 の座標で row - half.y から 1 画素）。
		var a := top + half.y
		var b := a + width
		for row in range(maxi(floori(a), 0), mini(ceili(b), size.y)):
			cover[row] += clampf(minf(b, row + 1.0) - maxf(a, float(row)), 0.0, 1.0)
	var image := Image.create_empty(size.x, size.y, false, Image.FORMAT_RGBA8)
	for row in size.y:
		var amount := clampf(cover[row], 0.0, 1.0) * density * color.a
		if amount > 0.0:
			image.fill_rect(Rect2i(0, row, size.x, 1), Color(color, amount))
	return _keep(key, {"texture": ImageTexture.create_from_image(image), "region": Rect2(Vector2.ZERO, Vector2(size)),
		"foot": Vector2(half)})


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
	return _keep(key, {"texture": ImageTexture.create_from_image(image), "region": Rect2(Vector2.ZERO, size), "foot": half})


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
