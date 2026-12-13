# 時間制御編集の独立パネル。内部のキーは時間、値の順のまま扱う。
extends "res://scripts/editor/motion_ease_editor.gd"

signal context_requested

const LEVELS := [50, 75, 100, 125, 150, 200, 250, 300, 400, 500, 600, 800]


class TimeGraph extends CurveGraph:
	var level := 2
	var horizontal := true
	var offset := Vector2.ZERO
	var _right := false
	var _moving := false
	var _start := Vector2.ZERO
	var _initial := Vector2.ZERO

	func _init() -> void:
		super()
		clip_contents = true
		tooltip_text = "横は値、縦は時間。Ctrl＋ホイールで拡大・縮小、右ドラッグでスクロール"
		resized.connect(_limit)
		focus_exited.connect(_cancel_pan)

	func _extent() -> Vector2:
		var factor := float(LEVELS[level]) / 100.0
		return (size - Vector2(20, 20)).max(Vector2.ONE) * Vector2(factor, 1.0 if horizontal else factor)

	func _limit() -> void:
		var bound := ((_extent() - size + Vector2(20, 20)) / 2).max(Vector2.ZERO)
		offset = offset.clamp(-bound, bound)
		queue_redraw()

	func zoom(index: int, anchor: Vector2, x_only: bool) -> void:
		var local := (anchor - size / 2 - offset) / _extent()
		level = clampi(index, 0, LEVELS.size() - 1)
		horizontal = x_only
		offset = anchor - size / 2 - local * _extent()
		_limit()

	func _plot_rect() -> Rect2:
		var extent := _extent()
		return Rect2((size - extent) / 2 + offset, extent)

	func plot_position(p: Vector2) -> Vector2:
		var rect := _plot_rect()
		return rect.position + Vector2(p.y, 1.0 - p.x) * rect.size

	func _move_handle(point: Vector2) -> void:
		var rect := _plot_rect()
		var uv := ((point - rect.position) / rect.size).clamp(Vector2.ZERO, Vector2.ONE)
		ease.drag_to(_drag_handle, Vector2(1.0 - uv.y, uv.x))

	func _cancel_pan() -> void:
		_right = false
		_moving = false
		mouse_default_cursor_shape = Control.CURSOR_CROSS

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseButton:
			if event.ctrl_pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
				if event.pressed and not _right and _drag_handle < 0:
					zoom(level + (1 if event.button_index == MOUSE_BUTTON_WHEEL_UP else -1), event.position, horizontal)
				accept_event()
				return
			if event.button_index == MOUSE_BUTTON_RIGHT:
				if event.pressed and _drag_handle < 0:
					grab_focus()
					_right = true
					_start = event.position
					_initial = offset
				elif not event.pressed and _right:
					var click := not _moving
					_cancel_pan()
					if click:
						ease.context_requested.emit()
				accept_event()
				return
		if _right:
			if event is InputEventMouseMotion:
				if not (event.button_mask & MOUSE_BUTTON_MASK_RIGHT):
					_cancel_pan()
					return
				if _moving or event.position.distance_to(_start) >= 4:
					_moving = true
					mouse_default_cursor_shape = Control.CURSOR_DRAG
					offset = _initial + event.position - _start
					_limit()
			accept_event()
			return
		super._gui_input(event)

	func _draw() -> void:
		var rect := _plot_rect()
		var mid := rect.get_center()
		draw_rect(Rect2(Vector2.ZERO, size), Color("393939"))
		draw_rect(rect, Color("919191"), false, 1.5)
		draw_dashed_line(Vector2(mid.x, rect.position.y), Vector2(mid.x, rect.end.y), Color("646464"), 1, 4)
		draw_dashed_line(Vector2(rect.position.x, mid.y), Vector2(rect.end.x, mid.y), Color("646464"), 1, 4)
		var line := PackedVector2Array()
		var first := plot_position(Vector2.ZERO)
		var last := plot_position(Vector2.ONE)
		if ease._kind == "curve":
			var a := plot_position(ease.handle_at(0))
			var b := plot_position(ease.handle_at(1))
			for i in 129:
				line.append(first.bezier_interpolate(a, b, last, i / 128.0))
			for i in 2:
				var point := a if i == 0 else b
				draw_line(first if i == 0 else last, point, Color("bbbbbb"), 1.8, true)
				draw_circle(point, 3, Color("292929"), true, -1, true)
				draw_circle(point, 3, Color("89ee9b") if i == 0 else Color("fa8989"), false, 1.5, true)
		else:
			for i in 65:
				var t := i / 64.0
				if i == 64 and ease._kind == "step":
					line.append(plot_position(Vector2(1, 0)))
				line.append(plot_position(Vector2(t, Keys.ease_t(ease._kind, t, ease._handles))))
		draw_polyline(line, Color("bdbdbd"), 1, true)
		for p in [first, last]:
			draw_circle(p, 3.5, Color("bebebe"), true, -1, true)


func _make_graph() -> CurveGraph:
	return TimeGraph.new()


func zoom_menu() -> PopupMenu:
	var view := _graph as TimeGraph
	var menu := PopupMenu.new()
	menu.add_check_item("横方向のみ", 0)
	menu.set_item_checked(0, view.horizontal)
	for i in LEVELS.size():
		menu.add_radio_check_item("%d%%" % LEVELS[i], i + 1)
		menu.set_item_checked(i + 1, i == view.level)
	menu.id_pressed.connect(func(id: int):
		view.zoom(view.level if id == 0 else id - 1, view.size / 2, not view.horizontal if id == 0 else view.horizontal)
	)
	return menu
