# 地図の形と坂・崖のブラシで、筆跡に沿って一定間隔のマスを拾う。
# 入力が小分けに届いたときも、前の区間で余った距離を引き継ぐ。
extends RefCounted

var previous := Vector2i.ZERO
var stamped := Vector2i.ZERO
var interval := 1.0
var remainder := 0.0

# 最初の一押しを基準に、その一筆の間隔を決める。
func begin(ed, cell: Vector2i) -> void:
	previous = cell
	stamped = cell
	var options: Dictionary = ed._height_ui.paint_options()
	interval = maxf(0.01, ed.brush_diameter * float(options.spacing) / 100.0)
	remainder = 0.0

# 同じマスを続けて返さず、折れ曲がった経路の実際の長さを使う。
func advance(cell: Vector2i) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	var length := Vector2(previous).distance_to(Vector2(cell))
	if length == 0.0: return result
	var distance := interval - remainder
	while distance <= length + 0.000001:
		var point := Vector2i(Vector2(previous).lerp(Vector2(cell), minf(1.0,distance / length)).round())
		if point != stamped:
			result.append(point)
			stamped = point
		distance += interval
	remainder = clampf(interval - (distance - length), 0.0, interval)
	previous = cell
	return result
