# 等高線（TASK-035）：同じ高さの所を結んだ線。高さを step ごとの段に分け、となりのマスと段が違う所のマスの境目に線を引く。
#   真上の画面（BATCH-04）でも使うので、画面に頼らない計算だけを置く。
extends RefCounted

const STEPS := [2, 4, 6, 10, 20]   # 選べる間隔
const MAJOR_EVERY := 5             # 5 本に 1 本は太い線


static func level_of(h: int, step: int) -> int:
	return floori(float(h) / maxi(1, step))


# rect の中のマスについて、右（dir 0）と下（dir 1）の境目の線の一覧 [[マス, dir, 太い線か], …]。
#   太い線：境目の間に step × MAJOR_EVERY の倍数の高さがある
static func edges(map, rect: Rect2i, step: int) -> Array:
	var out: Array = []
	var s := maxi(1, step)
	for y in range(rect.position.y, rect.end.y):
		for x in range(rect.position.x, rect.end.x):
			var c := Vector2i(x, y)
			if not map.in_bounds(c):
				continue
			var h: int = map.h_at(c)
			for dir in 2:
				var n := c + (Vector2i(1, 0) if dir == 0 else Vector2i(0, 1))
				if not map.in_bounds(n):
					continue
				var hn: int = map.h_at(n)
				var a := level_of(h, s)
				var b := level_of(hn, s)
				if a == b:
					continue
				var major := level_of(h, s * MAJOR_EVERY) != level_of(hn, s * MAJOR_EVERY)
				out.append([c, dir, major])
	return out
