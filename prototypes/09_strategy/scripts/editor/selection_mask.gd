# 地図に重ねる選択範囲。マスごとの割合と「選択を解除した状態」を別々に保持する。
# 未選択なら編集を制限しない。演算は各マスに記録された選択量に対して行う。
class_name EditorSelectionMask
extends RefCounted

var dimensions: Vector2i
var values := PackedFloat32Array()
var active := false
var revision := 0


# 地図と同じ寸法の空の選択を作る。
func _init(size_in_cells := Vector2i.ZERO) -> void:
	dimensions = size_in_cells.max(Vector2i.ZERO)
	values.resize(dimensions.x * dimensions.y)


# 与えられたマスがこの地図の内側かを返す。
func contains(c: Vector2i) -> bool:
	return c.x >= 0 and c.y >= 0 and c.x < dimensions.x and c.y < dimensions.y


# 地形では境界の半分以上を選ぶ。高さに戻ったときは元の濃淡を使う。
var _binary_revision := -1
var _binary: EditorSelectionMask

func binary_view() -> EditorSelectionMask:
	if not active: return self
	if _binary_revision != revision:
		_binary_revision = revision
		_binary = null
		for weight in values:
			if weight > 0.0 and weight < 1.0:
				_binary = copy()
				for i in values.size(): _binary.values[i] = 1.0 if values[i] >= 0.5 else 0.0
				break
	return _binary if _binary != null else self


# マスに記録された選択量。範囲外と未選択の記録値は0。
func value(c: Vector2i) -> float:
	if not contains(c) or not active: return 0.0
	return values[c.y * dimensions.x + c.x]


# 一つのマスの選択量を0から1の間に収める。
func set_value(c: Vector2i, weight: float) -> void:
	if not contains(c): return
	active = true
	values[c.y * dimensions.x + c.x] = clampf(weight, 0.0, 1.0)
	revision += 1


# 選択を解除し、編集を地図全体に効かせる。
func clear() -> void:
	values.fill(0.0)
	active = false
	revision += 1


# すべてのマスを完全に選ぶ。
func all() -> void:
	values.fill(1.0)
	active = true
	revision += 1


# 半分の選択は半分のまま、内と外を反転する。
func invert() -> void:
	for i in values.size(): values[i] = 1.0 - values[i]
	active = true
	revision += 1


# 履歴やドラッグ開始時の見本として変更前の状態を複製する。
func copy() -> EditorSelectionMask:
	var result := EditorSelectionMask.new(dimensions)
	result.values = values.duplicate()
	result.active = active
	return result


# 二つの地図サイズの割合を指定の方法で合成する。
func combine(other: EditorSelectionMask, mode: String) -> void:
	if other.dimensions != dimensions: return
	match mode:
		"replace":
			values = other.values.duplicate()
			active = other.active
		"add":
			for i in values.size(): values[i] = maxf(values[i], other.values[i])
			active = true
		"subtract":
			for i in values.size(): values[i] *= 1.0 - other.values[i]
			active = true
		"intersect":
			for i in values.size(): values[i] = minf(values[i], other.values[i])
			active = true
		_: return
	revision += 1


# 正の選択量を持つ全マスを囲む最小の矩形。終端は含まない。
func bounds() -> Rect2i:
	if not active: return Rect2i()
	var left := dimensions.x
	var top := dimensions.y
	var right := -1
	var bottom := -1
	var weights := values
	var width := dimensions.x
	for y in dimensions.y:
		var row := y*width
		var x := 0
		while x < width and weights[row+x] <= 0: x+=1
		if x == width: continue
		left = mini(left,x)
		top = mini(top,y)
		bottom = y
		x = width-1
		while x > right and weights[row+x] <= 0: x-=1
		right = maxi(right,x)
	if bottom < 0: return Rect2i()
	return Rect2i(left,top,right-left+1,bottom-top+1)


# 編集対象を限定する状態かとは別に、一点でも選ばれているかを調べる。
func is_empty() -> bool:
	if not active: return true
	for weight in values:
		if weight > 0.0: return false
	return true


# 正規化したガウス分布を横・縦に一回ずつ適用する。地図の外の選択量は0。
func feather(radius: float) -> void:
	if radius <= 0.0 or not active: return
	var region := bounds()
	if not region.has_area(): return
	var reach := ceili(radius)
	var sigma := maxf(radius / 2.0, 0.5)
	var weights := PackedFloat64Array()
	var total := 0.0
	for offset in range(-reach, reach + 1):
		var weight := exp(-float(offset * offset) / (2.0 * sigma * sigma))
		weights.append(weight)
		total += weight
	for i in weights.size(): weights[i] /= total
	var affected := region.grow(reach).intersection(Rect2i(Vector2i.ZERO, dimensions))
	var middle := PackedFloat32Array()
	middle.resize(values.size())
	for y in range(region.position.y, region.end.y):
		for x in range(affected.position.x, affected.end.x):
			var sum := 0.0
			for dx in range(maxi(-reach, -x), mini(reach + 1, dimensions.x - x)):
				sum += values[y * dimensions.x + x + dx] * weights[dx + reach]
			middle[y * dimensions.x + x] = sum
	for y in range(affected.position.y, affected.end.y):
		for x in range(affected.position.x, affected.end.x):
			var sum := 0.0
			for dy in range(maxi(-reach, -y), mini(reach + 1, dimensions.y - y)):
				sum += middle[(y + dy) * dimensions.x + x] * weights[dy + reach]
			values[y * dimensions.x + x] = clampf(sum, 0.0, 1.0)
	revision += 1
