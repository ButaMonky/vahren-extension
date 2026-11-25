# 高さの編集で使う断面の窓。地図の横・縦の列、または指定した線を横から見る。
# 断面の計算は画面の部品から独立させ、地図への書き込みにはエディターの履歴と守りを使う。
extends Control

const Shapes := preload("shapes.gd")
const HeightShapes := preload("height_shapes.gd")
const SectionMath := preload("section_math.gd")
const CORNERS := [Vector2i.ZERO, Vector2i.RIGHT, Vector2i.ONE, Vector2i.DOWN]
const UNSET := Vector2i(-1, -1)

var editor
var line_mode := "row":
	set(value):
		if value != line_mode:
			finish_drag()
			_selected = UNSET
			line_mode = value
			queue_redraw()
var grip := "draw"
var radius := 5
var band_width := 0
var _selected := UNSET
var _hover_k := -1
var _action := ""
var _start_pos := Vector2.ZERO
var _start_k := 0
var _delta_h := 0
var _draw_targets := {}  # なぞった各番号の目標。幅を変えてもそれまでの線を再現する。
var _applied := {}      # 前回の適用先。半径や幅から外れたマスを開始時の高さに戻す。
var _band_key := []
var _strips := {}
var _height_tool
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
var _preview_settings := []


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
	bar.add_child(VSeparator.new())
	var grips := ButtonGroup.new()
	for item in [["draw", "なぞる"], ["pull", "引っぱる"], ["range", "選んで動かす"]]:
		var button := Button.new()
		button.text = item[1]
		button.toggle_mode = true
		button.button_group = grips
		button.button_pressed = grip == item[0]
		button.pressed.connect(_choose_grip.bind(item[0]))
		bar.add_child(button)
	_height_tool = editor.tools[editor._tool_numbers.tool_height]
	mouse_exited.connect(_leave_plot)


# つかみ方を替える前に今の一筆を閉じる。
func _choose_grip(next: String) -> void:
	finish_drag()
	grip = next
	queue_redraw()


# 断面から離れたら、押していないマウスの下見を閉じる。
func _leave_plot() -> void:
	_hover_k = -1
	queue_redraw()


# 断面の向きを変える。線のボタンは押すたびに端点を選び直せる。
func _choose_mode(next: String) -> void:
	finish_drag()
	line_mode = next
	_picking = next == "line"
	if _picking:
		_selected = UNSET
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
	_selected = UNSET
	_hover_k = -1
	_band_key.clear()
	_strips.clear()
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
	# 帯の別描画にも、効き方・守り・視点を含めた表示条件の切り替えを伝える。
	var settings := [grip, radius, band_width, _height_tool.falloff, editor.mask_enabled, editor.view_mode]
	if _revision != editor.revision or c != _last_hover or settings != _preview_settings:
		_revision = editor.revision
		_last_hover = c
		_preview_settings = settings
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


# 直接の呼び出しも、なぞる操作と同じ補間・帯・刻みを使う。
func paint(k0: int, h0: int, k1: int, h1: int) -> void:
	if not _dragging:
		_drag_cells = cells()
		if _drag_cells.is_empty(): return
		editor.begin_edit()
	_record_draw_span(k0, h0, k1, h1)
	_apply_changes(true)
	if not _dragging:
		_close_edit("断面で描く")
	queue_redraw()


# 離れた番号に移動したときも、間を直線で埋めて目標を覚える。
func _record_draw_span(k0: int, h0: int, k1: int, h1: int) -> void:
	k0 = clampi(k0, 0, _drag_cells.size() - 1)
	k1 = clampi(k1, 0, _drag_cells.size() - 1)
	for k in range(mini(k0, k1), maxi(k0, k1) + 1):
		var t := float(k - k0) / (k1 - k0) if k0 != k1 else 1.0
		_draw_targets[k] = lerpf(h0, h1, t)


# ひとつの断面と幅の割り当てを、連続した入力・下見で共有する。
func _bands(path: Array[Vector2i]) -> Dictionary:
	var signature := [path.front(), path.back(), band_width, _height_tool.falloff]
	if _band_key != signature:
		_band_key = signature
		_strips = SectionMath.band(path, band_width, _height_tool.falloff, editor.map)
	return _strips


# 今の一筆で変更済みなら履歴から、まだ触っていなければ地面から元の高さを取る。
func _original(c: Vector2i) -> int:
	var i: int = editor.map.idx(c)
	return editor._stroke[i][1] if editor._stroke.has(i) else editor.map.heights[i]


# 計算と下見で、断面上の各番号に同じ効き方を使う。
func _profile(n: int, center: int, amount: float) -> PackedFloat32Array:
	if grip == "draw" and _dragging:
		var weights := PackedFloat32Array()
		weights.resize(n)
		for k in _draw_targets: weights[k] = amount
		return weights
	if grip == "range" and _selected.x >= 0:
		return SectionMath.move_range(n, _selected.x, _selected.y, amount, radius, _height_tool.falloff)
	if grip == "pull":
		return SectionMath.pull(n, center, amount, radius, _height_tool.falloff)
	return SectionMath.pull(n, center, amount, 0, _height_tool.falloff)


# 毎回、元の高さから計算する。影響を外れたマスには丸め直さず元の値を書く。
func _apply_changes(drawing: bool) -> void:
	if not drawing and _delta_h == 0 and _applied.is_empty():
		queue_redraw()
		return
	var strips := _bands(_drag_cells)
	var deltas := {}
	if drawing:
		for k in _draw_targets:
			deltas[k] = _draw_targets[k] - _original(_drag_cells[k])
	else:
		var profile := _profile(_drag_cells.size(), _start_k, _delta_h)
		for k in profile.size():
			if profile[k] != 0.0: deltas[k] = profile[k]
	var next := {}
	for k in deltas:
		for pair in strips[_drag_cells[k]]:
			var c: Vector2i = pair[0]
			var base := _original(c)
			var change: float = deltas[k] * pair[1]
			# なぞった中心は高さの絶対指定なので、元と同じ値を指定しても刻みにそろえる。
			var h := base
			if change != 0.0 or (drawing and c == _drag_cells[k]):
				h = HeightShapes.snap(roundi(base + change), _height_tool.snap_step)
			if h != base: next[c] = h
	for c in _applied:
		if not next.has(c): editor.set_cell(c, "", _original(c), -1)
	for c in next:
		editor.set_cell(c, "", next[c], -1)
	_applied = next
	editor.flush()
	queue_redraw()


# 他の窓へ移ってマウスの解放が届かない場合も、途中までの編集を閉じる。
func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		finish_drag()


# 断面の上だけでホイールを受け取り、地図の倍率はそのまま保つ。
func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		if event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			if not _dragging and not _plot().has_point(event.position): return
			if event.pressed:
				var amount := 1 if event.button_index == MOUSE_BUTTON_WHEEL_UP else -1
				if event.shift_pressed:
					band_width = clampi(band_width + amount, 0, 32)
				elif grip != "draw":
					radius = clampi(radius + amount, 0, 64)
				if _dragging and _action in ["draw", "pull", "range"]:
					_apply_changes(_action == "draw")
				queue_redraw()
			accept_event()
			return
		if event.button_index != MOUSE_BUTTON_LEFT: return
		if event.pressed and not _dragging:
			if not _plot().grow(0.5).has_point(event.position): return
			_start_drag(event.position)
		elif not event.pressed and _dragging:
			if not event.canceled: _drag_to(event.position)
			finish_drag()
		accept_event()
	elif event is InputEventMouseMotion:
		if _dragging:
			_drag_to(event.position)
			accept_event()
		else:
			var next_k := index_at(event.position.x) if _plot().has_point(event.position) else -1
			if next_k != _hover_k:
				_hover_k = next_k
				queue_redraw()


# 地図の列・高さの目盛り・ドラッグの開始位置を固定する。
func _start_drag(pos: Vector2) -> void:
	_drag_cells = cells()
	if _drag_cells.is_empty(): return
	_drag_range = value_range()
	_dragging = true
	_start_pos = pos
	_start_k = index_at(pos.x)
	_hover_k = _start_k
	_last_point = Vector2i(_start_k, height_at(pos.y))
	_delta_h = 0
	_action = grip
	editor.begin_edit()
	if grip == "draw":
		paint(_start_k, _last_point.y, _start_k, _last_point.y)
	elif grip == "range":
		if _start_k >= _selected.x and _start_k <= _selected.y:
			_action = "decide"
		else:
			_action = "select"
			_selected = Vector2i(_start_k, _start_k)
	queue_redraw()


# 範囲の中でも横に引けば選び直し、上下に引けば選択全体を動かす。
func _drag_to(pos: Vector2) -> void:
	var k := index_at(pos.x)
	_hover_k = k
	if _action == "decide":
		var shift := pos - _start_pos
		if shift.length() < 2.0: return
		_action = "select" if absf(shift.x) > absf(shift.y) else "range"
	if _action == "select":
		_selected = Vector2i(mini(_start_k, k), maxi(_start_k, k))
		queue_redraw()
	elif _action == "draw":
		var next := Vector2i(k, height_at(pos.y))
		if next != _last_point:
			paint(_last_point.x, _last_point.y, next.x, next.y)
			_last_point = next
	else:
		var next_h := roundi((_start_pos.y - pos.y) * _drag_range.y / _plot().size.y)
		if _delta_h != next_h:
			_delta_h = next_h
			_apply_changes(false)


# 地図の道具と断面の窓が同時に履歴を書かないようにする。
func is_dragging() -> bool:
	return _dragging


# 選択だけの操作、元の高さへ戻した操作は記録を増やさない。
func _close_edit(label: String) -> void:
	for i in editor._stroke.keys():
		if editor.map.heights[i] == editor._stroke[i][1]: editor._stroke.erase(i)
	editor.end_edit(label)
	_drag_cells.clear()
	_applied.clear()
	_draw_targets.clear()


# 一筆を閉じ、次の操作には新しい地面の高さを使う。
func finish_drag() -> void:
	if _dragging:
		_dragging = false
		_close_edit("断面で動かす")
		_action = ""
		queue_redraw()


# つかんだ位置か、下見を表示する位置を断面の番号で返す。
func _preview_center() -> int:
	if _dragging: return _last_point.x if _action == "draw" else _start_k
	if grip == "range" and _selected.x >= 0: return _selected.x
	return _hover_k


# 斜め・真上とも同じマスを、地面に沿う半透明の色で示す。
func draw_map_influence(node: Node2D) -> void:
	if not is_visible_in_tree() or editor.map == null: return
	var center := _preview_center()
	if center < 0: return
	var path := _drag_cells if _dragging else cells()
	if path.is_empty(): return
	var strips := _bands(path)
	var weights := _profile(path.size(), center, 1.0)
	for k in weights.size():
		if weights[k] <= 0.0: continue
		for pair in strips[path[k]]:
			var c: Vector2i = pair[0]
			if editor.mask_enabled and editor.is_masked(c): continue
			var points := PackedVector2Array()
			var hs: PackedFloat32Array = editor.corners(c)
			for j in 4:
				var corner: Vector2i = c + CORNERS[j]
				points.append(editor.to_screen(corner.x, corner.y, hs[j]))
			var color := Color(0.28, 0.91, 0.85, 0.12 + 0.26 * weights[k] * float(pair[1]))
			node.draw_primitive(points, PackedColorArray([color]), PackedVector2Array())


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
	var caption := _caption() + "　幅 %d（Shift＋ホイール）" % band_width
	if grip != "draw": caption += "　半径 %d（ホイール）" % radius
	if grip == "range": caption += "　横に引いて範囲を選択・範囲内で上下に移動"
	draw_string(font, Vector2(4, 53), caption, HORIZONTAL_ALIGNMENT_LEFT, -1, 16)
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
	var center := _preview_center()
	if center >= 0:
		var weights := _profile(path.size(), center, 1.0)
		for k in weights.size():
			if weights[k] <= 0.0: continue
			var column := Rect2(plot.position.x + k * column_width, plot.position.y, column_width, plot.size.y)
			draw_rect(column, Color(0.28, 0.91, 0.85, 0.08 + 0.18 * weights[k]))
		if grip == "range" and _selected.x >= 0:
			var chosen := Rect2(plot.position.x + _selected.x * column_width, plot.position.y, (_selected.y - _selected.x + 1) * column_width, plot.size.y)
			draw_rect(chosen, Color(0.28, 0.91, 0.85), false, 2.0)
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
