# 状態異常の見た目（掛かっている間、ユニットの上や体に出す小さな絵）。
#   絵は画像ではなく、円や線を時間で動かして描く（素材なし）。効果の定義（data/effects.json）の "visual" に
#   種類名を書くと、その効果がかかっている間に出る。例：{"name": "凍結", "stun": true, "visual": "stone"}
#
# 新しい見た目を足すには：
#   1. このファイルに `static func _draw_名前(node: Node2D, c: Dictionary) -> void:` を書き、KINDS（一覧）と draw の match に足す。
#   2. または、別のファイルから `StatusVisual.register("種類名", Callable)` で足す（Callable は (node, c) を受ける）。
#   c の中身：foot（足元）、body（体の中心）、head（頭の上）、w・h（絵の大きさ）、t（経過秒）、seed（ユニットごとの位相）、color。
#   描くだけで、戦闘の計算には何も影響しない（表示専用）。
extends RefCounted

# 種類名 → 描く関数の名前（このファイルの static func）。
const KINDS := {
	"bubbles": "_draw_bubbles",   # 毒：紫の泡が上る
	"spark": "_draw_spark",       # 麻痺：黄色い稲妻がはしる
	"mute": "_draw_mute",         # 沈黙：頭の上に×の吹き出し
	"stars": "_draw_stars",       # 混乱：頭の上を星が回る
	"swirl": "_draw_swirl",       # 幻覚：ゆらぐ輪が広がる
	"stone": "_draw_stone",       # 石化：灰色にかぶせてひびを入れる
	"sweat": "_draw_sweat",       # 恐怖：冷や汗がたれる
}

# 外から足した見た目（種類名 → Callable）。
static var _custom := {}


static func register(kind: String, drawer: Callable) -> void:
	_custom[kind] = drawer


static func unregister(kind: String) -> void:
	_custom.erase(kind)


static func has_kind(kind: String) -> bool:
	return KINDS.has(kind) or _custom.has(kind)


# 1体ぶん描く。知らない種類は何もしない。
static func draw(node: Node2D, kind: String, c: Dictionary) -> void:
	if _custom.has(kind):
		(_custom[kind] as Callable).call(node, c)
	else:
		match kind:
			"bubbles": _draw_bubbles(node, c)
			"spark": _draw_spark(node, c)
			"mute": _draw_mute(node, c)
			"stars": _draw_stars(node, c)
			"swirl": _draw_swirl(node, c)
			"stone": _draw_stone(node, c)
			"sweat": _draw_sweat(node, c)


static func _draw_bubbles(node: Node2D, c: Dictionary) -> void:
	var col: Color = c.color
	for k in 3:
		var phase: float = fposmod(c.t * 0.9 + c.seed + k * 0.33, 1.0)
		var p: Vector2 = c.foot + Vector2(sin((c.t + k) * 3.0 + c.seed * 6.0) * c.w * 0.25 + (k - 1) * 3.0, -c.h * (0.15 + phase * 0.8))
		node.draw_circle(p, 1.8 - phase, Color(col, 0.8 * (1.0 - phase)))


static func _draw_spark(node: Node2D, c: Dictionary) -> void:
	# 0.1 秒ごとに形を変える稲妻（ちらつかせる）。
	var step: int = int(c.t * 10.0) + int(c.seed * 100.0)
	var col: Color = c.color
	for k in 2:
		var x: float = ((step * 7 + k * 5) % 9 - 4) * c.w * 0.07
		var a: Vector2 = c.body + Vector2(x, -c.h * 0.4)
		var pts := PackedVector2Array([a])
		for j in 4:
			a += Vector2(((step + k * 3 + j * 5) % 5 - 2) * 1.6, c.h * 0.22)
			pts.append(a)
		node.draw_polyline(pts, Color(col, 0.95), 1.2)
		node.draw_polyline(pts, Color(1, 1, 1, 0.6), 0.5)


static func _draw_mute(node: Node2D, c: Dictionary) -> void:
	var center: Vector2 = c.head + Vector2(c.w * 0.3, -3)
	var rect := Rect2(center - Vector2(4.5, 4), Vector2(9, 8))
	node.draw_rect(rect, Color(1, 1, 1, 0.9))
	node.draw_rect(rect, Color(0.2, 0.2, 0.25, 0.9), false, 0.8)
	node.draw_colored_polygon(PackedVector2Array([center + Vector2(-2.5, 4), center + Vector2(0.5, 4), center + Vector2(-3.5, 7)]), Color(1, 1, 1, 0.9))
	var red := Color(0.85, 0.15, 0.15)
	node.draw_line(center + Vector2(-2.5, -2), center + Vector2(2.5, 2), red, 1.2)
	node.draw_line(center + Vector2(-2.5, 2), center + Vector2(2.5, -2), red, 1.2)


static func _draw_stars(node: Node2D, c: Dictionary) -> void:
	var col: Color = c.color
	for k in 3:
		var a: float = c.t * 4.0 + c.seed * TAU + k * TAU / 3.0
		var p: Vector2 = c.head + Vector2(cos(a) * 6.0, sin(a) * 2.0 - 3.0)
		var front: float = 1.0 if sin(a) > 0.0 else 0.55   # 手前側は濃く、奥側は薄く
		node.draw_circle(p, 1.7, Color(col, front))
		node.draw_line(p - Vector2(2.4, 0), p + Vector2(2.4, 0), Color(1, 1, 0.8, front), 0.7)
		node.draw_line(p - Vector2(0, 2.4), p + Vector2(0, 2.4), Color(1, 1, 0.8, front), 0.7)


static func _draw_swirl(node: Node2D, c: Dictionary) -> void:
	var col: Color = c.color
	for k in 2:
		var phase: float = fposmod(c.t * 0.8 + c.seed + k * 0.5, 1.0)
		node.draw_arc(c.body, c.w * (0.25 + phase * 0.5), c.t * 2.0 + k, c.t * 2.0 + k + 4.2, 14, Color(col, 0.8 * (1.0 - phase)), 1.0)


static func _draw_stone(node: Node2D, c: Dictionary) -> void:
	# 体に灰色の楕円をかぶせ、ひびを入れる。
	var pts := PackedVector2Array()
	for k in 14:
		var a: float = k * TAU / 14.0
		pts.append(c.body + Vector2(cos(a) * c.w * 0.38, sin(a) * c.h * 0.5))
	node.draw_colored_polygon(pts, Color(c.color, 0.5))
	var dark := Color(0.25, 0.25, 0.25, 0.9)
	node.draw_polyline(PackedVector2Array([c.body + Vector2(-1, -c.h * 0.4), c.body + Vector2(1.5, -c.h * 0.1), c.body + Vector2(-1.5, c.h * 0.1), c.body + Vector2(1, c.h * 0.35)]), dark, 0.8)


static func _draw_sweat(node: Node2D, c: Dictionary) -> void:
	var col: Color = c.color
	for k in 2:
		var phase: float = fposmod(c.t * 1.2 + c.seed + k * 0.5, 1.0)
		var p: Vector2 = c.head + Vector2((k * 2 - 1) * c.w * 0.3, -2.0 + phase * 7.0)
		node.draw_colored_polygon(PackedVector2Array([p + Vector2(0, -2.6), p + Vector2(1.5, 0.4), p + Vector2(0, 1.8), p + Vector2(-1.5, 0.4)]), Color(col, 1.0 - phase * 0.7))
