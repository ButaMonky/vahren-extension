# 地図の二点の距離と、直線上の歩ける面の段差を調べるものさし。
# ドラッグした二点の結果だけを持ち、地図や編集履歴には書き込まない。
extends RefCounted

const Shapes := preload("shapes.gd")
var result := {}


# 断面の窓と同じく、歩ける物の上は足場の高さで比べる。
func _height(map, c: Vector2i) -> int:
	var i: int = map.idx(c)
	return map.surface_at(i) if map.obj_walk[i] == 1 else map.heights[i]


# 断面と同じ直線のマス列をたどり、隣り合う面の高さの差を一つずつ調べる。
func measure(map, start: Vector2i, end: Vector2i, limit: int) -> void:
	if not map.in_bounds(start) or not map.in_bounds(end): return
	var initial := _height(map, start)
	var previous := initial
	var largest := 0
	for c in Shapes.line_cells(start, end, 0, map):
		var h := _height(map, c)
		largest = maxi(largest, absi(h - previous))
		previous = h
	var distance := Vector2(start).distance_to(Vector2(end))
	var difference := previous - initial
	var climbable := largest <= limit
	var label := "距離 %s マス・高さの差 %+d・%s（最大段差 %d）" % [
		String.num(distance, 1), difference, "登れる" if climbable else "登れない", largest]
	result = {"start": start, "end": end, "distance": distance, "height_delta": difference,
		"max_step": largest, "climbable": climbable, "text": label}


# 斜めと真上で同じ二点を結び、読み取り値の文字をカメラ倍率にかかわらず同じ大きさに保つ。
func draw(node: Node2D, editor) -> void:
	var a: Vector2 = editor._g(result.start.x + 0.5, result.start.y + 0.5)
	var b: Vector2 = editor._g(result.end.x + 0.5, result.end.y + 0.5)
	var scale_factor := 1.0 / node.get_global_transform_with_canvas().get_scale().x
	var ink := Color(0.45, 0.95, 1)
	if a != b:
		node.draw_line(a, b, Color.BLACK, 5 * scale_factor, true)
		node.draw_line(a, b, ink, 2.5 * scale_factor, true)
	for point: Vector2 in [a, b]:
		node.draw_circle(point, 5 * scale_factor, Color.BLACK)
		node.draw_circle(point, 3 * scale_factor, ink)
	node.draw_set_transform((a + b) * 0.5, 0, Vector2.ONE * scale_factor)
	var width: float = editor._font.get_string_size(result.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x
	var origin := Vector2(-width * 0.5, -12)
	node.draw_string_outline(editor._font, origin, result.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, 5, Color.BLACK)
	node.draw_string(editor._font, origin, result.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, ink)
	node.draw_set_transform(Vector2.ZERO)
