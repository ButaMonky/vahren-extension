# 距離と高さの割合を表すカーブを、方眼の上の点で編集する窓。
# 点を動かす・増やす・消す・角に変える操作だけを受け持ち、結果を利用側に知らせる。
extends Control

signal changed

const SAMPLE_COUNT := 64
const HIT_RADIUS := 8.0

var shape: ShapeCurve:
	set(value):
		if shape != value:
			_drag_index = -1
		shape = value
		queue_redraw()

var _drag_index := -1
var _drag_offset := Vector2.ZERO
var _raw_previous:=Vector2.ZERO
var _filtered:=Vector2.ZERO


# 数字と端の点が窓から切れないように余白を確保する。
func _init() -> void:
	custom_minimum_size = Vector2(180, 140)
	mouse_filter = Control.MOUSE_FILTER_STOP
	clip_contents = true


# 上に高さの説明、下と左に目盛りを置く。
func _plot() -> Rect2:
	return Rect2(38, 28, maxf(1, size.x - 56), maxf(1, size.y - 58))


# カーブ上の座標を、左が基準、上が高さ1の窓内座標へ移す。
func to_view(p: Vector2) -> Vector2:
	var plot := _plot()
	return plot.position + Vector2(p.x, 1.0 - p.y) * plot.size


# 窓内の点をカーブの座標に戻す。
func from_view(v: Vector2) -> Vector2:
	var plot := _plot()
	var unit := (v - plot.position) / plot.size
	return Vector2(unit.x, 1.0 - unit.y)


# 0.25刻みの方眼と、0から1までの両軸を描く。
func _draw() -> void:
	var plot := _plot()
	var font := get_theme_default_font()
	var label := Color(0.78, 0.81, 0.85)
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.10, 0.11, 0.13))
	draw_rect(plot, Color(0.07, 0.08, 0.10))
	for i in 5:
		var value := i * 0.25
		var grid := Color(0.25, 0.27, 0.30)
		draw_line(to_view(Vector2(value, 0)), to_view(Vector2(value, 1)), grid)
		draw_line(to_view(Vector2(0, value)), to_view(Vector2(1, value)), grid)
	draw_string(font, Vector2(8, 18), "高さの割合", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, label)
	for i in 3:
		var value := i * 0.5
		var y := to_view(Vector2(0, value)).y + 4
		draw_string(font, Vector2(0, y), str(value), HORIZONTAL_ALIGNMENT_RIGHT, plot.position.x - 9, 12, label)
	var baseline := Vector2(plot.position.x, plot.end.y + 20)
	draw_string(font, baseline, "基準 0", HORIZONTAL_ALIGNMENT_LEFT, plot.size.x, 13, label)
	draw_string(font, baseline, "端 1", HORIZONTAL_ALIGNMENT_RIGHT, plot.size.x, 13, label)
	if shape == null:
		return
	var samples := PackedVector2Array()
	for i in SAMPLE_COUNT:
		var x := float(i) / (SAMPLE_COUNT - 1)
		samples.append(to_view(Vector2(x, shape.sample(x))))
	draw_polyline(samples, Color(0.42, 0.82, 0.79), 2.0, true)
	for i in shape.curve.point_count:
		var at := to_view(shape.curve.get_point_position(i))
		var fill := Color(1.0, 0.84, 0.50) if i == _drag_index else Color(0.91, 0.95, 0.96)
		if shape.curve.get_point_left_mode(i) == Curve.TANGENT_LINEAR:
			draw_rect(Rect2(at - Vector2(5, 5), Vector2(10, 10)), fill)
		else:
			draw_circle(at, 4.5, fill, true, -1.0, true)


# 8px以内で最も近い点を選ぶ。同じ場所なら手前に描いた点をつかむ。
func _hit_point(v: Vector2) -> int:
	var picked := -1
	var limit := HIT_RADIUS * HIT_RADIUS
	for i in shape.curve.point_count:
		var at := to_view(shape.curve.get_point_position(i))
		var distance := v.distance_squared_to(at)
		if distance <= limit:
			limit = distance
			picked = i
	return picked


# 地図や親の部品へクリックを通さず、操作が成立したときに変更を通知する。
func _gui_input(event: InputEvent) -> void:
	if shape == null:
		return
	if event is InputEventMouseMotion and _drag_index >= 0:
		_move_drag(event.position)
		accept_event()
		return
	if not event is InputEventMouseButton:
		return
	var mouse := event as InputEventMouseButton
	if mouse.button_index == MOUSE_BUTTON_LEFT and not mouse.pressed:
		if _drag_index >= 0:
			if not mouse.canceled:
				_move_drag(mouse.position)
			_drag_index = -1
			queue_redraw()
			accept_event()
		return
	if not mouse.pressed or _drag_index >= 0:
		return
	var index := _hit_point(mouse.position)
	var editor=find_editor()
	if index>=0 and editor!=null:editor.precision.pick(index)
	match mouse.button_index:
		MOUSE_BUTTON_LEFT:
			if index >= 0 and mouse.ctrl_pressed:
				var corner := shape.curve.get_point_left_mode(index) == Curve.TANGENT_LINEAR
				shape.set_corner(index, not corner)
				_notify_change()
			elif index >= 0:
				_drag_index = index
				_filtered=shape.curve.get_point_position(index);_raw_previous=_filtered
				_drag_offset = to_view(shape.curve.get_point_position(index)) - mouse.position
				queue_redraw()
			elif mouse.double_click and _plot().grow(0.5).has_point(mouse.position):
				var p := from_view(mouse.position)
				shape.add_point(p.x, p.y)
				_notify_change()
			accept_event()
		MOUSE_BUTTON_RIGHT:
			if index > 0 and index < shape.curve.point_count - 1:
				shape.remove_point(index)
				_notify_change()
			accept_event()


# 他の点を横切ると番号が変わるため、移動後の番号で同じ点を追い続ける。
func _move_drag(v: Vector2) -> void:
	var p := from_view(v + _drag_offset).clamp(Vector2.ZERO, Vector2.ONE)
	var ed=find_editor()
	if ed!=null:
		var old:Vector2=shape.curve.get_point_position(_drag_index)
		_filtered+=(p-_raw_previous)*(.1 if Input.is_key_pressed(KEY_SHIFT) or ed.precision.fine else 1.)
		_raw_previous=p;p=_filtered.clamp(Vector2.ZERO,Vector2.ONE)
		if not Input.is_key_pressed(KEY_CTRL) and not ed.precision.bypass:
			var scale:=Vector2(maxf(1,ed.tools[ed.tool_i].radius),maxf(1,absf(ed.tools[ed.tool_i].height)))
			var others:Array=[]
			for j in shape.curve.point_count:
				if j!=_drag_index:others.append(shape.curve.get_point_position(j)*scale)
			var adjusted:Vector2=ed.precision.snap(p*scale,old*scale,others,[],8.*scale.x/_plot().size.x,false)
			adjusted.y=ed.precision.snap_height(adjusted.y);p=adjusted/scale
	if _drag_index == 0:
		p.x = 0.0
	elif _drag_index == shape.curve.point_count - 1:
		p.x = 1.0
	if shape.curve.get_point_position(_drag_index).is_equal_approx(p):
		return
	shape.move_point(_drag_index, p.x, p.y)
	_drag_index = shape.last_moved_index
	_notify_change()


# 点を編集した後に表示と、このカーブを使う道具を更新する。
func _notify_change() -> void:
	queue_redraw()
	changed.emit()
	var ed=find_editor()
	if ed!=null:ed.precision.later()


# 別の窓や道具へ切り替わったら、離す入力が届かなくてもドラッグを閉じる。
func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_WINDOW_FOCUS_OUT or (what == NOTIFICATION_VISIBILITY_CHANGED and not is_visible_in_tree()):
		_drag_index = -1
		queue_redraw()

func find_editor():
	var node=get_parent()
	while node!=null and not node.has_method("screen_at_ground"):node=node.get_parent()
	return node
