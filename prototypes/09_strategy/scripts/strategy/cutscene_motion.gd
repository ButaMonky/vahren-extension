# 演出専用のキーフレーム評価。戦闘と地図の既存補間には手を加えない。
extends RefCounted

const Keys := preload("res://scripts/keyframes.gd")
const Clock := preload("cutscene_clock.gd")
const METHODS := ["linear", "in", "out", "inout", "curve", "step", "spline", "ignore_mid",
	"linear_rot", "spline_curve", "spline_rot", "rotate", "rate", "random", "repeat"]
const ENDLESS := ["rate", "random", "repeat"]
# 第4要素に設定を持つ方法。
const WITH_SETTINGS := ["curve", "spline_curve", "rotate", "rate", "random", "repeat"]
# 時間制御（進み具合の曲線 [x1, y1, x2, y2]）を使える方法。切り替えても制御点を引き継ぐ。
const TIMED := ["curve", "spline_curve", "rotate"]
const DEFAULT_HANDLES := [0.25, 0.25, 0.75, 0.75]
# 「回転」の初期の角度（度）。正の値で画面上の時計回り。
const ROTATE_DEGREES := 360.0
# 3つでひと組になる回転の項目。「直線移動(回転)」「補間移動(回転)」はこの組でだけ働く。
const ROTATION_GROUPS := [["rot_x", "rot_y", "rot_z"]]
# 3軸の角度を1つの「向き」にまとめる順番。【未確認】AviUtl2 の順番は実機で未確認。
# 演出の3D板（cutscene_3d.gd）は角度の符号を反転して YXZ の順で回すので、
# その逆の ZXY にしておくと画面上の回り方が最短になる。確定したらこの1行だけ直す。
const ROTATION_ORDER := EULER_ORDER_ZXY
# 「補間移動(時間制御)」で、中間点を時間制御の進み具合のどこに置くか。
#   "even"＝等間隔（中間点の時間を使わない） / "time"＝元の中間点の時間の比率
# 【未確認】リンクしていないときの AviUtl2 の扱いは実機で未確認。説明書の「中間点の時間は無視」に合わせて等間隔にした。
const SPLINE_CURVE_MIDPOINTS := "even"
const FRAMES_PER_SECOND := 60.0


# lanes と channel を渡すと、組で動く方法（回転など）が同じ帯の他の項目も読める。
static func sample(keys: Array, time: float, track_id: String = "", lanes: Dictionary = {}, channel: String = "") -> Variant:
	if keys.is_empty() or time <= float(keys[0][0]):
		return Keys.sample(keys, time)
	for index in keys.size() - 1:
		if time < float(keys[index + 1][0]):
			return _segment(keys, index, time, track_id, lanes, channel)
	var last: Array = keys.back()
	var method: String = last[2] if last.size() >= 3 else "linear"
	if method in ENDLESS:
		return _numeric_motion(method, last, [], time, keys.size() - 1, track_id)
	return Keys.sample(keys, time)


static func _segment(keys: Array, index: int, time: float, track_id: String, lanes: Dictionary, channel: String) -> Variant:
	var first: Array = keys[index]
	var last: Array = keys[index + 1]
	var method: String = first[2] if first.size() >= 3 else "linear"
	if method in ENDLESS:
		return _numeric_motion(method, first, last, time, index, track_id)
	var numeric := not first[1] is String
	if method in ["ignore_mid", "spline_curve", "rotate"]:
		var run := _run(keys, index)
		var start: Array = keys[run.x]
		var finish: Array = keys[run.y]
		if method == "spline_curve":
			return _spline_curve(keys, run, time)
		if method == "rotate" and numeric:
			return _rotate(start, finish, time, lanes, channel)
		return Keys.sample([[start[0], start[1]], [finish[0], finish[1]]], time)
	if method in ["linear_rot", "spline_rot"] and numeric:
		var group := _rotation_group(keys, index, lanes, channel)
		if not group.is_empty():
			return _rotation(group, keys, index, time, channel)
	if method in ["spline", "spline_rot"] and numeric:
		return _catmull_rom(keys, index, _span_position(first, last, time))
	if method == "linear_rot":
		return Keys.sample([[first[0], first[1]], [last[0], last[1]]], time)
	return Keys.sample([first, last], time)


# 同じ方法が続く中間点をひとまとまりとみなし、その最初と最後の番号を返す。
static func _run(keys: Array, index: int) -> Vector2i:
	var method := _method(keys[index])
	var start := index
	var finish := index + 1
	while start > 0 and _method(keys[start - 1]) == method:
		start -= 1
	while finish < keys.size() - 1 and _method(keys[finish]) == method:
		finish += 1
	return Vector2i(start, finish)


static func _span_position(first: Array, last: Array, time: float) -> float:
	return clampf((time - float(first[0])) / maxf(0.0001, float(last[0]) - float(first[0])), 0.0, 1.0)


# 補間移動の曲線（Catmull-Rom）。前後の点がなければ端の点を重ねる。
static func _catmull_rom(keys: Array, index: int, u: float) -> float:
	var p0 := float(keys[maxi(index - 1, 0)][1])
	var p1 := float(keys[index][1])
	var p2 := float(keys[index + 1][1])
	var p3 := float(keys[mini(index + 2, keys.size() - 1)][1])
	return 0.5 * ((2.0 * p1) + (-p0 + p2) * u
		+ (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * u * u
		+ (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * u * u * u)


# 時間制御：時間の割合を、制御点の曲線で「進み具合」に変える。曲線が無ければそのまま。
static func _timed(u: float, handles: Variant) -> float:
	return Keys.ease_t("curve", u, handles) if handles is Array else u


# 時間制御が使える方法の制御点を読む（無ければ空）。
static func timing(key: Array) -> Array:
	if key.size() < 4 or _method(key) not in TIMED:
		return []
	var stored: Variant = key[3]
	if stored is Dictionary:
		stored = stored.get("handles")
	return stored.duplicate() if stored is Array and stored.size() == 4 else []


# 補間移動(時間制御)：まとまり全体を時間制御の曲線で進め、補間移動と同じ曲線の上を通る。
# 時間制御の曲線はまとまりの最初の点のものを使う。
static func _spline_curve(keys: Array, run: Vector2i, time: float) -> Variant:
	var start: Array = keys[run.x]
	var finish: Array = keys[run.y]
	var progress := _timed(_span_position(start, finish, time), start[3] if start.size() >= 4 else null)
	var index := run.x
	var u := progress
	if SPLINE_CURVE_MIDPOINTS == "even":
		var place := progress * float(run.y - run.x)
		index = mini(run.x + floori(place), run.y - 1)
		u = place - float(index - run.x)
	else:
		var at := lerpf(float(start[0]), float(finish[0]), progress)
		while index < run.y - 1 and at >= float(keys[index + 1][0]):
			index += 1
		u = _span_position(keys[index], keys[index + 1], at)
	if keys[index][1] is String:
		return Keys.sample([[0.0, keys[index][1]], [1.0, keys[index + 1][1]]], u)
	return _catmull_rom(keys, index, u)


# 回転：終了点を中心に、開始点から円を描く。角度は上向きを0°、正の値で画面上の時計回り。
# X と Y は同じ帯のもう片方の値を使う。もう片方が回転でなければ、その座標は動かないものとみなす。
# 【未確認】X・Y 以外（Z など）に付けたときの扱い。ここでは開始点の値のまま動かさない。
static func _rotate(start: Array, finish: Array, time: float, lanes: Dictionary, channel: String) -> float:
	if channel not in ["x", "y"]:
		return float(start[1])
	var settings: Dictionary = start[3] if start.size() >= 4 and start[3] is Dictionary else {}
	var progress := _timed(_span_position(start, finish, time), settings.get("handles"))
	var other := Vector2.ZERO
	var partner: Variant = lanes.get("y" if channel == "x" else "x")
	if partner is Array:
		var from := _key_at(partner, float(start[0]))
		var to := _key_at(partner, float(finish[0]))
		if from >= 0 and to >= 0 and _method(partner[from]) == "rotate" and not partner[from][1] is String:
			other = Vector2(float(partner[from][1]), float(partner[to][1]))
	var begin := Vector2(float(start[1]), other.x)
	var center := Vector2(float(finish[1]), other.y)
	if channel == "y":
		begin = Vector2(begin.y, begin.x)
		center = Vector2(center.y, center.x)
	var offset := begin - center
	var angle := atan2(offset.x, -offset.y) + deg_to_rad(float(settings.get("degrees", ROTATE_DEGREES))) * progress
	var point := center + offset.length() * Vector2(sin(angle), -cos(angle))
	return point.x if channel == "x" else point.y


static func _key_at(keys: Array, time: float) -> int:
	for i in keys.size():
		if absf(float(keys[i][0]) - time) <= 0.0005:
			return i
	return -1


# 3つの回転が同じ時刻に中間点を持ち、この区間で同じ方法を使うときだけ組として扱う。
static func _rotation_group(keys: Array, index: int, lanes: Dictionary, channel: String) -> Array:
	for names: Array in ROTATION_GROUPS:
		if channel not in names:
			continue
		var group := []
		for name: String in names:
			var lane: Variant = keys if name == channel else lanes.get(name)
			if not lane is Array or lane.size() != keys.size() or _method(lane[index]) != _method(keys[index]):
				return []
			for i in keys.size():
				if absf(float(lane[i][0]) - float(keys[i][0])) > 0.0005 or lane[i][1] is String:
					return []
			group.append(lane)
		return group
	return []


static func _orientation(group: Array, index: int) -> Quaternion:
	var degrees := Vector3(float(group[0][index][1]), float(group[1][index][1]), float(group[2][index][1]))
	return Basis.from_euler(degrees * (PI / 180.0), ROTATION_ORDER).get_rotation_quaternion()


# 直線移動(回転)・補間移動(回転)：3軸の角度を1つの向きとして、最短の回り方で補間する。
# 向きとして同じなら回らない（0°→720° は動かない）。返す角度は -180〜180° の範囲になる。
static func _rotation(group: Array, keys: Array, index: int, time: float, channel: String) -> float:
	var u := _span_position(keys[index], keys[index + 1], time)
	if u <= 0.0:
		return float(keys[index][1])
	var run := _run(keys, index)
	# 組で向きが揃うよう、加速・減速は組の最初の項目（X軸回転）の設定を使う。
	var settings: Variant = group[0][run.x][3] if group[0][run.x].size() >= 4 else null
	u = _accel_decel(u, settings, index == run.x, index + 1 == run.y)
	var from := _orientation(group, index)
	var to := _orientation(group, index + 1)
	var turned: Quaternion
	if _method(keys[index]) == "spline_rot":
		var before := _orientation(group, maxi(index - 1, 0))
		var after := _orientation(group, mini(index + 2, keys.size() - 1))
		turned = from.spherical_cubic_interpolate(to, before, after, u)
	else:
		turned = from.slerp(to, u)
	var angles := Basis(turned.normalized()).get_euler(ROTATION_ORDER) * (180.0 / PI)
	var names: Array = []
	for candidate: Array in ROTATION_GROUPS:
		if channel in candidate:
			names = candidate
	return angles[names.find(channel)]


# 加速・減速：加速はまとまりの最初の区間、減速は最後の区間だけに効く3次の曲線。
static func _accel_decel(u: float, settings: Variant, first: bool, last: bool) -> float:
	if not settings is Dictionary:
		return u
	var c1 := 0.0 if first and settings.get("accel", false) else 0.5
	var c2 := 1.0 if last and settings.get("decel", false) else 0.5
	if c1 == 0.5 and c2 == 0.5:
		return u
	var v := 1.0 - u
	return 3.0 * v * v * u * c1 + 3.0 * v * u * u * c2 + u * u * u


static func _method(key: Array) -> String:
	return key[2] if key.size() >= 3 else "linear"


static func _numeric_motion(method: String, first: Array, last: Array, time: float, index: int, track_id: String) -> float:
	var settings: Dictionary = first[3]
	var elapsed := time - float(first[0])
	var start := float(first[1])
	if method == "rate":
		return start + float(settings.rate) * elapsed * (FRAMES_PER_SECOND if settings.unit == "frame" else 1.0)
	var span := float(settings.get("range", 0.0))
	if method == "repeat":
		var angle := fposmod(elapsed, float(settings.period)) / float(settings.period) * TAU
		return start + span * sin(angle) if last.is_empty() else lerpf(start, float(last[1]), (1.0 - cos(angle)) * 0.5)
	var position := elapsed / float(settings.interval)
	var tick := floori(position)
	var seed := int(settings.seed) ^ track_id.hash() ^ hash(index)
	var lower := start - span if last.is_empty() else start
	var upper := start + span if last.is_empty() else float(last[1])
	var previous := start if tick == 0 else lerpf(lower, upper, _random_point(seed, tick))
	return lerpf(previous, lerpf(lower, upper, _random_point(seed, tick + 1)), position - tick)


static func _random_point(seed: int, tick: int) -> float:
	var bits := (seed + tick * 65537) & 0x7fffffff
	bits = (((bits >> 16) ^ bits) * 0x45d9f3b) & 0x7fffffff
	bits = (((bits >> 16) ^ bits) * 0x45d9f3b) & 0x7fffffff
	return float((bits >> 16) ^ bits) / 2147483648.0


static func valid_settings(method: String, settings: Variant) -> String:
	match method:
		"spline_curve":
			return "" if _handles_ok(settings) else "時間制御の制御点が範囲外です。"
		"rotate":
			if not settings is Dictionary or not _in_range(settings.get("degrees"), -100000.0, 100000.0):
				return "回転の角度が範囲外です。"
			if settings.has("handles") and not _handles_ok(settings.handles):
				return "時間制御の制御点が範囲外です。"
			return ""
		"linear_rot", "spline_rot":
			if settings == null:
				return ""
			if not settings is Dictionary:
				return "加速・減速の設定が正しくありません。"
			for flag: Variant in settings:
				if flag not in ["accel", "decel"] or not settings[flag] is bool:
					return "加速・減速の設定が正しくありません。"
			return ""
	if not method in ENDLESS:
		return ""
	if not settings is Dictionary:
		return "移動方法に数値の設定が必要です。"
	match method:
		"rate":
			if not _in_range(settings.get("rate"), -100000.0, 100000.0) or settings.get("unit") not in ["second", "frame"]:
				return "移動量または時間の単位が範囲外です。"
		"random":
			var seed: Variant = settings.get("seed")
			if not _in_range(settings.get("interval"), 0.01, 10.0) or not _in_range(seed, 0.0, 2147483647.0) or float(seed) != floorf(float(seed)):
				return "ランダム移動の間隔または種が範囲外です。"
		"repeat":
			if not _in_range(settings.get("period"), 0.02, 60.0):
				return "反復移動の周期が範囲外です。"
	if method != "rate" and not _in_range(settings.get("range", 0.0), 0.0, 100000.0):
		return "移動の幅が範囲外です。"
	return ""


static func _handles_ok(handles: Variant) -> bool:
	if not handles is Array or handles.size() != 4:
		return false
	for handle: Variant in handles:
		if not _in_range(handle, 0.0, 1.0):
			return false
	return true


static func _in_range(value: Variant, low: float, high: float) -> bool:
	return (value is float or value is int) and is_finite(float(value)) and value >= low and value <= high


# 作品の先頭を基準にした経過を、各部品が見える時刻に合わせる。
static func key_time(track: Dictionary, t: float, clock: Dictionary) -> float:
	if clock.is_empty() or not track.get("run_during_wait", false):
		return t
	var origin := float(clock.get("origin", 0.0))
	var entry := float(track.get("key_start", track.start)) + origin
	var elapsed_at_entry := Clock.elapsed_at(clock.stops, clock.waits, entry)
	return entry - origin + float(clock.e) - elapsed_at_entry
