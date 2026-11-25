# 高さの編集で使う断面の窓。地図の横・縦の列、または指定した線を横から見る。
# 断面の計算は画面の部品から独立させ、地図への書き込みにはエディターの履歴と守りを使う。
extends Control

const Shapes := preload("shapes.gd")
const HeightShapes := preload("height_shapes.gd")
const UNSET := Vector2i(-1, -1)

var editor
var line_mode := "row"
var locked := false
var line_a := UNSET
var line_b := UNSET
var _row := 0
var _col := 0
var _picking := false
var _dragging := false
var _drag_cells: Array[Vector2i] = []
var _drag_range := Vector2i.ZERO
var _last_point := Vector2i.ZERO
var _revision := -1
var _last_hover := UNSET


# 押したボタンが、そのまま今の断面の向きを示す。
func _ready() -> void:
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 8)
	add_child(bar)
	bar.add_child(editor.make_label("断面の窓"))
	var group := ButtonGroup.new()
	for item in [["row", "横の列"], ["column", "縦の列"], ["line", "線を引く"]]:
		var button := Button.new()
		button.text = item[1]
		button.toggle_mode = true
		button.button_group = group
		button.button_pressed = line_mode == item[0]
		button.pressed.connect(_choose_mode.bind(item[0]))
		bar.add_child(button)
	var lock_box := CheckBox.new()
	lock_box.text = "固定"
	lock_box.button_pressed = locked
	lock_box.toggled.connect(func(on: bool) -> void: locked = on)
	bar.add_child(lock_box)


# 断面の向きを変える。線のボタンは押すたびに端点を選び直せる。
func _choose_mode(next: String) -> void:
	finish_drag()
	line_mode = next
	_picking = next == "line"
	if _picking:
		line_a = UNSET
		line_b = UNSET
	queue_redraw()


# 地図の左クリックを始点・終点の順に受け取り、選択中は地図の道具に渡さない。
func pick_endpoint(c: Vector2i) -> bool:
	if not _picking:
		return false
	if editor.map.in_bounds(c):
		if line_a == UNSET:
			line_a = c
		else:
			line_b = c
			_picking = false
		queue_redraw()
	return true


# 地図を交換したときには古い列を地図の中に収め、古い端点を消す。
func reset_map() -> void:
	_row = clampi(_row, 0, editor.map.height - 1)
	_col = clampi(_col, 0, editor.map.width - 1)
	line_a = UNSET
	line_b = UNSET
	_picking = line_mode == "line"
	_last_hover = UNSET
	queue_redraw()


# 地図上にマウスがあれば列を追いかけ、位置または地図が変わったときに描き直す。
func _process(_delta: float) -> void:
	if not is_visible_in_tree() or editor == null or editor.map == null:
		return
	var c: Vector2i = editor._hover
	if not locked and not _dragging and editor.map.in_bounds(c):
		if _row != c.y or _col != c.x:
			_row = c.y
			_col = c.x
			queue_redraw()
	if _revision != editor.revision or c != _last_hover:
		_revision = editor.revision
		_last_hover = c
		queue_redraw()


# 選んだ向きに並ぶマスを、断面の左から右の順で返す。
func cells() -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	if editor == null or editor.map == null:
		return result
	var map = editor.map
	match line_mode:
		"row":
			for x in map.width:
				result.append(Vector2i(x, _row))
		"column":
			for y in map.height:
				result.append(Vector2i(_col, y))
		"line":
			if map.in_bounds(line_a) and map.in_bounds(line_b):
				return Shapes.line_cells(line_a, line_b, 0, map)
	return result


# 地面から物の上に歩いて乗れるマスでは、足元の面の高さを採る。
func heights() -> PackedInt32Array:
	var values := PackedInt32Array()
	for c in cells():
		var map = editor.map
		var i: int = map.idx(c)
		values.append(map.surface_at(i) if map.obj_walk[i] == 1 else map.heights[i])
	return values


# 隣り合う二つの面に登れない段差がある場合、左側の番号を返す。
func steep() -> Array[int]:
	return _steep_indices(heights())


# 採った高さの並びを比較する。描画時も同じ判定を使う。
func _steep_indices(values: PackedInt32Array) -> Array[int]:
	var edges: Array[int] = []
	var limit: int = editor.data["rules"]["max_step"]
	for k in range(0, values.size() - 1):
		if absi(values[k] - values[k + 1]) > limit:
			edges.append(k)
	return edges


# 上に10以上の余白を取り、目盛りの上限を10の倍数にそろえる。
func value_range() -> Vector2i:
	return _scale(heights())


# 断面が空のときも、高さ20までの座標軸を保つ。
func _scale(values: PackedInt32Array) -> Vector2i:
	var peak := 0
	for h in values:
		peak = maxi(peak, h)
	return Vector2i(0, maxi(20, ceili((peak + 10) / 10.0) * 10))


# 操作の帯、説明、縦横の目盛りを除いた描画範囲。
func _plot() -> Rect2:
	return Rect2(42, 68, maxf(1, size.x - 60), maxf(1, size.y - 90))


# 横座標をマスの番号に戻し、両端で止める。空の断面は -1。
func index_at(px: float) -> int:
	var n := _drag_cells.size() if _dragging else cells().size()
	if n == 0:
		return -1
	var plot := _plot()
	return clampi(floori((px - plot.position.x) * n / plot.size.x), 0, n - 1)


# 縦座標を高さに戻す。なぞっている間は開始時の目盛りを使い続ける。
func height_at(py: float) -> int:
	var plot := _plot()
	var limits := _drag_range if _dragging else value_range()
	return clampi(roundi((plot.end.y - py) * limits.y / plot.size.y), 0, limits.y)


# 断面の番号と高さを、そのマスの幅の中央の画面座標にする。
func point_of(k: int, h: int) -> Vector2:
	var plot := _plot()
	var n := _drag_cells.size() if _dragging else cells().size()
	var limits := _drag_range if _dragging else value_range()
	return Vector2(plot.position.x + (k + 0.5) * plot.size.x / maxi(1, n), plot.end.y - h * plot.size.y / limits.y)


# 断面の2点間を補間して描く。直接呼び出したときも一つの履歴にする。
func paint(k0: int, h0: int, k1: int, h1: int) -> void:
	var path := _drag_cells if _dragging else cells()
	if path.is_empty():
		return
	k0 = clampi(k0, 0, path.size() - 1)
	k1 = clampi(k1, 0, path.size() - 1)
	var step := 1
	for tool in editor.tools:
		if tool.key == KEY_H:
			step = tool.snap_step
			break
	if not _dragging:
		editor.begin_edit()
	for k in range(mini(k0, k1), maxi(k0, k1) + 1):
		var t := float(k - k0) / (k1 - k0) if k0 != k1 else 1.0
		editor.set_cell(path[k], "", HeightShapes.snap(lerpf(h0, h1, t), step), -1)
	if _dragging:
		editor.flush()
	else:
		editor.end_edit("断面で描く")
	queue_redraw()


# 他の窓へ移ってマウスの解放が届かない場合も、途中までの編集を閉じる。
func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		finish_drag()


# 地図を変更する範囲を最初の位置と目盛りで固定し、一筆を一件として記録する。
func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed and not _dragging:
			if not _plot().grow(0.5).has_point(event.position):
				return
			_drag_cells = cells()
			if _drag_cells.is_empty():
				return
			_drag_range = value_range()
			_dragging = true
			editor.begin_edit()
			_last_point = Vector2i(index_at(event.position.x), height_at(event.position.y))
			paint(_last_point.x, _last_point.y, _last_point.x, _last_point.y)
		elif not event.pressed and _dragging:
			if not event.canceled:
				_paint_to(event.position)
			finish_drag()
		accept_event()
	elif event is InputEventMouseMotion and _dragging:
		_paint_to(event.position)
		accept_event()


# 前の入力と今の入力の間を直線で埋める。
func _paint_to(pos: Vector2) -> void:
	var next := Vector2i(index_at(pos.x), height_at(pos.y))
	if next != _last_point:
		paint(_last_point.x, _last_point.y, next.x, next.y)
		_last_point = next


# 地図の道具と断面の窓が同時に編集履歴を書かないよう、描いている間だけ知らせる。
func is_dragging() -> bool:
	return _dragging


# ドラッグを閉じて、それまでの変更をまとめて履歴に残す。
func finish_drag() -> void:
	if _dragging:
		_dragging = false
		_drag_cells.clear()
		editor.end_edit("断面で描く")
		queue_redraw()


# 断面の説明と登れない段差の数を、操作の帯のすぐ下に示す。
func _caption() -> String:
	match line_mode:
		"column":
			return "縦の列 x = %d" % _col
		"line":
			if line_a == UNSET:
				return "線の始点を地図で選んでください"
			if line_b == UNSET:
				return "線 %s → 終点を地図で選んでください" % line_a
			return "線 %s → %s" % [line_a, line_b]
	return "横の列 y = %d" % _row


# 高さごとの目盛りに薄い補助線を引く。高さが大きい時も文字が重ならない間隔にする。
func _draw_scale(plot: Rect2, maximum: int, font: Font) -> void:
	var tick := maxi(10, ceili(maximum / 50.0) * 10)
	for h in range(0, maximum + 1, tick):
		var y := plot.end.y - plot.size.y * h / maximum
		draw_line(Vector2(plot.position.x, y), Vector2(plot.end.x, y), Color(1, 1, 1, 0.15))
		draw_string(font, Vector2(0, y + 4), str(h), HORIZONTAL_ALIGNMENT_RIGHT, plot.position.x - 8, 13)


# 地形・水面・守り・崖を同じ座標で重ねて描く。
func _draw() -> void:
	if editor == null or editor.map == null:
		return
	var plot := _plot()
	var font := get_theme_default_font()
	var path := cells()
	var values := heights()
	var cliffs := _steep_indices(values)
	var maximum := _drag_range.y if _dragging else _scale(values).y
	draw_string(font, Vector2(4, 53), _caption(), HORIZONTAL_ALIGNMENT_LEFT, -1, 16)
	draw_string(font, Vector2(0, 53), "登れない段差 %d か所" % cliffs.size(), HORIZONTAL_ALIGNMENT_RIGHT, plot.end.x, 16)
	draw_rect(plot, Color(0.075, 0.09, 0.11))
	_draw_scale(plot, maximum, font)
	if path.is_empty():
		return
	var column_width := plot.size.x / path.size()
	var unit_height := plot.size.y / maximum
	for k in path.size():
		var c := path[k]
		var x := plot.position.x + k * column_width
		var top := maxf(plot.position.y, plot.end.y - values[k] * unit_height)
		if editor.is_masked(c):
			draw_rect(Rect2(x, plot.position.y, column_width, plot.size.y), Color(0.35, 0.57, 1, 0.25))
		var terrain: Dictionary = editor.map.terrain_def(c)
		var color := Color(String(terrain.get("color", "#808080")))
		draw_rect(Rect2(x, top, column_width, plot.end.y - top), color)
		if not terrain.get("passable", true):
			draw_rect(Rect2(x, maxf(plot.position.y, top - 4), column_width, 4), Color(color, 0.55))
	for k in cliffs:
		var x := plot.position.x + (k + 1) * column_width
		var y0 := maxf(plot.position.y, plot.end.y - values[k] * unit_height)
		var y1 := maxf(plot.position.y, plot.end.y - values[k + 1] * unit_height)
		draw_line(Vector2(x, y0), Vector2(x, y1), Color.RED, 2)
	var marker := path.find(editor._hover)
	if marker >= 0:
		var x := plot.position.x + (marker + 0.5) * column_width
		draw_line(Vector2(x, plot.position.y), Vector2(x, plot.end.y), Color.WHITE)
	draw_string(font, Vector2(plot.position.x, plot.end.y + 16), "0", HORIZONTAL_ALIGNMENT_LEFT, -1, 13)
	draw_string(font, Vector2(plot.position.x, plot.end.y + 16), str(path.size() - 1), HORIZONTAL_ALIGNMENT_RIGHT, plot.size.x, 13)
