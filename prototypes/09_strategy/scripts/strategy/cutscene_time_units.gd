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


# 入力位置では、末尾の単位だけを読む。数字の間にある全角空白や「秒」は削らない。
# 結果は秒と、拒否時に作者へ表示する理由。first_frame は既存の目盛りの開始番号。
static func parse_position(text: String, first_frame: int) -> Dictionary:
	var value := text.strip_edges()
	while value.begins_with("　") or value.ends_with("　"):
		value = value.trim_prefix("　").trim_suffix("　").strip_edges()
	var frame := RegEx.create_from_string("^(\\d+)[　]*(f|コマ)$").search(value)
	if frame != null:
		var index := int(frame.get_string(1)) - first_frame
		if index >= 0:
			return {"seconds": from_frames(index), "reason": ""}
	var pair := RegEx.create_from_string("^(\\d+):(\\d+)$").search(value)
	if pair != null:
		var frames := int(pair.get_string(2))
		if frames >= int(FPS):
			return {"seconds": -1.0, "reason": "「秒:コマ」のコマは 0〜59 で入力してください。"}
		return {"seconds": float(pair.get_string(1).to_int()) + from_frames(frames), "reason": ""}
	var number := value.trim_suffix("秒")
	if number != value:
		while number.ends_with("　"):
			number = number.trim_suffix("　")
	if number.is_valid_float():
		var seconds := number.to_float()
		if is_finite(seconds) and seconds >= 0.0:
			return {"seconds": seconds, "reason": ""}
	var reason := "移動先は 12.5（秒）・757f（コマ）・12:37（秒:コマ）の形で入力してください。"
	if RegEx.create_from_string("\\d[^\\d.:]+\\d").search(value) != null:
		reason = "数字の途中にある単位や空白は読めません。" + reason
	return {"seconds": -1.0, "reason": reason}
