# 標準タイトルバーを持たない別窓用。内容と重ならない四辺を確保する。
extends MarginContainer

const PANELS := ["scenes", "layer", "color", "curve", "text"]
var panel_id := ""
var edge := 0
var _dragging := false
var _moved := false
const WindowMenu := preload("cutscene_window_menu.gd")
signal integrate_requested
var _pending: Timer
var _operation := -1
var _offset := Vector2i.ZERO
var _direction := Vector2i.ZERO
var _origin := Vector2i.ZERO
var _before := Rect2i()


func setup_frame(id: String) -> void:
	if id not in PANELS:
		return
	panel_id = id
	if id in ["color", "curve", "scenes"]:
		_pending = Timer.new()
		_pending.one_shot = true
		_pending.timeout.connect(_open_targets)
		add_child(_pending, false, Node.INTERNAL_MODE_BACK)

	var win := get_window()
	win.focus_exited.connect(_cancel)
	win.visibility_changed.connect(_cancel)
	win.dpi_changed.connect(_update_edges)
	win.size_changed.connect(_update_edges)
	_update_edges()


func _update_edges() -> void:
	var win := get_window()
	if win == null:
		return
	var dpi := DisplayServer.screen_get_dpi(win.current_screen)
	var width := 0 if win.maximized else maxi(1, roundi(dpi * 10.0 / 144.0))
	if width == edge:
		return
	edge = width
	for side in ["left", "top", "right", "bottom"]:
		add_theme_constant_override("margin_" + side, edge)
	queue_redraw()


func _draw() -> void:
	if edge > 0:
		draw_rect(Rect2(Vector2.ZERO, size), Color("393939"))
		draw_rect(Rect2(Vector2.ZERO, size), Color("585858"), false, 1)


func _open_targets() -> void:
	if is_visible_in_tree() and get_child_count() > 0:
		if panel_id == "scenes":
			get_child(0)._open_labels()
			return
		var button: MenuButton = get_child(0).targets
		if not button.disabled:
			button.show_popup()


func _cancel() -> void:
	if _pending:
		_pending.stop()
	_operation = -1
	_dragging = false
	mouse_default_cursor_shape = CURSOR_ARROW


func _edge_at(point: Vector2) -> Vector2i:
	if not Rect2(Vector2.ZERO, size).has_point(point):
		return Vector2i.ZERO
	var x := int(point.x >= size.x - edge) - int(point.x < edge)
	var y := int(point.y >= size.y - edge) - int(point.y < edge)
	return Vector2i(x, y)


func _cursor(dir: Vector2i) -> CursorShape:
	if dir.x and dir.y:
		return CURSOR_FDIAGSIZE if dir.x == dir.y else CURSOR_BDIAGSIZE
	if dir.x:
		return CURSOR_HSIZE
	return CURSOR_VSIZE if dir.y else CURSOR_ARROW


# 対象選択や閉じるボタン等に重ならない見出しを移動に使う。
func _caption_at(point: Vector2) -> bool:
	var local := point - Vector2.ONE * edge
	if local.y < 0 or local.y >= 23 or local.x < 0:
		return false
	if panel_id == "scenes":
		return local.x < size.x - 2 * edge - 69
	var panel := get_child(0)
	var label: Label = panel._title if panel_id == "layer" else panel.title
	return label.get_global_rect().has_point(point)


func frame_input(event: InputEvent) -> bool:
	if panel_id.is_empty():
		return false
	if _operation >= 0:
		return _operate(event)
	if not event is InputEventMouse:
		return false
	var win := get_window()
	if event is InputEventMouseMotion:
		if _dragging and not event.button_mask & MOUSE_BUTTON_MASK_LEFT:
			_cancel()
		if not _dragging:
			mouse_default_cursor_shape = _cursor(_edge_at(event.position))
			return false
		var delta := win.position + Vector2i(event.position) - _origin
		if not _moved and _direction == Vector2i.ZERO and delta.length_squared() < 16:
			return true
		_moved = true
		if not win.maximized:
			_move(win, delta)
		return true
	if not event is InputEventMouseButton:
		return false
	if event.button_index != MOUSE_BUTTON_LEFT:
		if event.pressed:
			_cancel()
		return false
	if not event.pressed:
		var captured := _dragging
		_cancel()
		if captured and not _moved and _direction == Vector2i.ZERO and _pending:
			_pending.start(0.35)
		return captured
	_cancel()
	_direction = _edge_at(event.position)
	if _direction == Vector2i.ZERO:
		if Rect2(edge, edge, 20, 22).has_point(event.position):
			var menu := WindowMenu.new()
			menu.id_pressed.connect(_command, CONNECT_DEFERRED)
			menu.open_at(win, edge)
			return true
		if not _caption_at(event.position):
			return false
		if event.double_click:
			win.set_frame_zoom(not win.maximized)
			return true
	if win.maximized and panel_id not in ["color", "curve", "scenes"]:
		return false
	_before = Rect2i(win.position, win.size)
	_origin = win.position + Vector2i(event.position)
	_moved = false
	_dragging = true
	return true


# 上辺・左辺で最小寸法に達しても反対側を動かさない。
func _move(win: Window, delta: Vector2i) -> void:
	if _direction == Vector2i.ZERO:
		win.position = _before.position + delta
		return
	var minimum := win.min_size.max(Vector2i(get_combined_minimum_size().ceil()))
	win.size = (_before.size + delta * _direction).max(minimum)
	var pos := _before.position
	if _direction.x < 0:
		pos.x = _before.end.x - win.size.x
	if _direction.y < 0:
		pos.y = _before.end.y - win.size.y
	win.position = pos


func _command(id: int) -> void:
	var win := get_window()
	match id:
		WindowMenu.INTEGRATE: integrate_requested.emit()
		WindowMenu.RESTORE: win.set_frame_zoom(false)
		WindowMenu.MAXIMIZE: win.set_frame_zoom(true)
		WindowMenu.MINIMIZE: win.mode = Window.MODE_MINIMIZED
		WindowMenu.CLOSE: win.close_requested.emit()
		WindowMenu.MOVE, WindowMenu.RESIZE:
			_before = Rect2i(win.position, win.size)
			_direction = Vector2i.ZERO
			_offset = Vector2i.ZERO
			_operation = id


# メニューからは矢印またはマウスで操作し、Enter・クリックで確定、Escで戻す。
func _operate(event: InputEvent) -> bool:
	var win := get_window()
	var step := Vector2i.ZERO
	if event is InputEventKey and event.pressed:
		match event.keycode:
			KEY_ESCAPE:
				win.size = _before.size
				win.position = _before.position
				_cancel()
				return true
			KEY_ENTER, KEY_KP_ENTER:
				_cancel()
				return true
			KEY_LEFT: step = Vector2i.LEFT
			KEY_RIGHT: step = Vector2i.RIGHT
			KEY_UP: step = Vector2i.UP
			KEY_DOWN: step = Vector2i.DOWN
		step *= 1 if event.shift_pressed else 8
	elif event is InputEventMouseMotion:
		step = Vector2i(event.relative)
	elif event is InputEventMouseButton and event.pressed:
		_cancel()
		return true
	if step != Vector2i.ZERO:
		if _operation == WindowMenu.RESIZE and _direction == Vector2i.ZERO:
			_direction = step.sign()
		_offset += step
		_move(win, _offset)
	return true
