# 自己交差を含む自由選択を偶奇則で塗る。AA時は各マスに含まれる実面積を積分する。
extends RefCounted

const Mask := preload("selection_mask.gd")


# 各行を横切る辺だけを集める。水平辺は上下端の数え方に影響しない。
static func raster(dimensions: Vector2i, vertices: Array[Vector2], antialias: bool) -> EditorSelectionMask:
	var result := Mask.new(dimensions)
	result.active = true
	if vertices.size() < 3: return result
	var rows := {}
	var previous := vertices.back() as Vector2
	for vertex in vertices:
		if previous.y != vertex.y:
			var a := previous if previous.y < vertex.y else vertex
			var b := vertex if previous.y < vertex.y else previous
			var edge := Vector4(a.x,a.y,b.x,b.y)
			for y in range(maxi(0,floori(a.y)),mini(dimensions.y,ceili(b.y))):
				if not rows.has(y): rows[y] = []
				rows[y].append(edge)
		previous = vertex
	for y: int in rows:
		if antialias: _area_row(result,y,rows[y])
		else: _center_row(result,y,rows[y])
	return result


# 辺と水平線の交点のX座標。辺の上下端はあらかじめ小さいYから並べてある。
static func _x(edge: Vector4, y: float) -> float:
	return edge.x + (y-edge.y)*(edge.z-edge.x)/(edge.w-edge.y)


# マス中心が対になった交点間にあれば1。各辺は上端を含み、下端を含まない。
static func _center_row(mask: EditorSelectionMask, row: int, edges: Array) -> void:
	var y := row+0.5
	var cuts := PackedFloat64Array()
	for edge: Vector4 in edges:
		if edge.y <= y and y < edge.w: cuts.append(_x(edge,y))
	cuts.sort()
	for i in range(1,cuts.size(),2):
		var start := maxi(0,ceili(cuts[i-1]-0.5))
		var end := mini(mask.dimensions.x,ceili(cuts[i]-0.5))
		for x in range(start,end): mask.values[row*mask.dimensions.x+x] = 1


# 頂点と自己交差の高さで行を分けると、細い帯の中で各辺の左右の順序が変化しない。
static func _area_row(mask: EditorSelectionMask, row: int, edges: Array) -> void:
	var levels := PackedFloat64Array([float(row),row+1.0])
	for i in edges.size():
		var a: Vector4 = edges[i]
		if a.y > row and a.y < row+1: levels.append(a.y)
		if a.w > row and a.w < row+1: levels.append(a.w)
		for j in i:
			var b: Vector4 = edges[j]
			var low := maxf(row,maxf(a.y,b.y))
			var high := minf(row+1,minf(a.w,b.w))
			if low >= high: continue
			var gap_low := _x(a,low)-_x(b,low)
			var gap_high := _x(a,high)-_x(b,high)
			if gap_low*gap_high < 0:
				levels.append(lerpf(low,high,gap_low/(gap_low-gap_high)))
	levels.sort()
	for i in range(1,levels.size()):
		var low := levels[i-1]
		var high := levels[i]
		if high <= low: continue
		var mid := (low+high)*0.5
		var boundaries: Array[Vector2] = []
		for edge: Vector4 in edges:
			if edge.y <= mid and mid < edge.w:
				boundaries.append(Vector2(_x(edge,low),_x(edge,high)))
		boundaries.sort_custom(func(a: Vector2,b: Vector2) -> bool: return a.x+a.y < b.x+b.y)
		for k in range(1,boundaries.size(),2):
			_add_strip(mask,row,high-low,boundaries[k-1],boundaries[k])


# 高さ方向に直線的に動く辺が一マス幅の中で覆う平均幅。
# 0〜1に切り詰めた直線の積分は、斜めの境界でもサンプル点を必要としない。
static func _mean_width(a: float, b: float) -> float:
	var low := minf(a,b)
	var high := maxf(a,b)
	if low >= 1: return 1
	if high <= 0: return 0
	if high == low: return clampf(low,0,1)
	var start := clampf(low,0,1)
	var end := clampf(high,0,1)
	return (0.5*(end*end-start*start)+maxf(0,high-1))/(high-low)


# 対になった二本の直線の間にある台形だけを各マスに足す。
static func _add_strip(mask: EditorSelectionMask, row: int, height: float, left: Vector2, right: Vector2) -> void:
	var first := maxi(0,floori(minf(left.x,left.y)))
	var end := mini(mask.dimensions.x,ceili(maxf(right.x,right.y)))
	for x in range(first,end):
		var width := _mean_width(right.x-x,right.y-x) - _mean_width(left.x-x,left.y-x)
		var index := row*mask.dimensions.x+x
		mask.values[index] = clampf(mask.values[index]+height*width,0,1)
