# 断面の線に沿う高さの変化と、直角方向へ広げる帯を求める。
# 画面や履歴には触れず、地図のマスと高さ道具の効き方だけを使う。
extends RefCounted

const HeightShapes := preload("height_shapes.gd")


# 一点をつかんだときは、長さ一マスの選択範囲として計算する。
static func pull(n: int, center: int, dh: float, radius: int, falloff: String) -> PackedFloat32Array:
	return move_range(n, center, center, dh, radius, falloff)


# 選択の内側は同じ量、外側は近い端からの距離で変化を弱める。
static func move_range(n: int, k0: int, k1: int, dh: float, radius: int, falloff: String) -> PackedFloat32Array:
	var delta := PackedFloat32Array()
	if n <= 0:
		return delta
	delta.resize(n)
	var left := clampi(mini(k0, k1), 0, n - 1)
	var right := clampi(maxi(k0, k1), 0, n - 1)
	var reach := clampi(radius, 0, 64)
	for k in range(maxi(0, left - reach), mini(n, right + reach + 1)):
		var distance := absi(k - clampi(k, left, right))
		delta[k] = dh * HeightShapes.falloff_weight(falloff, float(distance) / (reach + 1))
	return delta


# 線に近い順に両側を割り当てる。四つの効き方はいずれも近いほど重みが大きい。
# 同じ重みなら線に近いマス、それも同じなら断面に先に現れるマスが受け持つ。
static func band(cells: Array[Vector2i], width: int, falloff: String, map, blur: float = -1, curve = null) -> Dictionary:
	var strips := {}
	if cells.is_empty():
		return strips
	var direction := cells[-1] - cells[0]
	var normal := Vector2i.DOWN if absi(direction.x) >= absi(direction.y) else Vector2i.RIGHT
	var reach := clampi(width, 0, 32)
	var claimed := {}
	for source in cells:
		strips[source] = []
		if map.in_bounds(source):
			strips[source].append([source, 1.0])
			claimed[source] = true
	for distance in range(1, reach + 1):
		var weight := HeightShapes.falloff_weight(falloff, float(distance) / (reach + 1))
		if blur>=0:
			var feather:=minf(blur,reach)
			var t:=clampf(float(distance-reach+feather)/(feather+1),0,1)
			weight=1.0-(curve.sample(t) if curve!=null else smoothstep(0,1,t))
		for source in cells:
			for side: int in [-1, 1]:
				var target := source + normal * distance * side
				if map.in_bounds(target) and not claimed.has(target):
					strips[source].append([target, weight])
					claimed[target] = true
	return strips
