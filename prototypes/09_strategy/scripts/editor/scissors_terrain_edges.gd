# 地形または分類の境目をマスの辺として探索する。マスの中心で選択を判定できるよう、
# 岸の内外のマスではなく、その間の格子点を結ぶ。
extends AStarGrid2D

var map
var categories := {}
var by_category := false
var off_edge_cost := 1.0


func setup(source, definitions: Dictionary, grouped: bool, strength: float) -> void:
	map = source
	by_category = grouped
	if by_category:
		for id in definitions:
			categories[id] = definitions[id].get("category", preload("selection_range.gd").ORIGINAL)
	off_edge_cost = 1.0 + strength * 12.0


func _different(a: Vector2i, b: Vector2i) -> bool:
	if not map.in_bounds(a) or not map.in_bounds(b): return false
	var first: String = map.terrain[map.idx(a)]
	var second: String = map.terrain[map.idx(b)]
	if first == second: return false
	if not by_category: return true
	const OTHER := preload("selection_range.gd").ORIGINAL
	return categories.get(first, OTHER) != categories.get(second, OTHER)


# 横の辺は上下、縦の辺は左右のマスの境目。
func _is_edge(a: Vector2i, b: Vector2i) -> bool:
	var corner := a.min(b)
	if a.y == b.y: return _different(corner, corner + Vector2i.UP)
	if a.x == b.x: return _different(corner, corner + Vector2i.LEFT)
	return false


func _compute_cost(a: Vector2i, b: Vector2i) -> float:
	if _is_edge(a, b): return 1.0
	return off_edge_cost * Vector2(a).distance_to(Vector2(b))


# 角で曲がる岸では、2辺が交わる角を留め点にする。
func anchor(cell: Vector2i) -> Vector2i:
	var best := cell
	var best_count := -1
	for corner: Vector2i in [cell, cell + Vector2i.RIGHT, cell + Vector2i.DOWN, cell + Vector2i.ONE]:
		var count := 0
		var across := Vector2i.RIGHT if corner.x == cell.x else Vector2i.LEFT
		var along := Vector2i.DOWN if corner.y == cell.y else Vector2i.UP
		if _is_edge(corner, corner + across): count += 1
		if _is_edge(corner, corner + along): count += 1
		if count > best_count:
			best_count = count
			best = corner
	return best


func segment(first: Vector2, last: Vector2) -> PackedVector2Array:
	var last_cell := Vector2i(map.width - 1, map.height - 1)
	var a := anchor(Vector2i(first.floor()).clamp(Vector2i.ZERO, last_cell))
	var b := anchor(Vector2i(last.floor()).clamp(Vector2i.ZERO, last_cell))
	region = Rect2i(a, Vector2i.ONE).merge(Rect2i(b, Vector2i.ONE)).grow(8).intersection(
		Rect2i(Vector2i.ZERO, last_cell + Vector2i(2, 2)))
	update()
	var path := get_id_path(a, b)
	for i in range(1, path.size()):
		if _is_edge(path[i - 1], path[i]):
			var points := PackedVector2Array()
			for vertex: Vector2i in path: points.append(Vector2(vertex))
			return points
	return PackedVector2Array([first, last])
