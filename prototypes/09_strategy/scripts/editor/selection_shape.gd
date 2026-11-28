# 矩形・角丸の矩形・楕円の輪郭を、マスごとの選択率に直す。
# 完全に内側・外側のマスは一度で判定し、境界だけを細かく調べる。
extends RefCounted

const Mask := preload("selection_mask.gd")


# マスの中心を含むか、境界のうち何割がマスにかかるかをマスクに書く。
static func raster(dimensions: Vector2i, rect: Rect2i, ellipse: bool, rounded: float, smooth_edge: bool):
	var result = Mask.new(dimensions)
	result.active = true
	var clipped := rect.intersection(Rect2i(Vector2i.ZERO, dimensions))
	var half := Vector2(rect.size) * 0.5
	var center := Vector2(rect.position) + half
	var radius := clampf(rounded, 0, minf(half.x, half.y))
	for y in range(clipped.position.y, clipped.end.y):
		for x in range(clipped.position.x, clipped.end.x):
			var amount := 1.0
			if ellipse or radius > 0:
				var offset := Vector2(x+0.5, y+0.5) - center
				amount = _coverage(offset, half, ellipse, radius, smooth_edge)
			result.values[y * dimensions.x + x] = amount
	return result


# 対称な形なので、中心からの距離の絶対値で最短点・最遠点を調べられる。
static func _inside(point: Vector2, half: Vector2, ellipse: bool, radius: float) -> bool:
	if ellipse:
		return (point / half).length_squared() <= 1.0
	var corner := (point - (half - Vector2.ONE * radius)).max(Vector2.ZERO)
	return corner.length_squared() <= radius * radius


# 縁のマスは縦横八つずつに分け、選択内に入った割合を返す。
static func _coverage(offset: Vector2, half: Vector2, ellipse: bool, radius: float, aa: bool) -> float:
	var distance := offset.abs()
	if not aa: return 1.0 if _inside(distance, half, ellipse, radius) else 0.0
	if _inside(distance + Vector2(0.5, 0.5), half, ellipse, radius): return 1.0
	if not _inside((distance - Vector2(0.5, 0.5)).max(Vector2.ZERO), half, ellipse, radius): return 0.0
	var count := 0
	for sy in 8:
		for sx in 8:
			var point := offset + (Vector2(sx+0.5, sy+0.5) / 8.0) - Vector2(0.5,0.5)
			if _inside(point.abs(), half, ellipse, radius): count += 1
	return count / 64.0


# 移動して地図からはみ出た部分を切り取り、濃さはそのまま保つ。
static func shifted(source, delta: Vector2i):
	var result = Mask.new(source.dimensions)
	result.active = source.active
	if not source.active: return result
	var region: Rect2i = source.bounds().intersection(Rect2i(-delta, source.dimensions))
	for y in range(region.position.y, region.end.y):
		for x in range(region.position.x, region.end.x):
			var cell := Vector2i(x,y)
			var dest := cell + delta
			result.values[dest.y * source.dimensions.x + dest.x] = source.values[y * source.dimensions.x + x]
	return result
