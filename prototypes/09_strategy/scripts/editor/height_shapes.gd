# 高さの道具の計算。画面を使わない。
#   「坂を引く」「段々を引く」（TASK-011）、ブラシの効き方の曲線（TASK-032）、段差をなおす・高さの刻み（TASK-034）
#   どちらも、始めのマス a から終わりのマス b へ向かう向きに、各マスの位置を 0〜1（t）に直して高さを決める。
#   t = (c - a)・(b - a) / |b - a|²（0〜1 に切り詰める）。a と b が同じマスなら t = 0
extends RefCounted


static func t_of(c: Vector2i, a: Vector2i, b: Vector2i) -> float:
	var d := Vector2(b - a)
	var len2 := d.length_squared()
	if len2 == 0.0:
		return 0.0
	return clampf(Vector2(c - a).dot(d) / len2, 0.0, 1.0)


# 坂：高さを ha から hb へまっすぐ変える。返す値は {マス: 高さ}
static func ramp(cells: Array[Vector2i], a: Vector2i, b: Vector2i, ha: int, hb: int) -> Dictionary:
	var out := {}
	for c in cells:
		out[c] = clampi(roundi(lerpf(ha, hb, t_of(c, a, b))), 0, 255)
	return out


# 段々：steps 段（2〜64）の平らな段に分ける。最初の段は ha、最後の段は hb
static func terraces(cells: Array[Vector2i], a: Vector2i, b: Vector2i, ha: int, hb: int, steps: int) -> Dictionary:
	var n := clampi(steps, 2, 64)
	var out := {}
	for c in cells:
		var q := mini(n - 1, floori(t_of(c, a, b) * n))
		out[c] = clampi(roundi(lerpf(ha, hb, float(q) / (n - 1))), 0, 255)
	return out


# 決めた高さどうしで、となり（上下左右）との差のいちばん大きい値（坂・段々の中が登れるか）
static func max_step_within(next: Dictionary) -> int:
	var worst := 0
	for c in next:
		for d in [Vector2i(1, 0), Vector2i(0, 1)]:
			var n: Vector2i = c + d
			if next.has(n):
				worst = maxi(worst, absi(int(next[c]) - int(next[n])))
	return worst


# ---- ブラシの効き方の曲線（TASK-032） ----
const FALLOFFS := ["flat", "smooth", "sphere", "sharp"]
const FALLOFF_NAMES := ["平ら（どこも同じ）", "なめらか", "丸", "とがり"]


# 真ん中からの距離 d（0 = 真ん中、1 = ブラシの外の端）での効き目 0〜1
static func falloff_weight(kind: String, d: float) -> float:
	var x := clampf(d, 0.0, 1.0)
	match kind:
		"smooth":
			return 0.5 + 0.5 * cos(PI * x)
		"sphere":
			return sqrt(maxf(0.0, 1.0 - x * x))
		"sharp":
			return (1.0 - x) * (1.0 - x)
	return 1.0


# ブラシの真ん中 center・大きさ radius（エディターの brush）でのマス c の効き目
static func brush_weight(kind: String, c: Vector2i, center: Vector2i, radius: int) -> float:
	return falloff_weight(kind, Vector2(c - center).length() / float(radius + 1))


# ---- 段差をなおす・高さの刻み（TASK-034） ----
const DIRS4: Array[Vector2i] = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]


# 高さ h を刻み step の倍数にそろえる（step 1 ならそのまま）。0〜255
static func snap(h: float, step: int) -> int:
	var s := maxi(1, step)
	return clampi(roundi(h / s) * s, 0, 255)


# cells の中の段差を、となりとの差が limit 以下になるまでならす。cells の外のマスは動かさない。
#   get_h(c) はマスの今の高さ、inside(c) は地図の中か。返す値は {マス: 新しい高さ}（cells の全部）
#   決まった順（上の行から、左から）に調べ、変わらなくなるまで（最大 256 回）くり返す
static func relax(cells: Array[Vector2i], limit: int, get_h: Callable, inside: Callable) -> Dictionary:
	var order := cells.duplicate()
	order.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return a.y < b.y or (a.y == b.y and a.x < b.x))
	var h := {}
	for c in order:
		h[c] = int(get_h.call(c))
	for pass_i in 256:
		var changed := false
		for c in order:
			for d in DIRS4:
				var n: Vector2i = c + d
				if not inside.call(n):
					continue
				var mine: bool = h.has(n)
				var hn: int = h[n] if mine else int(get_h.call(n))
				var diff: int = h[c] - hn
				if absi(diff) <= limit:
					continue
				var excess := absi(diff) - limit
				var sgn := signi(diff)
				if mine:
					var half := (excess + 1) / 2
					h[c] -= sgn * half
					h[n] += sgn * (excess - half)
				else:
					h[c] -= sgn * excess
				changed = true
		if not changed:
			break
	return h


# cells の中（と、まわりとの境目）で、となりとの差が limit を超える所の数
static func count_steep(cells: Array[Vector2i], limit: int, get_h: Callable, inside: Callable) -> int:
	var seen := {}
	var n_steep := 0
	for c in cells:
		for d in DIRS4:
			var n: Vector2i = c + d
			if not inside.call(n):
				continue
			var key := [c, n] if (c.y < n.y or (c.y == n.y and c.x < n.x)) else [n, c]
			if seen.has(key):
				continue
			seen[key] = true
			if absi(int(get_h.call(c)) - int(get_h.call(n))) > limit:
				n_steep += 1
	return n_steep
