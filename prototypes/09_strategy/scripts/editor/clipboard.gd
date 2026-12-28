# エディターの地図タブで共有する、地面と物の写し。
# すべての位置を選択の左上から数えるので、元の地図を閉じても使える。
extends RefCounted

const BattleMap := preload("res://scripts/battle_map.gd")

var size := Vector2i.ZERO
var tiles := {}
var objects: Array = []
var min_height := 0
var source_origin := Vector2i.ZERO


# 地図の中にあるマスと、範囲に丸ごと収まる物を写す。
func copy(map, rect: Rect2i, selection = null, source_objects = null) -> void:
	var area := rect.intersection(Rect2i(0, 0, map.width, map.height))
	size = area.size
	source_origin = area.position
	tiles.clear()
	objects.clear()
	min_height = 255 if area.has_area() else 0
	if not area.has_area(): return
	for y in size.y:
		for x in size.x:
			var p := Vector2i(x, y)
			if selection != null and selection.value(area.position + p) <= 0.0: continue
			var i: int = map.idx(area.position + p)
			tiles[p] = [map.terrain[i], map.heights[i], map.edge[i]]
			min_height = mini(min_height, map.heights[i])
	var candidates: Array = map.objects if source_objects == null else source_objects
	for ob: Dictionary in candidates:
		var pos := Vector2i(ob.x, ob.y)
		if not area.has_point(pos): continue
		var cells: Array[Vector2i] = map.object_cells(ob)
		if not cells.all(area.has_point): continue
		if selection != null and cells.any(func(c: Vector2i) -> bool: return selection.value(c) < 0.5): continue
		var item: Dictionary = ob.duplicate()
		item.directional = bool(ob.def.get("directional", false))
		item.decal = bool(ob.def.get("decal", false))
		item.erase("def")
		item.erase("base")
		item.erase("event_name")
		for key in item.keys():   # 子の物など、地図が作り直す内部の欄（親を指すので写さない）
			if String(key).begins_with("_"): item.erase(key)
		# 素材の基準位置は固定。足跡は選択の座標で別に持ち、繰り返し変換できるようにする。
		if cells.is_empty(): continue
		var footprint: Array[Vector2i] = []
		var first := cells[0]
		for cell in cells:
			footprint.append(cell - area.position)
			first = first.min(cell)
		item.footprint = footprint
		item.footprint_offset = first - pos
		item.pos = pos - area.position
		item.x = item.pos.x
		item.y = item.pos.y
		objects.append(item)


# 右回りの直角回転を times 回施した、新しい写しを返す。
func rotated(times: int, as_prefab := false):
	return _transformed(posmod(times, 4), false, false, as_prefab)


# 水平・垂直の指定した軸で裏返した、新しい写しを返す。
func flipped(h: bool, v: bool, as_prefab := false):
	return _transformed(0, h, v, as_prefab)


# 入力の大きさを使ってマスを移し、物の基準マスにも同じ変換を使う。
func _position(p: Vector2i, turns: int, h: bool, v: bool) -> Vector2i:
	if h: p.x = size.x - 1 - p.x
	if v: p.y = size.y - 1 - p.y
	match turns:
		1: return Vector2i(size.y - 1 - p.y, p.x)
		2: return size - Vector2i.ONE - p
		3: return Vector2i(p.y, size.x - 1 - p.x)
	return p


# 元の写しに手を加えず、位置と、階段など向きのある物の方角をそろえる。
func _transformed(turns: int, h: bool, v: bool, as_prefab: bool):
	var result = get_script().new()
	result.size = Vector2i(size.y, size.x) if turns % 2 else size
	result.min_height = min_height
	result.source_origin = source_origin
	for p in tiles:
		result.tiles[_position(p, turns, h, v)] = tiles[p].duplicate()
	for source in objects:
		var item: Dictionary = source.duplicate(true)
		var footprint: Array[Vector2i] = item.footprint
		var first := _position(footprint[0], turns, h, v)
		for i in footprint.size():
			footprint[i] = _position(footprint[i], turns, h, v)
			first = first.min(footprint[i])
		item.pos = first - item.footprint_offset
		# 絵の微調整はマス内の相対量なので、地図サイズによる平行移動は加えない。
		var dx: float = item.get("dx", 0.0)
		var dy: float = item.get("dy", 0.0)
		if dx != 0.0 or dy != 0.0:
			if h: dx = -dx
			if v: dy = -dy
			for i in turns:
				var previous_x := dx
				dx = -dy
				dy = previous_x
			item.dx = dx
			item.dy = dy
		item.x = item.pos.x
		item.y = item.pos.y
		if (as_prefab or item.has("prefab_pose")) and not bool(item.get("decal", false)):
			item.prefab_pose = BattleMap.compose_prefab_pose(item.get("prefab_pose", {}), turns, h, v)
		if item.directional:
			var direction: int = item.get("dir", 0)
			if h: direction = 2 - direction
			if v: direction = -direction
			item.dir = posmod(direction + turns, 4)
		result.objects.append(item)
	return result
