# 編集画面の時間目盛り。時刻ゼロを基準に、ズームと時計に合う印と表示名を返す。
extends RefCounted

const MIN_TICK_DISTANCE := 36.0
const MIN_LABEL_DISTANCE := 70.0
const MIN_FRAME_DISTANCE := 24.0
const SECOND_STEPS := [0.1, 0.25, 0.5,
	1.0, 2.0, 5.0, 10.0, 20.0, 50.0, 100.0, 250.0, 500.0, 1000.0]


# 秒の間隔を選ぶ。固定のコマ数がある時計は、十分に拡大すると一コマ刻みにする。
static func interval(pixels_per_second: float, frame_rate := 0.0) -> float:
	if not is_finite(pixels_per_second) or pixels_per_second <= 0.0:
		return 0.0
	if _show_frames(pixels_per_second, frame_rate):
		return 1.0 / frame_rate
	var target := MIN_TICK_DISTANCE / pixels_per_second
	if target < 0.1:
		# 最短の演出を最大まで拡大しても、0.1秒未満の間隔を選べるようにする。
		var scale := pow(10.0, floorf(log(target) / log(10.0)))
		for factor: float in [1.0, 2.5, 5.0, 10.0]:
			if scale * factor >= target * (1.0 - 0.000000001):
				return scale * factor
	for step: float in SECOND_STEPS:
		if step >= target:
			return step
	return SECOND_STEPS[-1] * pow(10.0, ceilf(log(target / SECOND_STEPS[-1]) / log(10.0)))


# 表示範囲と交わる目盛りだけを返す。文字の間には短い目盛りを残す。
static func marks(start: float, end: float, pixels_per_second: float, frame_rate := 0.0) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if not is_finite(pixels_per_second) or pixels_per_second <= 0.0 or not is_finite(start) or not is_finite(end) or end < start:
		return result
	var step := interval(pixels_per_second, frame_rate)
	var label_every := maxi(1, ceili(MIN_LABEL_DISTANCE / (step * pixels_per_second)))
	var frame_names := _show_frames(pixels_per_second, frame_rate)
	var decimals := maxi(0, 1 + ceili(-log(step) / log(10.0)))
	for index in range(maxi(0, ceili(start / step - 0.0000001)), floori(end / step + 0.0000001) + 1):
		var seconds := index * step
		var label := ""
		if index % label_every == 0:
			label = "%dコマ" % index if frame_names else _seconds_label(seconds, decimals)
		result.append({"at": seconds, "text": label})
	return result


# コマを数えられる時計でも、十分な横幅があるときだけ単位を切り替える。
static func _show_frames(pixels_per_second: float, frame_rate: float) -> bool:
	return frame_rate > 0.0 and pixels_per_second / frame_rate >= MIN_FRAME_DISTANCE

# 整数や短い小数に省ける末尾のゼロは表示しない。
static func _seconds_label(seconds: float, decimals: int) -> String:
	var value := String.num(seconds, decimals)
	if "." in value:
		value = value.rstrip("0").trim_suffix(".")
	return value + "秒"
