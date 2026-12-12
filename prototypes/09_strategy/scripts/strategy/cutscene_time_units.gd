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


# #1252：再生位置の入力「12.5」「12.5秒」「757f」「757コマ」「12:37（秒:コマ）」を読む。
# 前後の半角・全角の空白と、末尾の単位の前の空白だけを無視する。数字の途中の単位や空白は消さずに読めない扱いにする
# （「1秒2」「1　2」を12秒と読まない）。結果は {"seconds": 秒（読めなければ -1.0）, "reason": 読めない理由}。
static func parse_position(text: String) -> Dictionary:
	var value := _trim_spaces(text)
	var frame_rx := RegEx.create_from_string("^(\\d+)[ 　]*(f|コマ)$")
	var pair_rx := RegEx.create_from_string("^(\\d+):(\\d+)$")
	var hit := frame_rx.search(value)
	if hit != null:
		return {"seconds": int(hit.get_string(1)) / FPS, "reason": ""}
	hit = pair_rx.search(value)
	if hit != null:
		if int(hit.get_string(2)) >= 60:
			return {"seconds": -1.0, "reason": "「秒:コマ」のコマは 0〜59 で入力してください。"}
		return {"seconds": int(hit.get_string(1)) + int(hit.get_string(2)) / FPS, "reason": ""}
	var number := _trim_spaces(value.trim_suffix("秒")) if value.ends_with("秒") else value
	if number.is_valid_float() and number.to_float() >= 0.0 and is_finite(number.to_float()):
		return {"seconds": number.to_float(), "reason": ""}
	var reason := "移動先は 12.5（秒）・757f（コマ）・12:37（秒:コマ）の形で入力してください。"
	if RegEx.create_from_string("\\d[^\\d.:]+\\d").search(value) != null:
		reason = "数字の途中にある単位や空白は読めません。" + reason
	return {"seconds": -1.0, "reason": reason}


# 前後の半角・全角の空白を取る（strip_edges は全角空白を取らない）。
static func _trim_spaces(text: String) -> String:
	var value := text.strip_edges()
	while value.begins_with("　") or value.ends_with("　"):
		value = value.trim_prefix("　").trim_suffix("　").strip_edges()
	return value
