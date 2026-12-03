# 途中にキーを足すとき、従来の区間の速さを前後に引き継ぐ。
extends RefCounted


static func insert_key(keys: Array, seconds: float, value: Variant) -> void:
	var index := keys.size()
	for i in keys.size():
		if float(keys[i][0]) > seconds:
			index = i
			break
	var next := [seconds, value, "linear"]
	if index > 0 and index < keys.size():
		var previous: Array = keys[index - 1]
		var duration := float(keys[index][0]) - float(previous[0])
		_split_ease(previous, next, (seconds - float(previous[0])) / duration)
	keys.insert(index, next)


# 新しい姿勢を入れるときは、元のキーの補間設定をそのまま残す。
static func record_pose_key(keys: Array, seconds: float, value: float) -> void:
	var index := 0
	while index < keys.size() and float(keys[index][0]) < seconds:
		index += 1
	if index < keys.size() and float(keys[index][0]) == seconds:
		keys[index][1] = value
	else:
		keys.insert(index, [seconds, value, "linear"])


static func _split_ease(previous: Array, next: Array, time_ratio: float) -> void:
	if previous.size() < 3:
		return
	var kind := String(previous[2])
	if kind == "step":
		next[2] = "step"
		return
	var handles := _control_points(kind, previous)
	if handles.is_empty():
		return
	var a: Vector2 = handles[0]
	var b: Vector2 = handles[1]
	var t := _parameter_at(a.x, b.x, time_ratio)
	# 各制御点を隣どうしで補間し、指定位置で前半・後半に分ける。
	var p := Vector2.ZERO.lerp(a, t)
	var q := a.lerp(b, t)
	var r := b.lerp(Vector2.ONE, t)
	var left := p.lerp(q, t)
	var right := q.lerp(r, t)
	var cut := left.lerp(right, t)
	_set_curve(previous, p, left, Vector2.ZERO, cut)
	_set_curve(next, right, r, cut, Vector2.ONE)


static func _control_points(kind: String, key: Array) -> Array[Vector2]:
	match kind:
		"in": return [Vector2(1.0 / 3.0, 0), Vector2(2.0 / 3.0, 0)]
		"out": return [Vector2(1.0 / 3.0, 1), Vector2(2.0 / 3.0, 1)]
		"inout": return [Vector2(1.0 / 3.0, 0), Vector2(2.0 / 3.0, 1)]
		"curve":
			if key.size() > 3 and key[3] is Array and key[3].size() == 4:
				var values: Array = key[3]
				for entry in values:
					if not (entry is float or entry is int) or not is_finite(float(entry)):
						return []
				return [Vector2(values[0], values[1]).clamp(Vector2.ZERO, Vector2.ONE),
						Vector2(values[2], values[3]).clamp(Vector2.ZERO, Vector2.ONE)]
	return []


static func _parameter_at(x1: float, x2: float, time_ratio: float) -> float:
	var lo := 0.0
	var hi := 1.0
	for i in 24:
		var mid := (lo + hi) * 0.5
		if bezier_interpolate(0.0, x1, x2, 1.0, mid) < time_ratio:
			lo = mid
		else:
			hi = mid
	return (lo + hi) * 0.5


static func _set_curve(key: Array, a: Vector2, b: Vector2, start: Vector2, end: Vector2) -> void:
	var extent := (end - start).max(Vector2(1e-8, 1e-8))
	var p := ((a - start) / extent).clamp(Vector2.ZERO, Vector2.ONE)
	var q := ((b - start) / extent).clamp(Vector2.ZERO, Vector2.ONE)
	key.resize(4)
	key[2] = "curve"
	key[3] = [p.x, p.y, q.x, q.y]
