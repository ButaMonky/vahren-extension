# 再生位置とキーを表示する。目盛りをドラッグして、その場で絵を確認できる。
extends Control

const LABEL_SPACE := 122.0
const RULER := 25.0
const ROW := 23.0
const LANES := {"x": "位置 X", "y": "位置 Y", "rotation": "回転", "scale_x": "拡大 X", "scale_y": "拡大 Y", "extension": "槍の伸び"}
const FRAME_SECONDS := 1.0 / 30.0
const WHEEL_ZOOM := 1.5
const WHEEL_PAN := 0.15
const DRAG_DISTANCE := 4.0
const KEY_COLOR := Color("#78d9dc")
const ACTIVE_COLOR := Color("#f7c87b")
const SELECTION_COLOR := Color("#c2a3ff")
const BLOCKED_COLOR := Color("#ff7979")

enum Gesture { NONE, SEEK, MOVE, BOX, PAN }

var maker
var _view_clip := ""
var _view_start := 0.0
var _view_span := 1.0
var _show_all := true
var _gesture := Gesture.NONE
var _press := Vector2.ZERO
var _pointer := Vector2.ZERO
var _pressed_lane := ""
var _pressed_key := -1
var _moved := false
var _move_delta := 0.0
var _move_valid := false


func _ready() -> void:
	custom_minimum_size.y = RULER + LANES.size() * ROW + 4
	mouse_default_cursor_shape = CURSOR_POINTING_HAND
	tooltip_text = "Ctrl＋ホイールでマウス位置を中心に拡大・縮小。ホイールまたは中央ボタンのドラッグで横移動。\nShift＋クリックで選択を追加・解除。Shift＋空白ドラッグで枠選択。選んだキーはドラッグでまとめて移動できます。目盛りや空白をドラッグすると再生位置が変わります。"
	visibility_changed.connect(_reset_gesture)
	var graph_button := Button.new()
	graph_button.name = "MotionValueGraphButton"
	graph_button.text = "値グラフ…"
	graph_button.tooltip_text = "選択した項目の時間と値をグラフで編集します。"
	graph_button.flat = true
	graph_button.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
	graph_button.add_theme_font_size_override("font_size", 13)
	graph_button.pressed.connect(_open_value_graph)
	add_child(graph_button)
	graph_button.size = Vector2(LABEL_SPACE, RULER)


func _open_value_graph() -> void:
	if maker == null or maker.draft.is_empty():
		return
	var graph := preload("res://scripts/editor/motion_value_graph.gd").new()
	graph.name = "MotionValueGraph"
	maker.add_child(graph)
	graph.open_for(maker)


func _width() -> float:
	return maxf(1.0, size.x - LABEL_SPACE - 18.0)


# クリップの切り替えや長さの編集に合わせて、表示範囲を収める。
func _sync_view() -> float:
	if maker == null or maker.draft.is_empty():
		return 0.0
	var duration: float = maker.length_seconds()
	if _view_clip != maker.clip_id:
		_view_clip = maker.clip_id
		_show_all = true
	if _show_all or _view_span >= duration:
		_view_start = 0.0
		_view_span = duration
		_show_all = true
	else:
		_view_start = clampf(_view_start, 0.0, duration - _view_span)
	return duration


# 現在見えている始点と終点を秒で返す。
func visible_interval() -> Vector2:
	if _sync_view() <= 0.0:
		return Vector2.ZERO
	return Vector2(_view_start, _view_start + _view_span)


# 指定した横位置の時刻を保ちながら拡大する。1 未満の倍率なら縮小する。
func zoom_view(factor: float, anchor_ratio: float = 0.5) -> void:
	var duration := _sync_view()
	if duration <= 0.0 or factor <= 0.0:
		return
	var span := clampf(_view_span / factor, minf(FRAME_SECONDS, duration), duration)
	var anchor := clampf(anchor_ratio, 0.0, 1.0)
	_view_start = clampf(_view_start + (_view_span - span) * anchor, 0.0, duration - span)
	_view_span = span
	_show_all = span >= duration
	queue_redraw()


# 表示幅を単位に横移動する。正の値で後の時刻へ進む。
func pan_view(fraction: float) -> void:
	var duration := _sync_view()
	if duration > 0.0:
		_view_start = clampf(_view_start + fraction * _view_span, 0.0, duration - _view_span)
		queue_redraw()


# 表示をクリップ全体に戻す。
func reset_view() -> void:
	_show_all = true
	_sync_view()
	_reset_gesture()


# 画面外のキーや再生線はラベル欄にも描かない。
func _time_visible(time: float) -> bool:
	return time >= _view_start - 0.000000001 and time <= _view_start + _view_span + 0.000000001


# 更新済みの表示範囲をもとに時刻をピクセルへ変える。
func _ruler_x(time: float) -> float:
	return LABEL_SPACE + (time - _view_start) / _view_span * _width()


# 入力や試験からも、現在のクリップの時刻を画面座標へ変換できる。
func _x(time: float) -> float:
	if _sync_view() <= 0.0:
		return LABEL_SPACE
	return _ruler_x(time)


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color("#171f2a"))
	if maker == null or maker.draft.is_empty():
		return
	var font := get_theme_default_font()
	var duration := _sync_view()
	var divisions := clampi(int(size.x / 110.0), 2, 12)
	for tick in range(divisions + 1):
		var time := _view_start + _view_span * float(tick) / divisions
		var x := _ruler_x(time)
		draw_line(Vector2(x, RULER), Vector2(x, size.y), Color("#364454"))
		var label := "%.3f" % time if _view_span / divisions < 0.01 else "%.2f" % time
		var label_width := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x
		draw_string(font, Vector2(minf(x + 3, size.x - label_width - 2), 17), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color("#b5c2d3"))
	if maker.preview_loop:
		var start_x := _ruler_x(maxf(maker.preview_start, _view_start))
		var end_x := _ruler_x(minf(maker.preview_end, _view_start + _view_span))
		if end_x >= start_x:
			draw_line(Vector2(start_x, RULER - 3), Vector2(end_x, RULER - 3), Color(SELECTION_COLOR, 0.7), 3.0)
		for boundary: float in [maker.preview_start, maker.preview_end]:
			if _time_visible(boundary):
				var x := _ruler_x(boundary)
				draw_line(Vector2(x, RULER - 8), Vector2(x, RULER), SELECTION_COLOR, 2.0)
	var ghosts: Array[Vector2] = []
	var row := 0
	for lane: String in LANES:
		var y := RULER + row * ROW
		if lane == maker.property:
			draw_rect(Rect2(0, y, size.x, ROW), Color("#243b50"))
		draw_string(font, Vector2(12, y + 16), LANES[lane], HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color("#d9e7f7"))
		var keys: Array = maker.lane_keys(lane)
		for index in keys.size():
			var time: float = keys[index][0]
			var center := Vector2(_ruler_x(time), y + ROW / 2)
			var chosen: bool = maker.key_is_selected(lane, index)
			var color := SELECTION_COLOR if chosen else KEY_COLOR
			if lane == maker.property and index == maker.key_index:
				color = ACTIVE_COLOR
			if _time_visible(time):
				_draw_diamond(center, color)
			if chosen and _gesture == Gesture.MOVE and _moved:
				var position := clampf(time + _move_delta, 0.0, duration)
				if _time_visible(position):
					ghosts.append(Vector2(_ruler_x(position), center.y))
		draw_line(Vector2(0, y + ROW), Vector2(size.x, y + ROW), Color("#2e3948"))
		row += 1
	for point: Vector2 in ghosts:
		_draw_diamond(point, Color(SELECTION_COLOR if _move_valid else BLOCKED_COLOR, 0.75))
	if _gesture == Gesture.BOX and _moved:
		var box := _selection_box()
		draw_rect(box, Color(SELECTION_COLOR, 0.16))
		draw_rect(box, SELECTION_COLOR, false, 1.0)
	if _time_visible(maker.playhead):
		var cursor := _ruler_x(maker.playhead)
		draw_line(Vector2(cursor, 19), Vector2(cursor, size.y), Color("#ff9979"), 2.0)


func _draw_diamond(center: Vector2, color: Color) -> void:
	draw_colored_polygon(PackedVector2Array([center + Vector2(0, -6), center + Vector2(6, 0),
		center + Vector2(0, 6), center + Vector2(-6, 0)]), color)


func _seek_at(x: float) -> void:
	var ratio := clampf((x - LABEL_SPACE) / _width(), 0.0, 1.0)
	maker.seek(_view_start + ratio * _view_span)


func _gui_input(event: InputEvent) -> void:
	if _sync_view() <= 0.0:
		return
	if event is InputEventMouseButton and event.button_index in [
		MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN, MOUSE_BUTTON_WHEEL_LEFT, MOUSE_BUTTON_WHEEL_RIGHT]:
		if event.pressed and _gesture == Gesture.NONE:
			var amount: float = event.factor if event.factor > 0.0 else 1.0
			if event.button_index in [MOUSE_BUTTON_WHEEL_DOWN, MOUSE_BUTTON_WHEEL_RIGHT]:
				amount = -amount
			if event.ctrl_pressed or event.meta_pressed:
				zoom_view(pow(WHEEL_ZOOM, amount), (event.position.x - LABEL_SPACE) / _width())
			else:
				pan_view(-amount * WHEEL_PAN)
		accept_event()
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_MIDDLE:
		if event.pressed and _gesture == Gesture.NONE:
			_pointer = event.position
			_gesture = Gesture.PAN
			mouse_default_cursor_shape = CURSOR_DRAG
		elif not event.pressed and _gesture == Gesture.PAN:
			_finish_gesture(event.position)
		accept_event()
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if _gesture == Gesture.PAN:
			return
		if event.pressed:
			if event.alt_pressed or event.ctrl_pressed or event.meta_pressed:
				return
			_begin_gesture(event.position, event.shift_pressed)
		elif _gesture != Gesture.NONE:
			_finish_gesture(event.position)
		else:
			return
		accept_event()
	elif event is InputEventMouseMotion and _gesture != Gesture.NONE:
		_update_gesture(event.position)
		accept_event()


# 選んだキーを押した時点では、移動か単独選択かをまだ決めない。
func _begin_gesture(point: Vector2, extend: bool) -> void:
	_reset_gesture()
	maker.pause()
	_press = point
	_pointer = point
	var row := floori((point.y - RULER) / ROW)
	if row >= 0 and row < LANES.size():
		var lane: String = LANES.keys()[row]
		if point.x < LABEL_SPACE:
			maker.select_property(lane)
			return
		var index := _key_at(lane, point.x)
		if index >= 0:
			if extend:
				maker.select_key(lane, index, true)
				queue_redraw()
			else:
				_pressed_lane = lane
				_pressed_key = index
				_gesture = Gesture.MOVE
			return
		if extend:
			_gesture = Gesture.BOX
			mouse_default_cursor_shape = CURSOR_CROSS
			return
	_gesture = Gesture.SEEK
	_seek_at(point.x)


# 表示上でキーが近いときも、押した位置にいちばん近いキーを選ぶ。
func _key_at(lane: String, x: float) -> int:
	var keys: Array = maker.lane_keys(lane)
	var nearest := -1
	var distance := 7.0
	for index in keys.size():
		var time: float = keys[index][0]
		if not _time_visible(time):
			continue
		var offset := absf(_ruler_x(time) - x)
		if offset <= distance and (nearest < 0 or offset < distance):
			nearest = index
			distance = offset
	return nearest


# 移動中は候補だけを描き、元のキーや再生位置は変えない。
func _update_gesture(point: Vector2) -> void:
	var last := _pointer
	_pointer = point
	match _gesture:
		Gesture.PAN:
			pan_view((last.x - point.x) / _width())
		Gesture.SEEK:
			if last.x != point.x:
				_seek_at(point.x)
		Gesture.MOVE:
			var dx := point.x - _press.x
			if not _moved:
				if absf(dx) < DRAG_DISTANCE:
					return
				_moved = true
				if not maker.key_is_selected(_pressed_lane, _pressed_key):
					maker.select_key(_pressed_lane, _pressed_key)
				mouse_default_cursor_shape = CURSOR_HSIZE
			var delta := dx / _width() * _view_span
			if delta != _move_delta:
				_move_delta = delta
				_move_valid = maker.can_move_selected_keys(delta)
			queue_redraw()
		Gesture.BOX:
			_moved = _moved or _press.distance_to(point) >= DRAG_DISTANCE
			queue_redraw()


# 放した時点で一度だけ検査し、赤い候補ならその理由を編集画面に知らせる。
func _finish_gesture(point: Vector2) -> void:
	_update_gesture(point)
	match _gesture:
		Gesture.MOVE:
			if not _moved:
				maker.select_key(_pressed_lane, _pressed_key)
			else:
				maker.move_selected_keys(_move_delta)
		Gesture.BOX:
			if _moved:
				var picks := _keys_in_box(_selection_box())
				maker.select_key_box(picks, true)
	_reset_gesture()


func _selection_box() -> Rect2:
	var corner := Vector2(LABEL_SPACE, RULER)
	var end := Vector2(LABEL_SPACE + _width(), RULER + LANES.size() * ROW)
	var start := _press.clamp(corner, end)
	return Rect2(start, _pointer.clamp(corner, end) - start).abs()


func _keys_in_box(rect: Rect2) -> Array:
	var picks: Array = []
	var box := rect.grow(0.5)
	var row := 0
	for lane: String in LANES:
		var y := RULER + (row + 0.5) * ROW
		var keys: Array = maker.lane_keys(lane)
		for index in keys.size():
			var time: float = keys[index][0]
			if _time_visible(time) and box.has_point(Vector2(_ruler_x(time), y)):
				picks.append([lane, index])
		row += 1
	return picks


func _reset_gesture() -> void:
	_gesture = Gesture.NONE
	_pressed_lane = ""
	_pressed_key = -1
	_moved = false
	_move_delta = 0.0
	_move_valid = false
	mouse_default_cursor_shape = CURSOR_POINTING_HAND
	queue_redraw()
