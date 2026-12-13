# 標準タイトルバーを持たない別窓用。内容と重ならない四辺を確保する。
extends MarginContainer

const PANELS := ["scenes", "layer", "color", "curve", "text"]
var panel_id := ""
var edge := 0
var _dragging := false
var _moved := false
var _pending: Timer
var _direction := Vector2i.ZERO
var _origin := Vector2i.ZERO
var _before := Rect2i()


func setup_frame(id: String) -> void:
	if id not in PANELS:
		return
	panel_id = id
	if id in ["color", "curve"]:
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
		var button: MenuButton = get_child(0).targets
		if not button.disabled:
			button.show_popup()


func _cancel() -> void:
	if _pending:
		_pending.stop()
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
		return local.x < size.x - 2 * edge - 64
	var panel := get_child(0)
	var label: Label = panel._title if panel_id == "layer" else panel.title
	if not label.get_global_rect().has_point(point):
		return false
	return panel_id not in ["color", "curve"] or local.x < 22


func frame_input(event: InputEvent) -> bool:
	if panel_id.is_empty() or not event is InputEventMouse:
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
			# アイコンのダブルクリックで最大化するときにメニューを開かない。
			_pending.start(0.35)
		return captured
	_cancel()
	_direction = _edge_at(event.position)
	if _direction == Vector2i.ZERO:
		if not _caption_at(event.position):
			return false
		if event.double_click:
			win.set_frame_zoom(not win.maximized)
			return true
	if win.maximized and not _pending:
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
