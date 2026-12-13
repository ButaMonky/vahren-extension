# キーから次のキーまでの進み方を編集する。タイムラインの再生位置も曲線上に出せる。
# 取っ手を動かしている間は changed を送り、履歴の区切りはドラッグ全体で一回だけ通知する。
extends VBoxContainer

signal edit_started
signal changed(kind: String, handles: Array)
signal edit_finished

const Keys := preload("res://scripts/keyframes.gd")
const KINDS := ["linear", "in", "out", "inout", "step", "curve"]
const NAMES := ["等速", "ゆっくり始まる", "ゆっくり終わる", "両端がゆっくり", "瞬時切り替え", "ベジェ曲線"]
const DEFAULT_HANDLES := [0.25, 0.25, 0.75, 0.75]

var progress_source := Callable()
var _kind := "linear"
var _handles: Array = DEFAULT_HANDLES.duplicate()
var _progress := -1.0
var _preset: OptionButton
var _coordinates: GridContainer
var _fields: Array[SpinBox] = []
var _graph: CurveGraph
var _progress_label: Label
var _drag_changed := false


class CurveGraph extends Control:
	var ease
	var _drag_handle := -1

	func _init() -> void:
		custom_minimum_size = Vector2(138, 140)
		focus_mode = Control.FOCUS_ALL
		mouse_default_cursor_shape = Control.CURSOR_CROSS
		tooltip_text = "横は区間の時間、縦は進み具合です。ベジェ曲線の取っ手はドラッグや数値で調整できます"
		focus_exited.connect(_finish_drag)

	func _plot_rect() -> Rect2:
		return Rect2(Vector2(16, 12), (size - Vector2(32, 25)).max(Vector2.ONE))

	func plot_position(p: Vector2) -> Vector2:
		var rect := _plot_rect()
		return rect.position + Vector2(p.x, 1.0 - p.y) * rect.size

	func _draw() -> void:
		var rect := _plot_rect()
		var ink := get_theme_color("font_color", "Label")
		var border := Color(ink, 0.28)
		var accent := Color("#76c0df")
		draw_style_box(get_theme_stylebox("panel", "Panel"), Rect2(Vector2.ZERO, size))
		draw_rect(rect, border, false)
		for i in range(1, 4):
			var t := float(i) / 4.0
			draw_line(plot_position(Vector2(t, 0)), plot_position(Vector2(t, 1)), border)
			draw_line(plot_position(Vector2(0, t)), plot_position(Vector2(1, t)), border)
		var line := PackedVector2Array()
		for i in 65:
			var t := float(i) / 64.0
			if ease._kind == "step" and i == 64:
				line.append(plot_position(Vector2(1.0, 0.0)))
			line.append(plot_position(Vector2(t, Keys.ease_t(ease._kind, t, ease._handles))))
		draw_polyline(line, accent, 2.0, true)
		if ease._kind == "curve":
			for handle in 2:
				var point := plot_position(ease.handle_at(handle))
				draw_line(plot_position(Vector2.ONE * handle), point, Color(ink, 0.55), 1.0, true)
				draw_circle(point, 5.0, Color("#f0ce79"), true, -1.0, true)
		if ease._progress >= 0.0:
			var t: float = ease._progress
			var dial := plot_position(Vector2(t, Keys.ease_t(ease._kind, t, ease._handles)))
			draw_line(plot_position(Vector2(t, 0)), plot_position(Vector2(t, 1)), Color(ink, 0.65))
			draw_circle(dial, 3.5, ink, true, -1.0, true)

	func _gui_input(event: InputEvent) -> void:
		if ease._kind != "curve":
			return
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
			if not event.pressed and _drag_handle >= 0:
				_move_handle(event.position)
				_finish_drag()
				accept_event()
			elif event.pressed:
				var best := 13.0
				for handle in 2:
					var distance := plot_position(ease.handle_at(handle)).distance_to(event.position)
					if distance < best:
						best = distance
						_drag_handle = handle
				if _drag_handle >= 0:
					grab_focus()
					accept_event()
		elif event is InputEventMouseMotion and _drag_handle >= 0:
			_move_handle(event.position)
			accept_event()

	func _move_handle(position: Vector2) -> void:
		var rect := _plot_rect()
		var relative := ((position - rect.position) / rect.size).clamp(Vector2.ZERO, Vector2.ONE)
		ease.drag_to(_drag_handle, Vector2(relative.x, 1.0 - relative.y))

	func _finish_drag() -> void:
		if _drag_handle < 0:
			return
		_drag_handle = -1
		ease.finish_drag()


func _make_graph() -> CurveGraph:
	return CurveGraph.new()


func _ready() -> void:
	_preset = OptionButton.new()
	_preset.name = "MotionEasePreset"
	_preset.tooltip_text = "このキーから次のキーまでの変わり方"
	for i in KINDS.size():
		_preset.add_item(NAMES[i])
		_preset.set_item_metadata(i, KINDS[i])
	_preset.item_selected.connect(_select_preset)
	add_child(_preset)

	_graph = _make_graph()
	_graph.name = "MotionEaseGraph"
	_graph.ease = self
	add_child(_graph)
	_progress_label = Label.new()
	_progress_label.name = "MotionEaseProgress"
	add_child(_progress_label)

	_coordinates = GridContainer.new()
	_coordinates.columns = 2
	add_child(_coordinates)
	for i in 4:
		var caption := Label.new()
		caption.text = ["取っ手1 時間", "取っ手1 変化", "取っ手2 時間", "取っ手2 変化"][i]
		_coordinates.add_child(caption)
		var value := SpinBox.new()
		value.name = "MotionEaseHandle%d" % i
		value.min_value = 0.0
		value.max_value = 1.0
		value.step = 0.01
		value.tooltip_text = caption.text + "（0〜1）"
		value.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		value.value_changed.connect(_edit_coordinate.bind(i))
		_fields.append(value)
		_coordinates.add_child(value)
	_refresh()


# キーの選択や再読込では編集として通知しない。
func set_segment(kind: String, handles: Variant = null) -> void:
	finish_drag()
	_kind = kind if KINDS.has(kind) else "linear"
	_handles = DEFAULT_HANDLES.duplicate()
	if handles is Array and handles.size() == 4:
		for i in 4:
			var value = handles[i]
			if (value is float or value is int) and is_finite(float(value)):
				_handles[i] = clampf(float(value), 0.0, 1.0)
	_refresh()


# 選んだ区間に再生位置がないときは負の値を渡し、目印を隠す。
func set_progress(t: float) -> void:
	var next := -1.0 if t < 0.0 or t > 1.0 else t
	if not is_equal_approx(_progress, next):
		_progress = next
		_refresh_graph()


func _process(_delta: float) -> void:
	if progress_source.is_valid():
		set_progress(float(progress_source.call()))


func handle_at(index: int) -> Vector2:
	return Vector2(_handles[index * 2], _handles[index * 2 + 1])


func drag_to(index: int, point: Vector2) -> void:
	if handle_at(index).is_equal_approx(point):
		return
	if not _drag_changed:
		_drag_changed = true
		edit_started.emit()
	_handles[index * 2] = point.x
	_handles[index * 2 + 1] = point.y
	_notify_changed()


func finish_drag() -> void:
	if _drag_changed:
		_drag_changed = false
		edit_finished.emit()


func _select_preset(index: int) -> void:
	if _kind == KINDS[index]:
		return
	finish_drag()
	edit_started.emit()
	_kind = KINDS[index]
	_notify_changed()
	edit_finished.emit()


func _edit_coordinate(value: float, index: int) -> void:
	if is_equal_approx(_handles[index], value):
		return
	finish_drag()
	edit_started.emit()
	_handles[index] = value
	_notify_changed()
	edit_finished.emit()


func _notify_changed() -> void:
	_refresh()
	changed.emit(_kind, _handles.duplicate() if _kind == "curve" else [])


func _refresh() -> void:
	if _preset == null:
		return
	_preset.select(KINDS.find(_kind))
	_coordinates.visible = _kind == "curve"
	for i in _fields.size():
		_fields[i].set_value_no_signal(_handles[i])
	_refresh_graph()


func _refresh_graph() -> void:
	if _graph == null:
		return
	_progress_label.text = "横は時間・縦は進み具合" if _progress < 0.0 else "時間 %d%% → 進み具合 %d%%" % [
		roundi(_progress * 100.0), roundi(Keys.ease_t(_kind, _progress, _handles) * 100.0)]
	_graph.queue_redraw()
