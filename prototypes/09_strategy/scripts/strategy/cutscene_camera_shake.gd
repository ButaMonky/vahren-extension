# カメラ揺れの変位を一つの時刻だけから求める。
# 舞台のピクセルで返すので、カメラの拡大率や戦闘の乱数に依存しない。
extends RefCounted

const FIELDS := {
	"strength": ["揺れの強さ（px）", 0.0, 160.0, 1.0],
	"frequency": ["揺れる速さ（Hz）", 0.1, 24.0, 0.1],
	"decay": ["減衰（%）", 0.0, 100.0, 1.0],
}
const DEFAULTS := {"strength": 24.0, "frequency": 8.0, "decay": 60.0}
const EDGE_SECONDS := 0.075


static func valid(settings: Variant) -> bool:
	if not settings is Dictionary:
		return false
	for field: Variant in settings:
		if not FIELDS.has(field):
			return false
		var value: Variant = settings[field]
		var limits: Array = FIELDS[field]
		if not (value is float or value is int) or not is_finite(float(value)) or value < limits[1] or value > limits[2]:
			return false
	return true


# 二軸を別の周期で揺らし、帯の前後で滑らかに元の位置に戻す。
static func offset(settings: Dictionary, elapsed: float, span: float, group: String) -> Vector2:
	var strength := float(settings.get("strength", DEFAULTS.strength))
	if strength <= 0.0 or elapsed <= 0.0 or elapsed >= span:
		return Vector2.ZERO
	var frequency := float(settings.get("frequency", DEFAULTS.frequency))
	var attenuation := 1.0 - float(settings.get("decay", DEFAULTS.decay)) * 0.01 * elapsed / span
	var edge := minf(EDGE_SECONDS, span * 0.5)
	var envelope := smoothstep(0.0, edge, minf(elapsed, span - elapsed))
	var seed_value := group.hash()
	var phase_x := float(seed_value & 0xffff) / 65536.0 * TAU
	var phase_y := float((seed_value >> 16) & 0xffff) / 65536.0 * TAU
	var y_frequency := frequency * 0.73
	var angle_x := fposmod(elapsed, 1.0 / frequency) * frequency * TAU
	var angle_y := fposmod(elapsed, 1.0 / y_frequency) * y_frequency * TAU
	return Vector2(sin(angle_x + phase_x), sin(angle_y + phase_y)) * (strength * envelope * attenuation * sqrt(0.5))
