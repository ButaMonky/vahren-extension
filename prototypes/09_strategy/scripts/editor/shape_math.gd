# 「形を作る」道具の距離と高さを計算する。地図の変更や描画は行わない。
# 円・線分・始点からの向きを距離に換算し、同じカーブと混ぜ方を適用する。
extends RefCounted

const WHOLE_MAP := Rect2i(0, 0, -1, -1)  # 下見の範囲を指定しなければ地図全体を使う。


# 円の中心を 0、円周を 1 とする距離。
static func dist_revolve(c: Vector2i, center: Vector2i, radius: int) -> float:
	return Vector2(c - center).length() / maxi(1, radius)


# 線分の両端では点まで、線分の途中では垂線の長さを使う。
static func dist_sweep(c: Vector2i, a: Vector2i, b: Vector2i, radius: int) -> float:
	var delta := b - a
	var offset := c - a
	var projection := offset.x * delta.x + offset.y * delta.y
	if projection <= 0:
		return dist_revolve(c, a, radius)
	var length_sq := delta.x * delta.x + delta.y * delta.y
	if projection >= length_sq:
		return dist_revolve(c, b, radius)
	var cross := offset.x * delta.y - offset.y * delta.x
	return absf(float(cross)) / (sqrt(float(length_sq)) * maxi(1, radius))


# 始点を 0、終点を 1 とする射影。手前・先の判定のため、範囲外の値も返す。
static func dist_edge(c: Vector2i, a: Vector2i, b: Vector2i) -> float:
	var delta := b - a
	if delta == Vector2i.ZERO:
		return 0.0
	var offset := c - a
	return float(offset.x * delta.x + offset.y * delta.y) / (delta.x * delta.x + delta.y * delta.y)


# 指定の混ぜ方で元の高さと目標の高さを合わせる。
static func blend(mode: String, cur: int, target: float, amount: float) -> float:
	match mode:
		"add": return cur + amount
		"max": return maxf(cur, target)
		"min": return minf(cur, target)
		_: return target


# 対象マスだけの新しい高さを返す。元の地図はそのままなので、下見にも使える。
static func compute(map, kind: String, a: Vector2i, b: Vector2i, radius: int, base_h: int, height: int, curve, mode: String, visible_bounds: Rect2i = WHOLE_MAP, mirror: Callable = Callable()) -> Dictionary:
	var result := {}
	var amounts := {}
	radius = maxi(1, radius)
	var bounds := Rect2i(0, 0, map.width, map.height)
	if visible_bounds != WHOLE_MAP and not mirror.is_valid():
		bounds = bounds.intersection(visible_bounds)
	var delta := b - a
	var half_width := 0.0
	match kind:
		"revolve":
			bounds = bounds.intersection(Rect2i(a, Vector2i.ONE).grow(radius))
		"sweep":
			var span := Rect2i(a.min(b), delta.abs() + Vector2i.ONE)
			bounds = bounds.intersection(span.grow(radius))
			if delta.y != 0:
				# 斜めに長い線では、各行で直線から半径以内に届く横幅だけを走査する。
				half_width = radius * sqrt(float(delta.x * delta.x + delta.y * delta.y)) / absi(delta.y)
		"edge":
			pass
		_:
			return result
	for y in range(bounds.position.y, bounds.end.y):
		var first_x := bounds.position.x
		var end_x := bounds.end.x
		if kind == "sweep" and delta.y != 0:
			var line_x := a.x + float(y - a.y) * delta.x / delta.y
			first_x = maxi(first_x, floori(line_x - half_width))
			end_x = mini(end_x, ceili(line_x + half_width) + 1)
		for x in range(first_x, end_x):
			var c := Vector2i(x, y)
			var d: float
			match kind:
				"revolve": d = dist_revolve(c, a, radius)
				"sweep": d = dist_sweep(c, a, b, radius)
				"edge":
					d = dist_edge(c, a, b)
					if d < 0:
						continue
					d = minf(d, 1.0)
			if d > 1.0:
				continue
			var amount: float = height * curve.sample(d)
			if mirror.is_valid():
				amounts[c] = amount
				continue
			var h := blend(mode, map.h_at(c), base_h + amount, amount)
			result[c] = clampi(roundi(h), 0, 255)
	if mirror.is_valid():
		# 同じカーブでも、足す・高い方・低い方は映した先の元の高さと混ぜる。
		var sources: Dictionary = mirror.call(amounts.keys())
		for dest: Vector2i in sources:
			if visible_bounds != WHOLE_MAP and not visible_bounds.has_point(dest): continue
			var amount: float = amounts[sources[dest]]
			result[dest] = clampi(roundi(blend(mode, map.h_at(dest), base_h + amount, amount)), 0, 255)
	return result
