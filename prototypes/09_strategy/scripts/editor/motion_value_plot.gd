# 動きのキーを実際の秒数と値で描き、キーとベジェの取っ手を同じ座標で編集する。
# 保存と履歴はダイアログに任せ、この部品は表示範囲とマウス操作を扱う。
extends Control

const Keys := preload("res://scripts/keyframes.gd")
const CURVE_COLOR := Color("#78d9dc")
const SELECT_COLOR := Color("#f7c87b")
const GRID_COLOR := Color("#354353")
const AXIS_COLOR := Color("#b5c2d3")
const UNIT := {"rotation": "角度（度）", "x": "位置 X（px）", "y": "位置 Y（px）",
	"scale_x": "拡大 X（倍）", "scale_y": "拡大 Y（倍）", "extension": "槍の伸び（割合）"}

var graph
var _drag_key := -1
var _drag_handle := -1
var _drag_range := Rect2()
var _press := Vector2.ZERO
var _offset := Vector2.ZERO


func _ready() -> void:
	custom_minimum_size = custom_minimum_size.max(Vector2(320, 215))
	size_flags_horizontal = SIZE_EXPAND_FILL
	size_flags_vertical = SIZE_EXPAND_FILL
	focus_mode = FOCUS_ALL
	mouse_default_cursor_shape = CURSOR_CROSS
	tooltip_text = "曲線や空白をクリックすると、その時刻を下見します。点をドラッグすると時刻と値を変更できます。取っ手がキーと重なる場合は Alt を押して選びます。"
	focus_exited.connect(_finish_drag)
	visibility_changed.connect(_finish_drag)


# 目盛りと単位を書く余白を残す。
func plot_rect() -> Rect2:
	return Rect2(Vector2(70, 24), (size - Vector2(92, 60)).max(Vector2.ONE))


# 全体表示では全キーを含め、拡大時は選択キーの付近を文書の範囲内で表示する。
func visible_range() -> Rect2:
	if _drag_key >= 0:
		return _drag_range
	if graph == null or graph.maker == null:
		return Rect2(0, -1, 1, 2)
	var maker = graph.maker
	var keys: Array = maker.lane_keys(maker.property)
	var duration := maxf(0.0001, maker.length_seconds())
	var low := 0.0 if keys.is_empty() else float(keys[0][1])
	var high := low
	for key: Array in keys:
		low = minf(low, key[1])
		high = maxf(high, key[1])
	var unit_padding := 10.0 if maker.property in ["rotation", "x", "y"] else 0.1
	var padding := (high - low) * 0.1 if high > low else maxf(unit_padding, absf(high) * 0.1)
	low -= padding
	high += padding
	var span := Vector2(duration / maxf(1.0, graph.time_zoom), (high - low) / maxf(1.0, graph.value_zoom))
	var center := Vector2(maker.playhead, (low + high) * 0.5)
	if maker.key_index >= 0 and maker.key_index < keys.size():
		center = Vector2(keys[maker.key_index][0], keys[maker.key_index][1])
	var origin := center - span * 0.5
	origin.x = clampf(origin.x, 0.0, maxf(0.0, duration - span.x))
	origin.y = clampf(origin.y, low, maxf(low, high - span.y))
	return Rect2(origin, span)


# 実際の秒・値をグラフ上の位置に変える。
func plot_position(time: float, value: float) -> Vector2:
	return _to_plot(Vector2(time, value), visible_range(), plot_rect())


# マウス位置を実際の秒・値に戻す。ドラッグ中は開始時の目盛りを使う。
func point_values(point: Vector2) -> Vector2:
	var bounds := visible_range()
	var area := plot_rect()
	var ratio := (point - area.position) / area.size
	return bounds.position + Vector2(ratio.x, 1.0 - ratio.y) * bounds.size


func _to_plot(value: Vector2, bounds: Rect2, area: Rect2) -> Vector2:
	var ratio := (value - bounds.position) / bounds.size
	return area.position + Vector2(ratio.x, 1.0 - ratio.y) * area.size


# キーまたは取っ手を実際に描く位置。取っ手番号は区間の始点側が0、終点側が1。
func key_position(index: int) -> Vector2:
	var keys: Array = graph.maker.lane_keys(graph.maker.property)
	return plot_position(keys[index][0], keys[index][1])


func handle_position(index: int, handle_index: int) -> Vector2:
	var keys: Array = graph.maker.lane_keys(graph.maker.property)
	var a: Array = keys[index]
	var b: Array = keys[index + 1]
	var h: Array = a[3]
	return plot_position(lerpf(a[0], b[0], h[handle_index * 2]), lerpf(a[1], b[1], h[handle_index * 2 + 1]))


func _has_handles(keys: Array, index: int) -> bool:
	return index >= 0 and index + 1 < keys.size() and keys[index].size() >= 4 and keys[index][2] == "curve"


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color("#171f2a"))
	if graph == null or graph.maker == null:
		return
	var maker = graph.maker
	var keys: Array = maker.lane_keys(maker.property)
	var bounds := visible_range()
	var area := plot_rect()
	var font := get_theme_default_font()
	draw_string(font, Vector2(8, 16), UNIT.get(maker.property, "値"), HORIZONTAL_ALIGNMENT_LEFT, -1, 13, AXIS_COLOR)
	for i in 5:
		var ratio := i / 4.0
		var x := area.position.x + area.size.x * ratio
		var y := area.end.y - area.size.y * ratio
		draw_line(Vector2(x, area.position.y), Vector2(x, area.end.y), GRID_COLOR)
		draw_line(Vector2(area.position.x, y), Vector2(area.end.x, y), GRID_COLOR)
		var seconds := bounds.position.x + bounds.size.x * ratio
		draw_string(font, Vector2(x - 28, area.end.y + 20), _axis_number(seconds, bounds.size.x) + "秒", HORIZONTAL_ALIGNMENT_CENTER, 56, 12, AXIS_COLOR)
		var value := bounds.position.y + bounds.size.y * ratio
		draw_string(font, Vector2(2, y + 4), _axis_number(value, bounds.size.y), HORIZONTAL_ALIGNMENT_RIGHT, area.position.x - 8, 12, AXIS_COLOR)
	if keys.is_empty():
		return
	var sampled: float = Keys.sample(keys, maker.playhead)
	draw_string(font, Vector2(area.position.x, 16), "下見 %.3f秒　曲線の値 %.3f" % [maker.playhead, sampled],
		HORIZONTAL_ALIGNMENT_RIGHT, area.size.x, 13, AXIS_COLOR)
	var clip_area := PackedVector2Array([area.position, Vector2(area.end.x, area.position.y),
		area.end, Vector2(area.position.x, area.end.y)])
	var line := _curve_points(keys, bounds, area)
	_draw_clipped(line, clip_area, CURVE_COLOR, 2.0)
	var selected: int = maker.key_index
	if _has_handles(keys, selected):
		for i in 2:
			var handle := handle_position(selected, i)
			_draw_clipped(PackedVector2Array([key_position(selected + i), handle]), clip_area, SELECT_COLOR, 1.0)
			if area.grow(0.5).has_point(handle):
				draw_circle(handle, 4.5, SELECT_COLOR, true, -1.0, true)
	for index in keys.size():
		var point := _to_plot(Vector2(keys[index][0], keys[index][1]), bounds, area)
		if area.grow(0.5).has_point(point):
			draw_rect(Rect2(point - Vector2(4, 4), Vector2(8, 8)), SELECT_COLOR if index == selected else CURVE_COLOR)
	if maker.playhead >= bounds.position.x and maker.playhead <= bounds.end.x:
		var cursor := _to_plot(Vector2(maker.playhead, sampled), bounds, area)
		draw_line(Vector2(cursor.x, area.position.y), Vector2(cursor.x, area.end.y), Color(AXIS_COLOR, 0.65))
		if area.grow(0.5).has_point(cursor):
			draw_circle(cursor, 3, Color.WHITE, true, -1.0, true)


# 拡大しても隣り合う目盛りを読み分けられる小数桁を選ぶ。
func _axis_number(value: float, span: float) -> String:
	var decimals := clampi(ceili(-log(span / 4.0) / log(10.0)), 2, 8)
	return String.num(value, decimals)


# 区間の端と段差を必ず含める。曲線には通常の再生と同じキーフレーム評価を使う。
func _curve_points(keys: Array, bounds: Rect2, area: Rect2) -> PackedVector2Array:
	var first := bounds.position.x
	var last := bounds.end.x
	var points := PackedVector2Array([_to_plot(Vector2(first, float(Keys.sample(keys, first))), bounds, area)])
	for index in range(keys.size() - 1):
		var a: Array = keys[index]
		var b: Array = keys[index + 1]
		var start := maxf(first, a[0])
		var end := minf(last, b[0])
		if start >= end:
			continue
		var pair := [a, b]
		points.append(_to_plot(Vector2(start, float(Keys.sample(pair, start))), bounds, area))
		if a.size() > 2 and a[2] == "step":
			points.append(_to_plot(Vector2(end, a[1]), bounds, area))
		else:
			var count := maxi(1, ceili((end - start) / bounds.size.x * area.size.x / 5.0))
			for i in range(1, count):
				var time := lerpf(start, end, float(i) / count)
				points.append(_to_plot(Vector2(time, float(Keys.sample(pair, time))), bounds, area))
		points.append(_to_plot(Vector2(end, float(Keys.sample(pair, end))), bounds, area))
	points.append(_to_plot(Vector2(last, float(Keys.sample(keys, last))), bounds, area))
	return points


# 拡大で外にはみ出た線は、目盛りの内側だけ描く。
func _draw_clipped(line: PackedVector2Array, polygon: PackedVector2Array, color: Color, width: float) -> void:
	for section in Geometry2D.intersect_polyline_with_polygon(line, polygon):
		if section.size() >= 2:
			draw_polyline(section, color, width, true)


func _gui_input(event: InputEvent) -> void:
	if graph == null or graph.maker == null:
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed and _drag_key < 0:
			_begin_drag(event.position, event.alt_pressed)
		elif not event.pressed and _drag_key >= 0:
			if event.position != _press:
				_drag_to(event.position)
			_finish_drag()
		else:
			return
		accept_event()
	elif event is InputEventMouseMotion and _drag_key >= 0:
		_drag_to(event.position)
		accept_event()


# 拡大の中心が別のキーに変わっても、マウスを放すまでグラフを動かさない。
func _begin_drag(point: Vector2, prefer_handle: bool) -> void:
	if not plot_rect().grow(6.0).has_point(point):
		return
	var maker = graph.maker
	var keys: Array = maker.lane_keys(maker.property)
	var bounds := visible_range()
	var area := plot_rect()
	var hit := -1
	var nearest := 9.0
	var anchor := point
	for i in keys.size():
		var pos := _to_plot(Vector2(keys[i][0], keys[i][1]), bounds, area)
		var distance := pos.distance_to(point)
		if area.grow(0.5).has_point(pos) and distance < nearest:
			hit = i
			nearest = distance
			anchor = pos
	if _has_handles(keys, maker.key_index):
		if prefer_handle:
			nearest = 9.0
		for i in 2:
			var pos := handle_position(maker.key_index, i)
			var distance := pos.distance_to(point)
			if area.grow(0.5).has_point(pos) and distance < nearest:
				hit = maker.key_index
				_drag_handle = i
				nearest = distance
				anchor = pos
	if hit < 0:
		if area.has_point(point):
			maker.seek(point_values(point).x)
			queue_redraw()
		return
	grab_focus()
	_press = point
	_offset = anchor - point
	_drag_range = bounds
	_drag_key = hit
	graph.select_index(hit)
	graph.begin_gesture()
	queue_redraw()


# 取っ手の縦位置は下降する区間でも始点から終点までの割合に戻す。
func _drag_to(point: Vector2) -> void:
	var value := point_values(point + _offset)
	if _drag_handle < 0:
		graph.set_key_point(_drag_key, value.x, value.y)
	else:
		var keys: Array = graph.maker.lane_keys(graph.maker.property)
		if not _has_handles(keys, _drag_key):
			return
		var a: Array = keys[_drag_key]
		var b: Array = keys[_drag_key + 1]
		var ratio := Vector2(inverse_lerp(a[0], b[0], value.x), a[3][_drag_handle * 2 + 1])
		if a[1] != b[1]:
			ratio.y = inverse_lerp(a[1], b[1], value.y)
		graph.set_handle_point(_drag_key, _drag_handle, ratio.clamp(Vector2.ZERO, Vector2.ONE))
	queue_redraw()


func _finish_drag() -> void:
	if _drag_key < 0:
		return
	_drag_key = -1
	_drag_handle = -1
	if is_instance_valid(graph):
		graph.end_gesture()
	queue_redraw()
