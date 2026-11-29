# 覆い・崖の面はあるマスだけを管理する。保存用にはマス番号の順に並べる。
extends RefCounted


static func decode(raw: Variant, count: int) -> Dictionary:
	var cells := {}
	if not raw is Array: return cells
	for pair in raw:
		if not pair is Array or pair.size() != 2 or not pair[1] is String: continue
		if typeof(pair[0]) not in [TYPE_INT, TYPE_FLOAT]: continue
		var i := int(pair[0])
		if i == pair[0] and i >= 0 and i < count and not pair[1].is_empty():
			cells[i] = pair[1]
	return cells


static func encode(cells: Dictionary) -> Array:
	var keys := cells.keys()
	keys.sort()
	var pairs := []
	for i in keys: pairs.append([i, cells[i]])
	return pairs


static func shifted(cells: Dictionary, old_width: int, size: Vector2i, delta: Vector2i) -> Dictionary:
	var result := {}
	var bounds := Rect2i(Vector2i.ZERO, size)
	for i: int in cells:
		var p := Vector2i(i % old_width, i / old_width) + delta
		if bounds.has_point(p): result[p.y * size.x + p.x] = cells[i]
	return result
