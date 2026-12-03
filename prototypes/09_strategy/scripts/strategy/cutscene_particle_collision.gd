# 演出の粒子だけを対象に、等加速度の軌道と線分が触れる時刻を計算する。
# 発生から指定時刻までの接触を順に処理し、再生中の状態や戦闘の乱数には頼らない。
extends RefCounted

const MAX_COLLIDERS := 8
const MIN_POINT := Vector2(-1920, -1080)
const MAX_POINT := Vector2(3840, 2160)
const MAX_CONTACTS := 16
const TIME_EPSILON := 0.0000001
const TIE_EPSILON := 0.00001
const DISTANCE_EPSILON := 0.001


# JSONの形と座標の範囲を確かめ、幅や長さがない壁を拒む。
static func valid(value: Variant) -> bool:
	if not value is Array or value.size() > MAX_COLLIDERS:
		return false
	for collider: Variant in value:
		if not collider is Dictionary or collider.get("shape") not in ["segment", "rect"] \
				or collider.get("response") not in ["bounce", "stop", "remove"]:
			return false
		var a: Variant = collider.get("a")
		var b: Variant = collider.get("b")
		if not _valid_point(a) or not _valid_point(b) or not _number_between(collider.get("restitution"), 0.0, 1.0):
			return false
		var start := Vector2(float(a[0]), float(a[1]))
		var end := Vector2(float(b[0]), float(b[1]))
		var span := end - start
		if span.length_squared() == 0.0 or (collider.shape == "rect"
				and (Vector2(span.x, 0.0).length_squared() == 0.0 or Vector2(0.0, span.y).length_squared() == 0.0)):
			return false
	return true


# 地面の座標は演出サイズに合わせ、数値の文字列や真偽値は使わない。
static func _valid_point(value: Variant) -> bool:
	return value is Array and value.size() == 2 \
		and _number_between(value[0], MIN_POINT.x, MAX_POINT.x) \
		and _number_between(value[1], MIN_POINT.y, MAX_POINT.y)


# JSONの整数・小数だけを受け付ける。
static func _number_between(value: Variant, minimum: float, maximum: float) -> bool:
	return (value is float or value is int) and is_finite(float(value)) and value >= minimum and value <= maximum


# 四角は左上から上・右・下・左の順に分け、指定した壁の順番を保つ。
static func prepare(value: Array) -> Array:
	var segments: Array[Dictionary] = []
	if not valid(value):
		return segments
	for collider: Dictionary in value:
		var a := Vector2(float(collider.a[0]), float(collider.a[1]))
		var b := Vector2(float(collider.b[0]), float(collider.b[1]))
		if collider.shape == "segment":
			segments.append(_segment(a, b, collider))
			continue
		var top_left := a.min(b)
		var bottom_right := a.max(b)
		var top_right := Vector2(bottom_right.x, top_left.y)
		var bottom_left := Vector2(top_left.x, bottom_right.y)
		segments.append(_segment(top_left, top_right, collider))
		segments.append(_segment(top_right, bottom_right, collider))
		segments.append(_segment(bottom_right, bottom_left, collider))
		segments.append(_segment(bottom_left, top_left, collider))
	return segments


# 線の向きと長さは粒子ごとに計算し直さない。
static func _segment(a: Vector2, b: Vector2, collider: Dictionary) -> Dictionary:
	var difference := b - a
	var length := difference.length()
	var tangent := difference / length
	return {"start": a, "tangent": tangent, "normal": tangent.orthogonal(), "length": length,
		"edge_x": b.x - a.x, "edge_y": b.y - a.y,
		"response": String(collider.response), "restitution": float(collider.restitution)}


# 消えた粒子は null、残る粒子は指定時刻の演出座標を返す。
static func position(origin: Vector2, velocity: Vector2, acceleration: Vector2, age: float, segments: Array) -> Variant:
	var remaining := maxf(0.0, age)
	if remaining == 0.0:
		return origin
	if segments.is_empty():
		return _evaluate(origin, velocity, acceleration, remaining)
	var point := origin
	var movement := velocity
	var previous_faces: Array[Dictionary] = []
	for _contact in MAX_CONTACTS:
		var earliest := INF
		var contacts: Array[Dictionary] = []
		for segment: Dictionary in segments:
			var time := _intersection(point, movement, acceleration, remaining, segment, segment in previous_faces)
			if time < earliest - TIE_EPSILON:
				earliest = time
				contacts.clear()
				contacts.append(segment)
			elif is_finite(time) and absf(time - earliest) <= TIE_EPSILON:
				earliest = minf(earliest, time)
				contacts.append(segment)
		if contacts.is_empty():
			return _evaluate(point, movement, acceleration, remaining)

		# 同時に異なる反応へ触れたときは、先に登録した壁の反応を使う。
		var first: Dictionary = contacts[0]
		var at := _evaluate(point, movement, acceleration, earliest)
		var along: float = (at - first.start).dot(first.tangent)
		point = first.start + first.tangent * clampf(along, 0.0, float(first.length))
		match first.response:
			"remove": return null
			"stop": return point

		var incoming := movement + acceleration * earliest
		movement = _reflect(incoming, contacts)
		remaining = maxf(0.0, remaining - earliest)
		if remaining <= TIME_EPSILON or _settled(incoming, movement, acceleration, contacts):
			return point
		previous_faces = contacts
	# 短い反射の繰り返しに上限を設け、最後の接触点に留める。
	return point


# 指定時刻までに線分へ着く最初の解を、等加速度の式から選ぶ。
static func _intersection(point: Vector2, velocity: Vector2, acceleration: Vector2, remaining: float,
		segment: Dictionary, previous_contact: bool) -> float:
	var start: Vector2 = segment.start
	var edge_x: float = segment.edge_x
	var edge_y: float = segment.edge_y
	# 直前に触れた線の丸め誤差を除き、次に戻ってくる正の時刻だけを探す。
	# 座標ごとに倍精度で外積を取り、斜めの線への接触を丸め誤差で取りこぼさない。
	var constant := 0.0 if previous_contact else (point.x - start.x) * edge_y - (point.y - start.y) * edge_x
	var linear := velocity.x * edge_y - velocity.y * edge_x
	var quadratic := 0.5 * (acceleration.x * edge_y - acceleration.y * edge_x)
	if quadratic == 0.0:
		return INF if linear == 0.0 else _inside(-constant / linear, point, velocity, acceleration, remaining, segment)
	var product := 4.0 * quadratic * constant
	var discriminant := linear * linear - product
	if discriminant < 0.0:
		return INF
	var root := sqrt(discriminant)
	# 差が小さい解にも桁落ちが起きにくい形で二つの時刻を求める。
	var numerator := -0.5 * (linear + (root if linear >= 0.0 else -root))
	if numerator == 0.0:
		return INF
	var first := numerator / quadratic
	var second := constant / numerator
	var sooner := _inside(minf(first, second), point, velocity, acceleration, remaining, segment)
	return sooner if is_finite(sooner) else _inside(maxf(first, second), point, velocity, acceleration, remaining, segment)


# 線を無限に延長した位置への接触と、発生点での接触を除く。
static func _inside(time: float, point: Vector2, velocity: Vector2, acceleration: Vector2, remaining: float,
		segment: Dictionary) -> float:
	if time <= TIME_EPSILON or time > remaining + TIME_EPSILON:
		return INF
	var at := _evaluate(point, velocity, acceleration, time)
	var along: float = (at - segment.start).dot(segment.tangent)
	return minf(time, remaining) if along >= -DISTANCE_EPSILON and along <= float(segment.length) + DISTANCE_EPSILON else INF


# 角へ同時に着いた場合は、重ならない法線を壁の順に一つずつ使う。
static func _reflect(incoming: Vector2, contacts: Array[Dictionary]) -> Vector2:
	var movement := incoming
	var normals: Array[Vector2] = []
	for segment: Dictionary in contacts:
		if segment.response != "bounce":
			continue
		var normal: Vector2 = segment.normal
		var already_used := false
		for used: Vector2 in normals:
			if absf(used.cross(normal)) <= 0.000001:
				already_used = true
				break
		if already_used:
			continue
		movement -= (1.0 + float(segment.restitution)) * movement.dot(normal) * normal
		normals.append(normal)
	return movement


# 床へ押し付けられ、次の反射までの時間が計算精度より小さければ接触点に留める。
static func _settled(incoming: Vector2, movement: Vector2, acceleration: Vector2, contacts: Array[Dictionary]) -> bool:
	for segment: Dictionary in contacts:
		if segment.response != "bounce":
			continue
		var normal: Vector2 = segment.normal
		var push := acceleration.dot(normal)
		if incoming.dot(normal) * push > 0.0 \
				and 2.0 * absf(movement.dot(normal)) <= absf(push) * TIME_EPSILON:
			return true
	return false


# 経過時間から、壁がない区間の粒子の位置を求める。
static func _evaluate(point: Vector2, velocity: Vector2, acceleration: Vector2, age: float) -> Vector2:
	return point + velocity * age + acceleration * (0.5 * age * age)
