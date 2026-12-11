extends RefCounted
# 右クリック長押しドラッグで引いた線に、部隊を横一列に並べるための計算。
# 画面や戦闘の状態に頼らない純粋な計算なので、画面なしで試験できる。

const MIN_SPACING := 4.0       # 部隊どうしの最小の間隔（マス）。線が短いときは中央を保って広げる
const MIN_DRAG_PX := 8.0       # これ未満のドラッグは「ただのクリック」として扱う


# a〜b の線上に count 個の目的地を返す。順番は a から b へ。
# 1つだけなら線の真ん中。線が短くて間隔が足りないときは、真ん中を中心に広げる。
static func slots(a: Vector2, b: Vector2, count: int) -> Array[Vector2]:
	var out: Array[Vector2] = []
	if count <= 0:
		return out
	var mid := (a + b) * 0.5
	if count == 1:
		out.append(mid)
		return out
	var length := a.distance_to(b)
	var dir := (b - a) / length if length > 0.001 else Vector2.RIGHT
	var span := maxf(length, MIN_SPACING * float(count - 1))
	var start := mid - dir * span * 0.5
	for i in count:
		out.append(start + dir * span * float(i) / float(count - 1))
	return out


# 部隊が線上で交差しないよう、部隊の今の位置を線の向きに射影した順に目的地を割り当てる。
# positions[i] は部隊 i の今の位置。戻り値は同じ順の目的地。
static func assign(a: Vector2, b: Vector2, positions: Array) -> Array[Vector2]:
	var n := positions.size()
	var dests := slots(a, b, n)
	var result: Array[Vector2] = []
	result.resize(n)
	if n == 0:
		return result
	var dir := (b - a).normalized() if a.distance_to(b) > 0.001 else Vector2.RIGHT
	var order: Array = range(n)
	order.sort_custom(func(x: int, y: int) -> bool:
		var px: float = (positions[x] as Vector2).dot(dir)
		var py: float = (positions[y] as Vector2).dot(dir)
		return px < py if px != py else x < y)
	for k in n:
		result[order[k]] = dests[k]
	return result
