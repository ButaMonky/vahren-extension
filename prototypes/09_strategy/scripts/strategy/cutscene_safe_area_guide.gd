# #1201：演出の下見に重ねる「配置の目安」。
# 演出が実際に映る矩形（1920×1080 の舞台を下見の中に当てはめた枠）と、字幕や重要な絵を置く
# 内側の目安（各辺から幅・高さの5%＝内側90%。映像制作で文字を置く範囲の目安とされる値）を線で描く。
# 制作上の目安で、実機での表示を保証するものではない。マウスは素通しし、作品データ・編集履歴・ゲーム画面には関わらない。
extends Control

const Cuts := preload("cutscene_sample.gd")
const STAGE := Cuts.STAGE_SIZE
const SAFE_MARGIN := 0.05  # 内側の目安：各辺から舞台の幅・高さの5%
const EDGE_COLOR := Color(0.92, 0.95, 1.0, 0.75)
const SAFE_COLOR := Color("#ffd36e")
const INK := Color(0.0, 0.0, 0.0, 0.55)
const LABEL := "配置の目安（内側90%）"

var stage := Rect2()  # 下見の中で演出が映る矩形（このControlの座標）


func _init() -> void:
	# 線を通して、下見の物の選択・移動をそのまま使えるようにする。
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	focus_mode = Control.FOCUS_NONE


# 舞台から下見への変換（canvas._stage_view()）を受け取り、演出が映る矩形に合わせ直す。
func present(view: Transform2D) -> void:
	var next := view * Rect2(Vector2.ZERO, STAGE)
	if next != stage:
		stage = next
		queue_redraw()


# 演出が映る矩形から、内側の目安の矩形を求める。
static func safe_rect(area: Rect2) -> Rect2:
	var margin := area.size * SAFE_MARGIN
	return Rect2(area.position + margin, area.size - margin * 2.0)


func _draw() -> void:
	if stage.size.x <= 0.0 or stage.size.y <= 0.0:
		return
	# 明るい絵の上でも見えるよう、暗い下線の上に色の線を重ねる。
	draw_rect(stage.grow(1.0), INK, false, 3.0)
	draw_rect(stage, EDGE_COLOR, false, 1.0)
	var inner := safe_rect(stage)
	draw_rect(inner, INK, false, 3.0)
	var corners := _corners(inner)
	for i in corners.size():
		draw_dashed_line(corners[i], corners[(i + 1) % corners.size()], SAFE_COLOR, 1.0, 8.0)
	var font := get_theme_default_font()
	var font_size := 12
	var text_size := font.get_string_size(LABEL, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size)
	if text_size.x + 10.0 > inner.size.x or text_size.y + 6.0 > inner.size.y:
		return
	var at := inner.position + Vector2(4.0, 3.0)
	draw_rect(Rect2(at, text_size + Vector2(6.0, 2.0)), INK)
	draw_string(font, at + Vector2(3.0, font.get_ascent(font_size)), LABEL, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, SAFE_COLOR)


# 矩形の4つの角（時計回り）。
func _corners(box: Rect2) -> PackedVector2Array:
	return PackedVector2Array([box.position, Vector2(box.end.x, box.position.y), box.end, Vector2(box.position.x, box.end.y)])
