# 覆い・崖の面を、それぞれのレイヤーの左上を基準にして写す。
# 各辞書には塗ったマスだけを持ち、小さな更新では指定の四角だけを調べる。
extends RefCounted

const KEYS := ["cover","side"]

# 地図上の四角にある番号を、元の面の座標で返す。
static func _indices(values: Dictionary, bounds: Rect2i, rect: Rect2i) -> Array:
	var overlap := bounds.intersection(rect)
	if not overlap.has_area() or values.is_empty(): return []
	var local := Rect2i(overlap.position-bounds.position,overlap.size)
	if local.size == bounds.size: return values.keys()
	var indices := []
	if values.size() < local.get_area():
		for i: int in values:
			if local.has_point(Vector2i(i%bounds.size.x,i/bounds.size.x)): indices.append(i)
	else:
		for y in range(local.position.y,local.end.y):
			for x in range(local.position.x,local.end.x):
				var i := y*bounds.size.x+x
				if values.has(i): indices.append(i)
	return indices

# 共通する領域で、塗ってあるマスだけを上書きする。
static func overlay(target: Dictionary, bounds: Rect2i, source: Dictionary, frame: Rect2i, rect: Rect2i) -> void:
	var delta := frame.position-bounds.position
	for i: int in _indices(source,frame,rect.intersection(bounds)):
		var cell := Vector2i(i%frame.size.x,i/frame.size.x)+delta
		target[cell.y*bounds.size.x+cell.x] = source[i]

# 指定範囲の下地を空にしてから、表示対象のレイヤーを順に重ねる。
static func compose(target: Dictionary, bounds: Rect2i, layers: Array, rect: Rect2i, key: String) -> void:
	for i: int in _indices(target,bounds,rect): target.erase(i)
	for layer: Dictionary in layers:
		if layer.opacity < 0.5: continue
		overlay(target,bounds,layer[key],Rect2i(layer.offset,layer.size),rect)
