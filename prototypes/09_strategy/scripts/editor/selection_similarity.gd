# ファジー選択と色域の選択。高さは開始マスとの差、地形は地形IDで比較する。
# ファジーのみ隣り合う適合マスをたどる。しきい値がなだらかな坂で累積しないようにする。
extends RefCounted

const SIDES := [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]
const CORNERS := [Vector2i(-1,-1), Vector2i(1,-1), Vector2i(1,1), Vector2i(-1,1)]


# 地図に触れず、一つの未合成マスクを返す。地図の外を指定すると空になる。
static func select(map, start: Vector2i, criterion: String, threshold: int, connected: bool,
		diagonal: bool, antialias: bool, source := PackedInt32Array()) -> EditorSelectionMask:
	var size_in_cells := Vector2i(map.width, map.height)
	var mask := EditorSelectionMask.new(size_in_cells)
	mask.active = true
	if not map.in_bounds(start): return mask
	var origin: int = map.idx(start)
	if source.is_empty(): source = map.heights
	var height: int = source[origin]
	var terrain: String = map.terrain[origin]
	var compare_height := criterion != "terrain"
	var compare_terrain := criterion != "height"
	var tolerance := clampi(threshold, 0, 255)
	if connected:
		var queue := PackedInt32Array([origin])
		var seen := PackedByteArray()
		seen.resize(mask.values.size())
		seen[origin] = 1
		var offsets := SIDES + CORNERS if diagonal else SIDES
		var head := 0
		while head < queue.size():
			var index := queue[head]
			head += 1
			if not _matches(source,map, index, height, terrain, tolerance, compare_height, compare_terrain): continue
			mask.values[index] = 1.0
			var cell := Vector2i(index % size_in_cells.x, floori(float(index) / size_in_cells.x))
			for offset: Vector2i in offsets:
				var neighbor := cell + offset
				if not map.in_bounds(neighbor): continue
				var next: int = map.idx(neighbor)
				if seen[next] != 0: continue
				seen[next] = 1
				queue.append(next)
	else:
		for i in mask.values.size():
			if _matches(source,map, i, height, terrain, tolerance, compare_height, compare_terrain):
				mask.values[i] = 1.0
	if antialias: _smooth_corners(mask)
	return mask


# 高さ・地形はそれぞれ指定されている場合だけ判定する。しきい値と等しい差も含む。
static func _matches(source: PackedInt32Array,map, index: int, height: int, terrain: String, threshold: int,
		compare_height: bool, compare_terrain: bool) -> bool:
	return (not compare_height or absi(source[index] - height) <= threshold) and (not compare_terrain or map.terrain[index] == terrain)


# 加わったマスの凸角を半径半マスの円弧で滑らかにし、外にある不適合マスには広げない。
static func _smooth_corners(mask: EditorSelectionMask) -> void:
	var w := mask.dimensions.x
	var h := mask.dimensions.y
	var cut := 0.25 * (1.0 - PI / 4.0)
	for y in h:
		for x in w:
			var i := y * w + x
			if mask.values[i] <= 0.0: continue
			var side_x := int(x > 0 and mask.values[i-1] <= 0.0) + int(x + 1 < w and mask.values[i+1] <= 0.0)
			var side_y := int(y > 0 and mask.values[i-w] <= 0.0) + int(y + 1 < h and mask.values[i+w] <= 0.0)
			mask.values[i] = 1.0 - cut * side_x * side_y
