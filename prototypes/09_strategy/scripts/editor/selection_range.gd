# 色域・ファジー選択で、指定した条件をすべて満たすマスを求める。
# 距離は地図上のマスの中心で測る。地図やレイヤーには書き込まない。
extends RefCounted

const Similarity := preload("selection_similarity.gd")
const ORIGINAL := "従来の地形"


# 高さは絶対値。地図全体を固定条件だけで選ぶとき、開始位置は地図外でもよい。
static func select(map, start: Vector2i, criterion: String, threshold: int, connected: bool,
		diagonal: bool, antialias: bool, config: Dictionary, definitions: Dictionary,
		source := PackedInt32Array()) -> EditorSelectionMask:
	var near: bool = config.get("near", true)
	var by_height: bool = config.get("height", false)
	var by_slope: bool = config.get("slope", false)
	var by_terrain: bool = config.get("terrain", false)
	var by_distance: bool = config.get("distance", false)
	var fixed_conditions := by_height or by_slope or by_terrain or by_distance
	if near and not fixed_conditions:
		return Similarity.select(map, start, criterion, threshold, connected, diagonal, antialias, source)

	var size_in_cells := Vector2i(map.width, map.height)
	var mask := EditorSelectionMask.new(size_in_cells)
	mask.active = true
	if not fixed_conditions or ((connected or near) and not map.in_bounds(start)): return mask
	if source.is_empty(): source = map.heights
	if near:
		mask = Similarity.select(map, start, criterion, threshold, false, false, false, source)
	else:
		mask.all()

	var low: int = config.get("height_min", 0)
	var high: int = config.get("height_max", 255)
	var slope_low: int = config.get("slope_min", 0)
	var slope_high: int = config.get("slope_max", 255)
	var terrain_ids := _id_set(config.get("ids", []))
	var category: String = config.get("category", "")
	var distances := PackedByteArray()
	var far: bool = config.get("far", false)
	var offsets := Similarity.SIDES + Similarity.CORNERS if config.get("slope_diagonal", false) else Similarity.SIDES
	var terrain: Array = map.terrain
	if by_distance:
		distances = _within_distance(terrain, size_in_cells, _id_set(config.get("near_ids", [])),
			config.get("radius", 1), config.get("metric", 0))
	if by_terrain and not category.is_empty():
		# 未分類の既存地形と独自地図の地形にも、パレットと同じ分類を使う。
		for terrain_id in terrain:
			if not terrain_ids.has(terrain_id):
				terrain_ids[terrain_id] = definitions.get(terrain_id, {}).get("category", ORIGINAL) == category
	for i in mask.values.size():
		if mask.values[i] <= 0: continue
		if by_height and (source[i] < low or source[i] > high):
			mask.values[i] = 0
		elif by_terrain and not terrain_ids.get(terrain[i], false):
			mask.values[i] = 0
		elif by_distance and (distances[i] != 0) == far:
			mask.values[i] = 0
		elif by_slope:
			var difference := _slope(source, size_in_cells, i, offsets)
			if difference < slope_low or difference > slope_high: mask.values[i] = 0
	if connected: mask = _connected(mask, start, diagonal)
	if antialias: Similarity._smooth_corners(mask)
	return mask


# 複数の地形を毎マス定数時間で照合する。
static func _id_set(ids: Array) -> Dictionary:
	var result := {}
	for terrain_id in ids: result[terrain_id] = true
	return result


# 指定した方向のうち、地図内にある隣のマスとの最大の絶対差を返す。
static func _slope(source: PackedInt32Array, size_in_cells: Vector2i, index: int, offsets: Array) -> int:
	@warning_ignore("integer_division")
	var cell := Vector2i(index % size_in_cells.x, index / size_in_cells.x)
	var boundary := Rect2i(Vector2i.ZERO, size_in_cells)
	var difference := 0
	for offset: Vector2i in offsets:
		var neighbor := cell + offset
		if boundary.has_point(neighbor):
			var next := neighbor.y * size_in_cells.x + neighbor.x
			difference = maxi(difference, absi(source[next] - source[index]))
	return difference


# 各行で最寄りの地形までの横距離を取り、その距離で届く縦区間を列ごとに加算する。
# 半径や対象地形の数が増えても、横・縦の走査回数は一定。
static func _within_distance(terrain: Array, size_in_cells: Vector2i, ids: Dictionary,
		radius: int, metric: int) -> PackedByteArray:
	var w := size_in_cells.x
	var h := size_in_cells.y
	var hits := PackedByteArray()
	hits.resize(w * h)
	if ids.is_empty() or hits.is_empty(): return hits
	radius = clampi(radius, 0, w + h)
	var vertical_reach := PackedInt32Array()
	for dx in range(mini(radius, w - 1) + 1):
		match metric:
			1: vertical_reach.append(radius)
			2: vertical_reach.append(floori(sqrt(float(radius * radius - dx * dx))))
			_: vertical_reach.append(radius - dx)
	var row_distance := PackedInt32Array()
	row_distance.resize(w)
	var changes := PackedInt32Array()
	changes.resize(w * h)
	var unreachable := w + radius + 1
	for y in h:
		var row := y * w
		var last := -unreachable
		for x in w:
			if ids.has(terrain[row + x]): last = x
			row_distance[x] = x - last
		last = unreachable
		for x in range(w - 1, -1, -1):
			if row_distance[x] == 0: last = x
			var dx := mini(row_distance[x], last - x)
			if dx >= vertical_reach.size(): continue
			var reach := vertical_reach[dx]
			changes[maxi(0, y - reach) * w + x] += 1
			var after := y + reach + 1
			if after < h: changes[after * w + x] -= 1
	for i in hits.size():
		if i >= w: changes[i] += changes[i - w]
		if changes[i] > 0: hits[i] = 1
	return hits


# 条件に合うマスの中だけを開始位置からたどり、飛び地を除く。
static func _connected(mask: EditorSelectionMask, start: Vector2i, diagonal: bool) -> EditorSelectionMask:
	var result := EditorSelectionMask.new(mask.dimensions)
	result.active = true
	if mask.value(start) <= 0: return result
	var w := mask.dimensions.x
	var offsets := Similarity.SIDES + Similarity.CORNERS if diagonal else Similarity.SIDES
	var queue: Array[Vector2i] = [start]
	var head := 0
	result.values[start.y * w + start.x] = 1
	while head < queue.size():
		var cell := queue[head]
		head += 1
		for offset: Vector2i in offsets:
			var neighbor := cell + offset
			if not mask.contains(neighbor): continue
			var i := neighbor.y * w + neighbor.x
			if mask.values[i] <= 0 or result.values[i] > 0: continue
			result.values[i] = 1
			queue.append(neighbor)
	return result
