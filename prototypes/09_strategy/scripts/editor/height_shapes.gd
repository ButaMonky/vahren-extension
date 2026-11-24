# 高さの道具の計算。画面を使わない。
#   「坂を引く」「段々を引く」（TASK-011）、ブラシの効き方の曲線（TASK-032）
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
