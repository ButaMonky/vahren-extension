# 演出の時間の「秒」と「フレーム」（1秒＝60フレーム）の変換と表示。
# 保存は秒のまま。フレームは入力と表示のための単位で、フレームで入れた値は フレーム/60.0 で保存する。
extends RefCounted

const FPS := 60.0


static func to_frames(seconds: float) -> int:
	return roundi(seconds * FPS)


static func from_frames(frames: int) -> float:
	return float(frames) / FPS


# "1.5"・"1.5秒"・"90f"・"90フレーム"（前後の空白は無視）を秒にする。読めなければ NAN。
static func parse(text: String) -> float:
	var value := text.strip_edges()
	for suffix: String in ["フレーム", "f", "F"]:
		if value.ends_with(suffix):
			var number := value.trim_suffix(suffix).strip_edges()
			if not number.is_valid_int():
				return NAN
			return from_frames(number.to_int())
	if value.ends_with("秒"):
		value = value.trim_suffix("秒").strip_edges()
	if not value.is_valid_float():
		return NAN
	var seconds := value.to_float()
	return seconds if is_finite(seconds) else NAN


# フレームで割り切れるか（誤差は 1/1000 フレームまで許す）。
static func is_whole_frame(seconds: float) -> bool:
	return absf(seconds * FPS - roundf(seconds * FPS)) < 0.001


# "90f（1.50秒）"。フレームで割り切れないときは "約1f（0.01秒）"。
static func label(seconds: float) -> String:
	return "%s%df（%.2f秒）" % ["" if is_whole_frame(seconds) else "約", to_frames(seconds), seconds]
