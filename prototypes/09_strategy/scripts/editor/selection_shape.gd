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
	if not clipped.has_area(): return result
	var zero := PackedFloat32Array()
	var one := PackedFloat32Array()
	zero.resize(dimensions.x)
	one.resize(dimensions.x)
	one.fill(1)
	var output := PackedFloat32Array()
	var standard_row := zero.slice(0,clipped.position.x) + one.slice(0,clipped.size.x) + zero.slice(clipped.end.x)
	for y in dimensions.y:
		if y < clipped.position.y or y >= clipped.end.y:
			output.append_array(zero)
			continue
		if not ellipse and radius == 0:
			output.append_array(standard_row)
			continue
		# 各行で完全に内側の区間は一括で埋める。丸めの境界には両側1マスの余裕を残す。
		var dy := absf(y+0.5-center.y)
		var margin := 0.5 if smooth_edge else 0.0
		var outer := _span(maxf(0,dy-margin),half,ellipse,radius)+margin+1
		var inner := _span(dy+margin,half,ellipse,radius)-margin-1
		var left := clampi(ceili(center.x-0.5-outer),clipped.position.x,clipped.end.x)
		var right := clampi(floori(center.x-0.5+outer)+1,left,clipped.end.x)
		var first := clampi(ceili(center.x-0.5-inner),left,right)
		var last := clampi(floori(center.x-0.5+inner)+1,first,right)
		var row := zero.slice(0,left)
		for x in range(left,first):
			row.append(_coverage(Vector2(x+0.5,y+0.5)-center,half,ellipse,radius,smooth_edge))
		row.append_array(one.slice(0,last-first))
		for x in range(last,right):
			row.append(_coverage(Vector2(x+0.5,y+0.5)-center,half,ellipse,radius,smooth_edge))
		row.append_array(zero.slice(right))
		output.append_array(row)
	result.values = output
	return result


static func _span(dy: float,half: Vector2,ellipse: bool,radius: float) -> float:
	if dy > half.y: return -1
	if ellipse: return half.x*sqrt(maxf(0,1-pow(dy/half.y,2)))
	var corner_y := maxf(0,dy-half.y+radius)
	return half.x-radius+sqrt(maxf(0,radius*radius-corner_y*corner_y))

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
