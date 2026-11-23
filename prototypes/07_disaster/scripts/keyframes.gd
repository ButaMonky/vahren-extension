# 台本の「キーフレーム」（時間の点と値）をつないで、好きな時間の値を求める道具。
#   keys = [[秒, 値, つなぎ方], [秒, 値, つなぎ方], ...]   値は数か "#rrggbb"（色）
#   つなぎ方はその点から次の点までの変わり方：
#     linear（一定の速さ）/ in（ゆっくり始まる）/ out（ゆっくり終わる）/ inout（両方ゆっくり）/ step（次の点で急に変わる）
# 計算（同じ種なら同じ結果）でも使うので、乱数や時刻は使わない
extends RefCounted


static func ease_t(kind: String, t: float) -> float:
	t = clampf(t, 0.0, 1.0)
	match kind:
		"in":
			return t * t * t
		"out":
			var u := 1.0 - t
			return 1.0 - u * u * u
		"inout":
			return t * t * (3.0 - 2.0 * t)
		"step":
			return 0.0 if t < 1.0 else 1.0
		_:
			return t


static func _value(v: Variant) -> Variant:
	if typeof(v) == TYPE_STRING:
		return Color(String(v))
	return float(v)


static func sample(keys: Array, t: float) -> Variant:
	if keys.is_empty():
		return 0.0
	if t <= float(keys[0][0]):
		return _value(keys[0][1])
	for i in range(keys.size() - 1):
		var a: Array = keys[i]
		var b: Array = keys[i + 1]
		if t < float(b[0]):
			var span := maxf(0.0001, float(b[0]) - float(a[0]))
			var k := ease_t(String(a[2]) if a.size() > 2 else "linear", (t - float(a[0])) / span)
			var va: Variant = _value(a[1])
			var vb: Variant = _value(b[1])
			if va is Color:
				return (va as Color).lerp(vb, k)
			return lerpf(va, vb, k)
	return _value(keys[keys.size() - 1][1])
