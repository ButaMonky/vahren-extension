# レイヤー編集の上下矢印とつまみ。移動量は既存のスクロール容器と共有する。
extends Control

const END := 20.0
const INK := Color("606060")
var scroll: ScrollContainer
var line: Variant
var _drag := false
var _offset := 0.0
var _press_y := 0.0
var _press_scroll := 0
var _direction := 0
var _repeat := Timer.new()


func setup(view: ScrollContainer, timeline: Control) -> void:
	name = &"StoryLayerScrollBar"
	custom_minimum_size.x = END
	scroll = view
	line = timeline
	var source := scroll.get_v_scroll_bar()
	source.changed.connect(queue_redraw)
	source.value_changed.connect(queue_redraw.unbind(1))
	_repeat.one_shot = true
	add_child(_repeat)
	_repeat.timeout.connect(_step)
	visibility_changed.connect(_release)


func _enter_tree() -> void:
	get_window().focus_exited.connect(_release)


func _exit_tree() -> void:
	_release()
	get_window().focus_exited.disconnect(_release)


func _release() -> void:
	_drag = false
	_direction = 0
	_repeat.stop()


func _limit() -> float:
	var source := scroll.get_v_scroll_bar()
	var limit := maxf(0, source.max_value - source.page)
	return minf(limit, line._vertical_end) if line._vertical_end >= 0 else limit


func _thumb() -> Rect2:
	var length := maxf(1, size.y - END * 2)
	var page := maxf(1, scroll.size.y - line.HEADER)
	var limit := _limit()
	var grip := clampf(length * page / (page + limit), 6, length)
	var ratio := scroll.scroll_vertical / limit if limit > 0 else 0.0
	return Rect2(4, END + (length - grip) * ratio, 12, grip)


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color("202020"))
	for side in [-1, 1]:
		var y := 5.0 if side < 0 else size.y - 5.0
		draw_colored_polygon(PackedVector2Array([Vector2(10, y), Vector2(3, y - side * 9), Vector2(17, y - side * 9)]), INK)
	draw_rect(_thumb(), INK)


func _step(first := false) -> void:
	var before := scroll.scroll_vertical
	scroll.scroll_vertical += roundi(_direction * line.row_height)
	if scroll.scroll_vertical != before:
		_repeat.start(0.52 if first else 0.033)


# つまみの移動を行の境界にそろえる。
func _slide(y: float) -> void:
	if is_equal_approx(y, _press_y):
		scroll.scroll_vertical = _press_scroll
		return
	var travel := size.y - END * 2 - _thumb().size.y
	if travel <= 0:
		return
	var ratio := clampf((y - END - _offset) / travel, 0, 1)
	var at := ratio * _limit()
	scroll.scroll_vertical = roundi(_limit() if ratio >= 1 else snappedf(at, line.row_height))


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and _drag:
		_slide(event.position.y)
	elif event is InputEventMouseButton:
		var y: float = event.position.y
		var thumb := _thumb()
		if event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			if event.pressed:
				scroll.scroll_vertical += roundi(line.row_height * (-1 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1))
		elif event.button_index != MOUSE_BUTTON_LEFT:
			return
		elif not event.pressed:
			if _drag:
				_slide(y)
			_release()
		elif y < END or y >= size.y - END:
			_direction = -1 if y < END else 1
			_step(true)
		elif y >= thumb.position.y and y < thumb.end.y:
			_drag = true
			_press_y = y
			_press_scroll = scroll.scroll_vertical
			_offset = y - thumb.position.y
		else:
			var rows := maxi(1, floori((scroll.size.y - line.HEADER) / line.row_height))
			scroll.scroll_vertical += roundi(rows * line.row_height * (-1 if y < thumb.position.y else 1))
	else:
		return
	accept_event()
