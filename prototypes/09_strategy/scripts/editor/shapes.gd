# 四角・太さを持つ直線・四方向でつながる範囲を求める。
extends RefCounted

# 両端を含む四角を地図まで切り詰める。
static func rect_cells(a: Vector2i,b: Vector2i,map) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	var lo := a.min(b).max(Vector2i.ZERO)
	var hi := a.max(b).min(Vector2i(map.width-1,map.height-1))
	for y in range(lo.y,hi.y+1):
		for x in range(lo.x,hi.x+1):
			result.append(Vector2i(x,y))
	return result

# 最も近い45度刻みの方向に終点を固定する。
static func snapped(a: Vector2i,b: Vector2i) -> Vector2i:
	var d := b-a
	if absf(d.y) < absf(d.x)*0.414214: return Vector2i(b.x,a.y)
	if absf(d.x) < absf(d.y)*0.414214: return Vector2i(a.x,b.y)
	return a + d.sign()*maxi(absi(d.x),absi(d.y))

# ブレゼンハムの直線を丸いブラシで太くする。
static func line_cells(a: Vector2i,b: Vector2i,radius: int,map) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	var seen := {}
	var diff := (b-a).abs()
	var step := (b-a).sign()
	var err := diff.x-diff.y
	while true:
		for y in range(-radius,radius+1):
			for x in range(-radius,radius+1):
				var c := a+Vector2i(x,y)
				if x*x+y*y <= radius*radius+radius and map.in_bounds(c) and not seen.has(c):
					result.append(c)
					seen[c] = true
		if a == b: break
		var twice := 2*err
		if twice > -diff.y:
			err -= diff.y
			a.x += step.x
		if twice < diff.x:
			err += diff.x
			a.y += step.y
	return result

# 同じ値のマスを集め、上限を越える場合は編集対象を空にする。
static func flood_cells(map,start: Vector2i,same: Callable,limit := 20000) -> Dictionary:
	var cells: Array[Vector2i] = []
	if map.in_bounds(start) and same.call(map.idx(start)): cells.append(start)
	var seen := {start:true}
	var head := 0
	while head < cells.size():
		var c := cells[head]
		head += 1
		for step: Vector2i in [Vector2i.LEFT,Vector2i.RIGHT,Vector2i.UP,Vector2i.DOWN]:
			var n := c+step
			if map.in_bounds(n) and not seen.has(n):
				seen[n] = true
				if same.call(map.idx(n)):
					cells.append(n)
					if cells.size() > limit:
						cells.clear()
						return {"cells":cells,"hit_limit":true}
	return {"cells":cells,"hit_limit":false}
