# 選択量が半分以上の領域の境界に動く点線を描き、部分選択はマスに薄く色を重ねる。
# 境界の座標は選択が変わったときだけ再計算し、画面への投影は表示方式に合わせる。
extends RefCounted

const CORNERS := [Vector2i.ZERO, Vector2i.RIGHT, Vector2i.ONE, Vector2i.DOWN]
const NEIGHBORS := [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]
var _source: EditorSelectionMask
var _revision := -1
var _edges: Array[Vector2i] = []
var _partial: Array[Vector2i] = []


# 0.5以上の面の外側にある辺と、薄く塗るマスを記録する。
func _rebuild(mask: EditorSelectionMask) -> void:
	_source = mask
	_revision = mask.revision
	_edges.clear()
	_partial.clear()
	var area := mask.bounds()
	for y in range(area.position.y, area.end.y):
		for x in range(area.position.x, area.end.x):
			var cell := Vector2i(x, y)
			var weight := mask.value(cell)
			if weight > 0.0 and weight < 1.0: _partial.append(cell)
			if weight < 0.5: continue
			for side in 4:
				if mask.value(cell + NEIGHBORS[side]) < 0.5:
					_edges.append(cell + CORNERS[side])
					_edges.append(cell + CORNERS[(side + 1) % 4])


# 真上と斜めで同じ地図の辺を示す。白と黒の切れ目を時間で送る。
func draw(node: Node2D, ed, mask: EditorSelectionMask) -> void:
	if mask == null or not mask.active: return
	if mask != _source or mask.revision != _revision: _rebuild(mask)
	for cell in _partial:
		var corners := PackedVector2Array()
		for offset: Vector2i in CORNERS:
			corners.append(ed._g(cell.x + offset.x, cell.y + offset.y))
		var tint := Color(0.4, 0.75, 1.0, 0.30 * mask.value(cell))
		for j in [1, 2]:
			if absf((corners[j] - corners[0]).cross(corners[j + 1] - corners[0])) > 0.001:
				node.draw_colored_polygon(PackedVector2Array([corners[0], corners[j], corners[j + 1]]), tint)
	var dark := PackedVector2Array()
	var light := PackedVector2Array()
	var zoom: float = ed.camera.zoom.x
	var dash := 4.0 / zoom
	var phase := fmod(Time.get_ticks_msec() * 0.016, 8.0) / zoom
	for i in range(0, _edges.size(), 2):
		var start: Vector2 = ed._g(_edges[i].x, _edges[i].y)
		var end: Vector2 = ed._g(_edges[i + 1].x, _edges[i + 1].y)
		dark.append(start)
		dark.append(end)
		var length := start.distance_to(end)
		if length <= 0.0: continue
		var direction := start.direction_to(end)
		var at := -phase
		while at < length:
			if at + dash > 0.0:
				light.append(start + direction * maxf(at, 0.0))
				light.append(start + direction * minf(at + dash, length))
			at += dash * 2.0
	if not dark.is_empty(): node.draw_multiline(dark, Color.BLACK, 1.5 / zoom)
	if not light.is_empty(): node.draw_multiline(light, Color.WHITE, 1.5 / zoom)
