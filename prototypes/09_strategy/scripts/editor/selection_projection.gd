# 選択道具の座標を、操作中の画面と地図の間で変換する。
# 地図の外でも端の高さを延長し、形を描いてからマスクの寸法で切り取る。
extends RefCounted


# 画面に描かれた頂点との距離を、分割画面でも画面ピクセルで測る。
static func screen_point(ed, point: Vector2) -> Vector2:
	if ed.split_view.enabled:
		var pane = ed.split_view.pane(ed.split_view.active)
		return pane.global_position + pane._g(point.x,point.y)
	return ed.get_canvas_transform() * ed._g(point.x,point.y)


# マスの判定では、実際に描かれた天面・崖があれば優先する。
static func cell_at(ed, screen: Vector2, hit: Vector2i) -> Vector2i:
	if ed.map.in_bounds(hit): return hit
	return Vector2i(ground_point(ed,screen,hit).floor())


# 自由選択はマスの中の小数位置を保持する。崖に当たったらその手前の辺を使う。
static func ground_point(ed, screen: Vector2, cell: Vector2i) -> Vector2:
	var surface = ed
	var world: Vector2 = ed.get_canvas_transform().affine_inverse() * screen
	if ed.split_view.enabled:
		surface = ed.split_view.pane(ed.split_view.active)
		world = screen - surface.global_position
		if ed.map.in_bounds(cell): return surface.ground(world)
	if not ed.map.in_bounds(cell): return _outside(ed,surface,world)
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


# 画面の点を高度ゼロの面に戻す。斜め表示は視線に沿って高さを調べ、
# 地図の外に描いた取っ手や自由選択の輪郭と同じ位置へ戻す。
static func _outside(ed, surface, world: Vector2) -> Vector2:
	var origin: Vector2 = surface.to_screen(0,0,0)
	var right: Vector2 = surface.to_screen(1,0,0) - origin
	var down: Vector2 = surface.to_screen(0,1,0) - origin
	var floor_point := Transform2D(right,down,origin).affine_inverse() * world
	if surface.view_mode == "top": return floor_point
	var low := 0.0
	var high: float = 255.0 * ed.view.step / ed.tileset.tile_h
	for i in 22:
		var mid := (low+high)*0.5
		var point := floor_point + Vector2.ONE*mid
		var gap: float = (world.y - surface._g(point.x,point.y).y) / (right.y+down.y)
		if absf(gap) < 0.0001: return point + Vector2.ONE*gap
		if gap > 0: low = mid
		else: high = mid
	return floor_point + Vector2.ONE*((low+high)*0.5)
