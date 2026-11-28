# 選択メニューの境界・大きさの計算。元の選択を保ったまま新しい選択を返す。
# 部分的に選んだマスの値を保ち、地図の外側は選択量0として扱う。
extends RefCounted

const Mask := preload("selection_mask.gd")


# 半径はマス単位。地図の対角線を覆う円盤より大きな計算領域を作らない。
static func transform(source: EditorSelectionMask, action: String, radius: float = 1, soft: bool = false) -> EditorSelectionMask:
	var result := source.copy()
	if source.is_empty(): return result
	var extent := ceili(Vector2(source.dimensions).length())
	var reach := clampi(radius, 0, extent)
	match action:
		"feather": result.feather(clampf(radius,0,extent))
		"sharpen":
			for i in result.values.size():
				result.values[i] = 1.0 if result.values[i] >= 0.5 else 0.0
		"grow", "shrink":
			result = _disk(source, reach, action == "grow")
		"border":
			# 幅を内外に分ける。奇数幅の余った1マスは内側に取る。
			var width := maxi(radius, 0)
			var outer_width := mini(width >> 1, extent)
			var inner_width := mini((width >> 1) + (width % 2), extent)
			result = _disk(source, outer_width, true)
			var inner := _disk(source, inner_width, false)
			for i in result.values.size():
				result.values[i] -= inner.values[i]
			if soft and reach > 0: result.feather(maxf(1.0, reach * 0.5))
		"remove_holes": _fill_holes(result)
		"round":
			result = _disk(_disk(source, reach, false), reach, true)
	return result


# 飛ばしてよい位置をたどり、同じ場所を次回は短い経路で飛ばせるようにする。
static func _next(links: PackedInt32Array, index: int) -> int:
	while links[index] != index:
		links[index] = links[links[index]]
		index = links[index]
	return index


# 値が等しい横の連続区間をまとめる。各円盤の最大（最小）となる値から先に使う。
static func _runs(source: EditorSelectionMask, grow: bool) -> Array[Vector4]:
	var runs: Array[Vector4] = []
	var width := source.dimensions.x
	var unchanged := 0.0 if grow else 1.0
	for y in source.dimensions.y:
		var x := 0
		while x < width:
			var left := x
			var value := source.values[y * width + x]
			x += 1
			while x < width and source.values[y * width + x] == value: x += 1
			if value != unchanged: runs.append(Vector4(left, x - 1, y, value))
	if grow: runs.sort_custom(func(a: Vector4, b: Vector4) -> bool: return a.w > b.w)
	else: runs.sort_custom(func(a: Vector4, b: Vector4) -> bool: return a.w < b.w)
	return runs


# 円盤内の最大値で拡大、最小値で縮小する。先に確定したマス・行には書き直さない。
static func _disk(source: EditorSelectionMask, radius: int, grow: bool) -> EditorSelectionMask:
	if radius <= 0 or source.is_empty(): return source.copy()
	var size := source.dimensions
	var result := Mask.new(size)
	result.active = true
	var map_rect := Rect2i(Vector2i.ZERO, size)
	var target := source.bounds().grow(radius).intersection(map_rect) if grow else map_rect.grow(-radius)
	if not target.has_area(): return result
	var stride := target.size.x + 1
	var links := PackedInt32Array()
	var remaining := PackedInt32Array()
	var rows := PackedInt32Array()
	links.resize(stride * target.size.y)
	remaining.resize(target.size.y)
	rows.resize(target.size.y + 1)
	for i in links.size(): links[i] = i
	for i in rows.size(): rows[i] = i
	remaining.fill(target.size.x)
	if not grow:
		for y in range(target.position.y, target.end.y):
			for x in range(target.position.x, target.end.x):
				result.values[y * size.x + x] = 1.0
	var half_width := PackedInt32Array()
	half_width.resize(radius + 1)
	for dy in radius + 1: half_width[dy] = floori(sqrt(float(radius * radius - dy * dy)))
	for run in _runs(source, grow):
		if _next(rows, 0) == target.size.y: break
		var source_y := int(run.z)
		var first_row := maxi(0, source_y - radius - target.position.y)
		var last_row := mini(target.size.y - 1, source_y + radius - target.position.y)
		if first_row > last_row: continue
		var row := _next(rows, first_row)
		while row <= last_row:
			var y := target.position.y + row
			var dx := half_width[absi(y - source_y)]
			var left := maxi(target.position.x, int(run.x) - dx)
			var right := mini(target.end.x - 1, int(run.y) + dx)
			if left <= right:
				var base := row * stride - target.position.x
				var cell := _next(links, base + left)
				while cell <= base + right:
					result.values[y * size.x + cell - base] = run.w
					var following := _next(links, cell + 1)
					links[cell] = following
					cell = following
					remaining[row] -= 1
			var next_row := _next(rows, row + 1)
			if remaining[row] == 0: rows[row] = next_row
			row = next_row
	return result


# 地図の端に通じる値0のマスだけに印を付ける。斜めのすき間はつながりと数えない。
static func _fill_holes(result: EditorSelectionMask) -> void:
	var width := result.dimensions.x
	var height := result.dimensions.y
	var outside := PackedByteArray()
	var queue := PackedInt32Array()
	outside.resize(result.values.size())
	for x in width:
		_visit(x, result.values, outside, queue)
		_visit((height - 1) * width + x, result.values, outside, queue)
	for y in range(1, height - 1):
		_visit(y * width, result.values, outside, queue)
		_visit(y * width + width - 1, result.values, outside, queue)
	var head := 0
	while head < queue.size():
		var cell := queue[head]
		head += 1
		if cell % width > 0: _visit(cell - 1, result.values, outside, queue)
		if cell % width < width - 1: _visit(cell + 1, result.values, outside, queue)
		if cell >= width: _visit(cell - width, result.values, outside, queue)
		if cell < (height - 1) * width: _visit(cell + width, result.values, outside, queue)
	for i in outside.size():
		if outside[i] == 0 and result.values[i] == 0.0: result.values[i] = 1.0


# 値0の同じマスを二度並べないよう、追加する時点で印を付ける。
static func _visit(cell: int, values: PackedFloat32Array, outside: PackedByteArray, queue: PackedInt32Array) -> void:
	if outside[cell] == 0 and values[cell] == 0.0:
		outside[cell] = 1
		queue.append(cell)
