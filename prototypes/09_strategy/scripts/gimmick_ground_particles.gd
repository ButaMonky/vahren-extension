# 土煙と土砂の表示を、再生履歴に頼らず台本内の時刻から求める。
# 戦場と編集の真上・斜めは、同じ地上座標と画面上の軌跡を使う。
extends RefCounted

const Keyframes := preload("keyframes.gd")
const SETTINGS := {
	"dust": {"amount": 420, "life": 2.6, "direction": -68.2, "spread": 60.0,
		"speed": Vector2(8.0, 30.0), "gravity": Vector2(6.0, -6.0)},
	"debris": {"amount": 260, "life": 1.1, "direction": -31.0, "spread": 35.0,
		"speed": Vector2(50.0, 140.0), "gravity": Vector2(0.0, 380.0)},
}


# 粒が生まれたときの計算を、同時に描く最大数の範囲だけ再利用する。
class PreparedTrack:
	var preset: String
	var config: Dictionary
	var start: float
	var span: float
	var life: float
	var density: float
	var bounds: Rect2i
	var keys: Variant
	var seed: int
	var ordinals := PackedInt64Array()
	var births: Array[Dictionary] = []


# 既存の雨や、読み込める手書きの別プリセットはこの計算の対象外。
static func supports(preset: String) -> bool:
	return SETTINGS.has(preset)


static func prepare(track: Dictionary, map_size: Vector2i, seed: int) -> PreparedTrack:
	var preset := String(track.get("preset", ""))
	if not supports(preset):
		return null
	var state := PreparedTrack.new()
	state.preset = preset
	state.config = SETTINGS[preset]
	state.start = float(track.get("t0", 0.0))
	state.span = snappedf(float(track.get("t1", 0.0)) - state.start, 0.000001)
	state.life = state.config.life
	state.density = float(state.config.amount) / state.life
	state.bounds = _area(track.get("area", []), map_size)
	state.keys = track.get("rate")
	state.seed = seed
	var capacity: int = int(state.config.amount) + 2
	state.ordinals.resize(capacity)
	state.ordinals.fill(-1)
	state.births.resize(capacity)
	return state


# 一度だけの時刻評価にも、通常の表示と同じ計算を使う。
static func sample(track: Dictionary, local_time: float, map_size: Vector2i, seed: int) -> Array[Dictionary]:
	return sample_prepared(prepare(track, map_size, seed), local_time)


# 残っている寿命の範囲だけを調べる。発生量のキーは各粒の誕生時に読む。
static func sample_prepared(state: PreparedTrack, local_time: float) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if state == null or not state.bounds.has_area() or (state.keys is Array and state.keys.is_empty()):
		return result
	# 描画フレームの足し算で境界時刻が僅かにずれても、同じ誕生と消滅を扱う。
	var since := snappedf(local_time - state.start, 0.000001)
	if not is_finite(since) or not is_finite(state.span) or since < 0.0 or state.span <= 0.0 or since >= state.span + state.life:
		return result
	var first := maxi(0, floori((since - state.life) * state.density + 0.0000001) + 1)
	var last := mini(floori(since * state.density + 0.0000001), ceili(state.span * state.density - 0.0000001) - 1)
	var capacity := state.births.size()
	for i: int in range(first, last + 1):
		var slot := i % capacity
		if state.ordinals[slot] != i:
			state.ordinals[slot] = i
			state.births[slot] = _birth(state, i)
		var birth: Dictionary = state.births[slot]
		if not birth.is_empty():
			result.append(_pose(state, birth, maxf(since - float(i) / state.density, 0.0)))
	return result


# 範囲の両端を含み、地図の外からは発生しない。
static func _area(value: Variant, map_size: Vector2i) -> Rect2i:
	if not value is Array or value.size() != 2:
		return Rect2i()
	if not value[0] is Array or value[0].size() != 2 or not value[1] is Array or value[1].size() != 2:
		return Rect2i()
	var first := Vector2i(int(value[0][0]), int(value[0][1]))
	var last := Vector2i(int(value[1][0]), int(value[1][1]))
	if last.x < first.x or last.y < first.y:
		return Rect2i()
	return Rect2i(first, last - first + Vector2i.ONE).intersection(Rect2i(Vector2i.ZERO, map_size))


# 誕生時にだけ、発生の可否、足元、初速と見た目の個体差を計算する。
static func _birth(state: PreparedTrack, ordinal: int) -> Dictionary:
	if state.keys is Array:
		var strength := clampf(float(Keyframes.sample(state.keys, state.start + float(ordinal) / state.density)), 0.0, 1.0)
		if strength <= 0.0 or (strength < 1.0 and _scatter(ordinal, state.seed, 0) >= strength):
			return {}
	var bounds := state.bounds
	var cells := bounds.get_area()
	var position := mini(floori(_scatter(ordinal, state.seed, 1) * cells), cells - 1)
	var cell := bounds.position + Vector2i(position % bounds.size.x, floori(float(position) / bounds.size.x))
	var config := state.config
	var heading := deg_to_rad(float(config.direction) + lerpf(-config.spread, config.spread, _scatter(ordinal, state.seed, 2)))
	var speed := lerpf(config.speed.x, config.speed.y, _scatter(ordinal, state.seed, 3))
	var dust := state.preset == "dust"
	var size := lerpf(0.6, 1.4 if dust else 1.5, _scatter(ordinal, state.seed, 4))
	var angle := _scatter(ordinal, state.seed, 5)
	return {"cell": Vector2(cell) + Vector2(0.5, 0.5), "direction": Vector2.from_angle(heading),
		"speed": speed, "size": size, "angle": lerpf(-PI, PI, angle) if dust else deg_to_rad(lerpf(-400.0, 400.0, angle)),
		"damping": lerpf(4.0, 8.0, _scatter(ordinal, state.seed, 6)) if dust else 0.0}


# 元のプリセットの速度、重力、色、寿命に沿って、誕生からの軌跡を評価する。
static func _pose(state: PreparedTrack, birth: Dictionary, age: float) -> Dictionary:
	var phase := clampf(age / state.life, 0.0, 1.0)
	var speed: float = birth.speed
	var distance := speed * age
	var size: float = birth.size
	var rotation: float = birth.angle
	var color: Color
	if state.preset == "dust":
		var damping: float = birth.damping
		var moving := minf(age, speed / damping)
		distance = speed * moving - 0.5 * damping * moving * moving
		size *= lerpf(0.4, 2.2, phase)
		color = Color(0.58, 0.49, 0.38).lerp(Color(0.5, 0.46, 0.42), phase)
		color.a = 0.55 * minf(phase / 0.12, (1.0 - phase) / 0.88)
	else:
		rotation *= age
		color = Color(0.42, 0.32, 0.22).lerp(Color(0.36, 0.28, 0.2), minf(phase / 0.8, 1.0))
		color.a = 1.0 - clampf((phase - 0.8) / 0.2, 0.0, 1.0)
	var offset: Vector2 = birth.direction * distance + state.config.gravity * (0.5 * age * age)
	return {"preset": state.preset, "cell": birth.cell, "age": age, "offset": offset, "scale": size,
		"rotation": rotation, "color": color}


# 同じ帯の同じ発生番号から値を取り、戦闘やエディターの乱数を進めない。
static func _scatter(ordinal: int, seed: int, lane: int) -> float:
	var bits := (ordinal + (seed & 0x7fffffff) * 65537 + lane * 104729) & 0x7fffffff
	bits = (((bits >> 16) ^ bits) * 0x45d9f3b) & 0x7fffffff
	bits = (((bits >> 16) ^ bits) * 0x45d9f3b) & 0x7fffffff
	return float((bits >> 16) ^ bits) / 2147483648.0
