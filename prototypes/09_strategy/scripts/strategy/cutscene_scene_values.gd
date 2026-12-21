# シーンの設定（AviUtl2 の「シーンの設定」）の値を読む。値は入力欄の文字のまま scene_settings に入っている。
# 解像度はシーンの枠の大きさで、枠の中心は舞台の中心（960, 540）に重なる。背景色は枠の中の一番下に塗る。
# フレームレートは描画の速さを縛らず、タイムラインの刻みとスクリプトの obj.frame などの基準に使う（作者の決定 2026-12-21）。
# ほかの部品から循環せずに読めるよう、ここは何も読み込まない。
extends RefCounted

const STAGE := Vector2(1920, 1080)
const RATE_DEFAULT := 60.0
const SIZE_MAX := 16384.0


# シーンの枠の大きさ。未設定・読めない値は 1920×1080。
static func size(shot: Dictionary) -> Vector2:
	var settings: Variant = shot.get("scene_settings")
	if not settings is Dictionary:
		return STAGE
	var width := number(settings.get("width"))
	var height := number(settings.get("height"))
	if width < 1.0 or height < 1.0:
		return STAGE
	return Vector2(minf(roundf(width), SIZE_MAX), minf(roundf(height), SIZE_MAX))


# 舞台の座標で見たシーンの枠。
static func rect(shot: Dictionary) -> Rect2:
	var frame := size(shot)
	return Rect2(STAGE * 0.5 - frame * 0.5, frame)


# シーンの背景色。空欄・読めない値は透明。
static func background(shot: Dictionary) -> Color:
	var settings: Variant = shot.get("scene_settings")
	var text: Variant = settings.get("background", "") if settings is Dictionary else ""
	if not text is String or text.strip_edges().is_empty() or not Color.html_is_valid(text.strip_edges()):
		return Color.TRANSPARENT
	return Color.html(text.strip_edges())


# シーンのフレームレート（1秒のコマ数）。未設定は 60（今までの目盛り）。
static func rate(shot: Dictionary) -> float:
	var settings: Variant = shot.get("scene_settings")
	var value := number(settings.get("rate")) if settings is Dictionary else 0.0
	return value if value > 0.0 else RATE_DEFAULT


# 入力欄の文字（"1280"・"29.97"）と数値のどちらでも読む。読めなければ 0。
static func number(value: Variant) -> float:
	if value is int or value is float:
		return float(value) if is_finite(float(value)) else 0.0
	if value is String and value.strip_edges().is_valid_float():
		var parsed: float = value.strip_edges().to_float()
		return parsed if is_finite(parsed) else 0.0
	return 0.0
