# 地形づくりに使う断面のカーブ。横は基準からの距離、縦は高さの割合。
# 保存時は各点を座標、左右の傾き、滑らかさの順に並べる。
class_name ShapeCurve
extends RefCounted

var curve := Curve.new()
var last_moved_index := -1  # 点を横に動かして並びが変わった後の番号。


# 横座標を切り詰めて並べる。同じ横座標に重なった点は受け取った順を保つ。
static func from_points(pts: Array) -> ShapeCurve:
	var shape := ShapeCurve.new()
	if pts.size() < 2:
		pts = [[0, 1, 0, 0, "smooth"], [1, 0, 0, 0, "smooth"]]
	var ordered := []
	for point in pts:
		var pos := Vector2(clampf(point[0], 0, 1), clampf(point[1], 0, 1))
		var i := ordered.size()
		while i > 0 and ordered[i - 1][0] > pos.x:
			i -= 1
		ordered.insert(i, [pos.x, pos.y, point[2], point[3], point[4]])
	shape._load_sorted(ordered)
	return shape


# 同じ x の点を Curve がどの位置に挿入してもよいよう、位置を揃えてから値を入れる。
func _load_sorted(points: Array) -> void:
	curve.clear_points()
	for p in points:
		curve.add_point(Vector2(p[0], 0))
	for i in points.size():
		var p: Array = points[i]
		curve.set_point_value(i, p[1])
		curve.set_point_left_tangent(i, p[2])
		curve.set_point_right_tangent(i, p[3])
		set_corner(i, p[4] == "corner")


# 点の並び、左右の傾き、角かどうかを保存用の配列にする。
func to_points() -> Array:
	var points := []
	for i in curve.point_count:
		var p := curve.get_point_position(i)
		var mode := "corner" if curve.get_point_left_mode(i) == Curve.TANGENT_LINEAR else "smooth"
		# 同じ x にある角どうしの間には横幅がない。計算上の無限の傾きは保存時に 0 とする。
		var left := curve.get_point_left_tangent(i)
		var right := curve.get_point_right_tangent(i)
		points.append([p.x, p.y, left if is_finite(left) else 0.0, right if is_finite(right) else 0.0, mode])
	return points


# 距離も結果も 0〜1 に収め、地図の高さに掛ける割合を返す。
func sample(d: float) -> float:
	return clampf(curve.sample(clampf(d, 0, 1)), 0, 1)


# 滑らかな点を一つ挿入し、横座標で並べた後の番号を返す。
func add_point(x: float, y: float) -> int:
	var p := Vector2(clampf(x, 0, 1), clampf(y, 0, 1))
	if curve.point_count >= 2 and (p.x == curve.get_point_position(0).x or p.x == curve.get_point_position(curve.point_count - 1).x):
		var points := to_points()
		var index := 1 if p.x == curve.get_point_position(0).x else points.size() - 1
		points.insert(index, [p.x, p.y, 0, 0, "smooth"])
		_load_sorted(points)
		return index
	return curve.add_point(p)


# 中間の点だけを消し、基準と端の高さを決める両端の点を残す。
func remove_point(i: int) -> void:
	if i > 0 and i < curve.point_count - 1:
		curve.remove_point(i)


# 両端は縦だけ、中間点は縦横に動かす。移動後も同じ点をつかめるよう番号を残す。
func move_point(i: int, x: float, y: float) -> void:
	if i < 0 or i >= curve.point_count:
		last_moved_index = -1
		return
	if i == 0:
		x = 0.0
	elif i == curve.point_count - 1:
		x = 1.0
	var p := Vector2(clampf(x, 0, 1), clampf(y, 0, 1))
	if curve.get_point_position(i).x == p.x:
		curve.set_point_value(i, p.y)
		last_moved_index = i
		return
	# 中間点が端と同じ x になっても、元の両端の点を先頭・末尾に残す。
	if i > 0 and i < curve.point_count - 1 and (p.x == curve.get_point_position(0).x or p.x == curve.get_point_position(curve.point_count - 1).x):
		var points := to_points()
		var moved: Array = points.pop_at(i)
		moved[0] = p.x
		moved[1] = p.y
		last_moved_index = 1 if p.x == points[0][0] else points.size() - 1
		points.insert(last_moved_index, moved)
		_load_sorted(points)
		return
	curve.set_point_value(i, p.y)
	last_moved_index = curve.set_point_offset(i, p.x)


# 角にすると前後の点を直線で結び、解除すると左右の傾きを自由に使える。
func set_corner(i: int, on: bool) -> void:
	if i >= 0 and i < curve.point_count:
		var mode := Curve.TANGENT_LINEAR if on else Curve.TANGENT_FREE
		curve.set_point_left_mode(i, mode)
		curve.set_point_right_mode(i, mode)
		# 重ねた点を角から滑らかに戻す時、横幅ゼロの傾きを次のドラッグへ持ち越さない。
		if not on:
			if not is_finite(curve.get_point_left_tangent(i)):
				curve.set_point_left_tangent(i, 0)
			if not is_finite(curve.get_point_right_tangent(i)):
				curve.set_point_right_tangent(i, 0)


# 組み込みの断面を作る。丘とすり鉢は上下が反対で、中央の傾きも反転する。
static func preset(name: String) -> ShapeCurve:
	match name:
		"peak":
			return from_points([[0, 1, 0, -2.5, "smooth"], [0.35, 0.3, -0.9, -0.9, "smooth"], [1, 0, 0, 0, "smooth"]])
		"plateau":
			return from_points([[0, 1, 0, 0, "smooth"], [0.6, 1, 0, 0, "corner"], [0.8, 0, 0, 0, "corner"], [1, 0, 0, 0, "smooth"]])
		"bowl":
			return from_points([[0, 0, 0, 0, "smooth"], [0.5, 0.5, 1.5, 1.5, "smooth"], [1, 1, 0, 0, "smooth"]])
		"bank":
			return from_points([[0, 1, 0, 0, "smooth"], [0.3, 1, 0, 0, "smooth"], [1, 0, 0, 0, "smooth"]])
		"steps":
			var points := [[0.0, 1.0, 0, 0, "corner"]]
			for k in range(1, 4):
				var edge := k / 4.0
				# 同じ横座標で傾きが無限になるのを避け、段の境目を細い直線で結ぶ。
				points.append([edge - 0.001, (4 - k) / 3.0, 0, 0, "corner"])
				points.append([edge, (3 - k) / 3.0, 0, 0, "corner"])
			points.append([1.0, 0.0, 0, 0, "corner"])
			return from_points(points)
		_:
			return from_points([[0, 1, 0, 0, "smooth"], [0.5, 0.5, -1.5, -1.5, "smooth"], [1, 0, 0, 0, "smooth"]])
