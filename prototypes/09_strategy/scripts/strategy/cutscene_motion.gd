# 演出専用のキーフレーム評価。戦闘と地図の既存補間には手を加えない。
extends RefCounted

const Keys := preload("res://scripts/keyframes.gd")
const Clock := preload("cutscene_clock.gd")
const METHODS := ["linear", "in", "out", "inout", "curve", "step", "spline", "ignore_mid", "rate", "random", "repeat"]
const ENDLESS := ["rate", "random", "repeat"]
const FRAMES_PER_SECOND := 60.0


static func sample(keys: Array, time: float, track_id: String = "") -> Variant:
	if keys.is_empty() or time <= float(keys[0][0]):
		return Keys.sample(keys, time)
	for index in keys.size() - 1:
		if time < float(keys[index + 1][0]):
			return _segment(keys, index, time, track_id)
	var last: Array = keys.back()
	var method: String = last[2] if last.size() >= 3 else "linear"
	if method in ENDLESS:
		return _numeric_motion(method, last, [], time, keys.size() - 1, track_id)
	return Keys.sample(keys, time)


static func _segment(keys: Array, index: int, time: float, track_id: String) -> Variant:
	var first: Array = keys[index]
	var last: Array = keys[index + 1]
	var method: String = first[2] if first.size() >= 3 else "linear"
	if method in ENDLESS:
		return _numeric_motion(method, first, last, time, index, track_id)
	if method == "ignore_mid":
		var start := index
		var finish := index + 1
		while start > 0 and _method(keys[start - 1]) == method:
			start -= 1
		while finish < keys.size() - 1 and _method(keys[finish]) == method:
			finish += 1
		return Keys.sample([[keys[start][0], keys[start][1]], [keys[finish][0], keys[finish][1]]], time)
	if method == "spline" and not first[1] is String:
		var u := (time - float(first[0])) / (float(last[0]) - float(first[0]))
		var p0 := float(keys[maxi(index - 1, 0)][1])
		var p1 := float(first[1])
		var p2 := float(last[1])
		var p3 := float(keys[mini(index + 2, keys.size() - 1)][1])
		return 0.5 * ((2.0 * p1) + (-p0 + p2) * u
			+ (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * u * u
			+ (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * u * u * u)
	return Keys.sample([first, last], time)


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
