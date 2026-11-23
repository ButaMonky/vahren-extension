# 窓の大きさに合わせて画面の拡大率を決める（オートロード「ScreenFit」）。
#   Godot の「整数倍」の設定（scale_mode=integer）は、最大化などで窓が 1920×1080 の整数倍でないとき、
#   絵の位置とマウスの位置がずれる（上や右が切れる）ことがあったので、自分で計算する。
#   ・窓が 1920×1080 以上：拡大率は整数（1・2・3…）。余った所まで画面を広げる（黒い帯を作らない）
#   ・窓がそれより小さい：はみ出さないよう、縮める（小数の倍率）
extends Node

const BASE := Vector2(1920, 1080)


func _ready() -> void:
	RenderingServer.set_default_clear_color(Color(0.06, 0.06, 0.08))   # 画面の外側（真ん中に置いた画面のまわり）の色
	get_window().size_changed.connect(fit)
	fit()


func fit() -> void:
	var w := get_window()
	var s := Vector2(w.size)
	if s.x < 16 or s.y < 16:
		return
	var k := minf(s.x / BASE.x, s.y / BASE.y)
	if k >= 1.0:
		k = floorf(k)
	w.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	w.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_EXPAND
	w.content_scale_stretch = Window.CONTENT_SCALE_STRETCH_FRACTIONAL
	w.content_scale_size = Vector2i(roundi(s.x / k), roundi(s.y / k))


# 1920×1080 の決まった並びの画面（戦略画面など）を、広い画面の真ん中に置くための位置
static func center_offset(node: Node) -> Vector2:
	var vp: Vector2 = node.get_viewport().get_visible_rect().size
	return ((vp - BASE) / 2.0).floor().max(Vector2.ZERO)
