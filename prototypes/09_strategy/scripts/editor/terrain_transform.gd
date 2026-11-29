# 地形だけを切り出して変形し、同じレイヤーに戻す。
# 高さ・影響度・レイヤーマスクは元の地図上の位置に残す。
extends RefCounted


# 地形IDの切り取り元と、切り取った後のレイヤーを作る。
static func cut(ed, layer: Dictionary, area: Rect2i, mask: EditorSelectionMask, background: bool) -> Array:
	var stack = ed.layer_stack
	var image: Dictionary = stack.sheet("変形する地形", area.size)
	image.offset = area.position
	var left := layer.duplicate()
	left.terrain = layer.terrain.duplicate()
	for key in stack.Surfaces.KEYS: left[key] = layer[key].duplicate()
	var empty: String = "unset" if background else ""
	for y in area.size.y:
		for x in area.size.x:
			var c := area.position + Vector2i(x,y)
			if mask != null and mask.value(c) < 0.5: continue
			if ed.mask_enabled and ed.is_masked(c): continue
			var j: int = stack.local_index(layer,c)
			if j < 0: continue
			var i := y * area.size.x + x
			image.terrain[i] = layer.terrain[j]
			image.influence[i] = 1.0
			left.terrain[j] = empty
			for key in stack.Surfaces.KEYS:
				if layer[key].has(j):
					image[key][i] = layer[key][j]
					left[key].erase(j)
	return [image, left]


# 必要な分だけレイヤー枠を広げ、既存の各配列を地図上の同じ位置に写す。
static func _expanded(stack, layer: Dictionary, area: Rect2i) -> Dictionary:
	var result := layer.duplicate()
	if stack.area(layer) == area:
		result.terrain = layer.terrain.duplicate()
		for key in stack.Surfaces.KEYS: result[key] = layer[key].duplicate()
		return result
	var arrays: Dictionary = stack.sheet(layer.name, area.size)
	var keys := ["heights", "influence", "terrain"]
	for optional in ["mask","coverage"]:
		if not layer.has(optional): continue
		var values := PackedFloat32Array()
		values.resize(area.get_area())
		values.fill(1.0)
		arrays[optional] = values
		keys.append(optional)
	for key in keys: result[key] = arrays[key]
	result.size = area.size
	result.offset = area.position
	for key in stack.Surfaces.KEYS:
		result[key] = {}
		stack.Surfaces.overlay(result[key],area,layer[key],stack.area(layer),area)
	var delta: Vector2i = layer.offset - area.position
	for y in layer.size.y:
		for x in layer.size.x:
			var old_i: int = y * layer.size.x + x
			var new_i: int = (y+delta.y) * area.size.x + x + delta.x
			for key in keys: result[key][new_i] = layer[key][old_i]
	return result


# 変形したIDを地図内に書き戻す。元のレイヤーや保護されているマスは変更しない。
static func place(ed, left: Dictionary, warped: Dictionary, background: bool) -> Dictionary:
	var stack = ed.layer_stack
	var bounds := Rect2i(0,0,ed.map.width,ed.map.height)
	var dest: Rect2i = stack.area(warped).intersection(bounds)
	var area: Rect2i = stack.area(left)
	if not background and dest.has_area(): area = area.merge(dest)
	if area.get_area() > 16777216: return {}
	var result := _expanded(stack,left,area)
	for y in range(dest.position.y,dest.end.y):
		for x in range(dest.position.x,dest.end.x):
			var cell := Vector2i(x,y)
			if ed.mask_enabled and ed.is_masked(cell): continue
			var src: int = stack.local_index(warped,cell)
			if warped.influence[src] < 0.5: continue
			var to: int = stack.local_index(result,cell)
			if to < 0: continue
			if warped.terrain[src] != "": result.terrain[to] = warped.terrain[src]
			for key in stack.Surfaces.KEYS:
				if warped[key].has(src): result[key][to] = warped[key][src]
	result.has_terrain = background or result.terrain.count("") < result.terrain.size()
	return result
