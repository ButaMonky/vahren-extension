# 一粒が生まれる位置を、発生元の形と粒の番号・種から求める。
# 使う座標は発生した時刻の中心を原点とする舞台のピクセル。
extends RefCounted

const KINDS := {"point": "点", "line": "線", "ellipse": "円・楕円", "rectangle": "四角"}
const MIN_SIDE := 1.0
const MAX_SIDE := 1920.0
const ANGLE_LIMIT := 180.0


static func settings(kind: String) -> Dictionary:
	return {"kind": kind, "width": 320.0, "height": 200.0, "rotation": 0.0, "fill": true}


static func valid(value: Variant) -> bool:
	if not value is Dictionary or value.get("kind", "") not in ["line", "ellipse", "rectangle"]:
		return false
	return _within(value.get("width"), MIN_SIDE, MAX_SIDE) and _within(value.get("height"), MIN_SIDE, MAX_SIDE) \
		and _within(value.get("rotation"), -ANGLE_LIMIT, ANGLE_LIMIT) and value.get("fill") is bool


static func _within(number: Variant, low: float, high: float) -> bool:
	return (number is int or number is float) and is_finite(float(number)) and number >= low and number <= high


# 単位線・単位円・単位四角を、設定された寸法と向きに合わせる。
static func basis(shape: Dictionary) -> Transform2D:
	var half := Vector2(float(shape.width), float(shape.height)) * 0.5
	return Transform2D(deg_to_rad(float(shape.rotation)), half, 0.0, Vector2.ZERO)


# 発生数や角度を決める既存の乱数列と独立して、位置だけを選ぶ。
static func offset(shape: Dictionary, axes: Transform2D, ordinal: int, seed: int) -> Vector2:
	var u := _fraction(ordinal, seed, 0x36f2a81d)
	match shape.kind:
		"line":
			return axes * Vector2(u * 2.0 - 1.0, 0.0)
		"ellipse":
			var radius := sqrt(_fraction(ordinal, seed, 0x6bc48e03)) if shape.fill else 1.0
			return axes * (Vector2.from_angle(u * TAU) * radius)
		"rectangle":
			if shape.fill:
				var v := _fraction(ordinal, seed, 0x6bc48e03)
				return axes * Vector2(u * 2.0 - 1.0, v * 2.0 - 1.0)
			return axes * _rectangle_edge(u, float(shape.width), float(shape.height))
	return Vector2.ZERO


# 幅と高さの割合に応じて、周囲を等距離でたどる。
static func _rectangle_edge(u: float, width: float, height: float) -> Vector2:
	var distance := u * 2.0 * (width + height)
	if distance < width:
		return Vector2(distance * 2.0 / width - 1.0, -1.0)
	distance -= width
	if distance < height:
		return Vector2(1.0, distance * 2.0 / height - 1.0)
	distance -= height
	if distance < width:
		return Vector2(1.0 - distance * 2.0 / width, 1.0)
	return Vector2(-1.0, 1.0 - (distance - width) * 2.0 / height)


static func _fraction(ordinal: int, seed: int, salt: int) -> float:
	var bits := (ordinal ^ (seed * 65537) ^ salt) & 0x7fffffff
	bits = (((bits >> 16) ^ bits) * 0x45d9f3b) & 0x7fffffff
	bits = (((bits >> 16) ^ bits) * 0x45d9f3b) & 0x7fffffff
	return float((bits >> 16) ^ bits) / 2147483648.0
