# 高さの編集で使う断面の窓。地図の横・縦の列、または指定した線を横から見る。
# 断面の計算は画面の部品から独立させ、地図への書き込みにはエディターの履歴と守りを使う。
extends Control

const Shapes := preload("shapes.gd")
const HeightShapes := preload("height_shapes.gd")
const SectionMath := preload("section_math.gd")
const CORNERS := [Vector2i.ZERO, Vector2i.RIGHT, Vector2i.ONE, Vector2i.DOWN]
const UNSET := Vector2i(-1, -1)
const SECTION_COLOR := Color(1, 0.85, 0.2)
const RANGE_COLOR := Color(0.28, 0.91, 0.85)
const NEIGHBORS := [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]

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
var band_blur := -1.0
var band_curve=preload("repeat_curve.gd").new()
var point_relative := false
var profile_curve=preload("repeat_curve.gd").new()
var profile_relative:=false
var profile_initialized:=false

func move_through(c:Vector2i) -> void:
	if line_mode=="row": _row=c.y
	elif line_mode=="column": _col=c.x
	else:
		if line_a==UNSET or line_b==UNSET: return
		var path:=cells()
		var nearest:=path[0]
		for cell in path:
			if cell.distance_squared_to(c)<nearest.distance_squared_to(c):nearest=cell
		var delta:=c-nearest
		var size:=Vector2i(editor.map.width,editor.map.height)
		# 平行移動で外へ出た端は、移動した直線上で切り詰める。
		for cell in path:
			if Rect2i(Vector2i.ZERO,size).has_point(cell+delta):
				line_a=cell+delta;break
		for i in range(path.size()-1,-1,-1):
			if Rect2i(Vector2i.ZERO,size).has_point(path[i]+delta):
				line_b=path[i]+delta;break
	_sync_coordinates()
	_geometry_key=[]
	queue_redraw()

func section_options() -> void:
	var dialog:=AcceptDialog.new()
	dialog.title="断面の幅と高さ"
	var column:=VBoxContainer.new()
	dialog.add_child(column)
	var w:SpinBox=editor._spin(0,32,band_width)
	var b:SpinBox=editor._spin(0,band_width,band_width if band_blur<0 else mini(band_width,band_blur))
	b.step=0.1
	b.value=band_width if band_blur<0 else minf(band_width,band_blur)
	w.prefix="幅"; b.prefix="ぼかし"
	column.add_child(w);column.add_child(b)
	w.value_changed.connect(func(v):band_width=int(v);b.max_value=v;queue_redraw())
	b.value_changed.connect(func(v):band_blur=v;queue_redraw())
	var mode:=OptionButton.new()
	mode.add_item("絶対（〔高度〕／基準からの差）");mode.add_item("相対（今の高さに足す）")
	mode.select(int(point_relative));column.add_child(mode)
	mode.item_selected.connect(func(i):point_relative=bool(i))
	var chart=preload("curve_editor.gd").new()
	chart.curve=band_curve
	column.add_child(chart)
	chart.changed.connect(func():
		if band_blur < 0: band_blur = band_width
		_band_key = []
		_geometry_key = []
		queue_redraw()
	)
	add_child(dialog)
	dialog.visibility_changed.connect(func():if not dialog.visible:dialog.queue_free())
	dialog.popup_centered()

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
var locked := false  # 以前の地図タブの状態との互換用。断面の位置は常に手動で決める。
var line_a := UNSET
var line_b := UNSET
var _row := 0
var opened_once := false  # 一度開いたら、位置は作者の決めたままにする
var _col := 0
var _picking := false
var _dragging := false
var _drag_cells: Array[Vector2i] = []
var _last_point := Vector2i.ZERO
var _revision := -1
var _last_hover := UNSET
var _preview_settings := []
var _mode_buttons := {}
var path_height_button:=Button.new()
var _axis_controls := HBoxContainer.new()
var _endpoint_controls := HBoxContainer.new()
var _coordinates := {}
var _control_state := []
var _start_label := Label.new()
var _end_label := Label.new()
var _moving_end := ""
var _geometry_key := []
var _geometry := {}
var _vertical := Vector2(0, 64)
var _zoom_x := 1.0
var _first_x := 0.0
var _center_edges := false
var _shadow := PackedInt32Array()
var _details := Label.new()
var _panning_plot := false
var _pan_last := Vector2.ZERO
var _scale_boxes: Array[SpinBox] = []
var _padding_label := Label.new()
var _point_slider:=preload("number_slider.gd").new()
var _point_input := _point_slider.formatted_input()
var _input_cell := UNSET
var _cursor_pos := Vector2(-1, -1)


# 押したボタンが、そのまま今の断面の向きを示す。
func _ready() -> void:
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 8)
	add_child(bar)
	var settings_button:=Button.new()
	settings_button.text="幅・ぼかし・高さ"
	settings_button.pressed.connect(section_options)
	bar.add_child(settings_button)
	bar.add_child(editor._button("ベジェ",open_profile))
	band_curve.preset(3)
	var group := ButtonGroup.new()
	for item in [["row", "横の列"], ["column", "縦の列"], ["line", "線を引く"],["path","パスに沿う"]]:
		var button := Button.new()
		button.text = item[1]
		button.toggle_mode = true
		button.button_group = group
		button.button_pressed = line_mode == item[0]
		button.pressed.connect(_choose_mode.bind(item[0]))
		bar.add_child(button)
		_mode_buttons[item[0]] = button
	path_height_button.text="パスで高さを決める"
	path_height_button.pressed.connect(func():editor.path_tool.use_path("高さを決める"))
	bar.add_child(path_height_button)
	bar.add_child(_axis_controls)
	for n in [-1, 1]:
		var step_button := Button.new()
		step_button.name = "PreviousSection" if n < 0 else "NextSection"
		step_button.text = "1つ上" if n < 0 else "1つ下"
		step_button.tooltip_text = "前の列（PageUp）" if n < 0 else "次の列（PageDown）"
		step_button.pressed.connect(_step_section.bind(n))
		_axis_controls.add_child(step_button)
	_add_coordinate(_axis_controls, "SectionIndex", "y")
	bar.add_child(_endpoint_controls)
	for item in [["StartX", "始 x"], ["StartY", "y"], ["EndX", "終 x"], ["EndY", "y"]]:
		_add_coordinate(_endpoint_controls, item[0], item[1])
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
	bar.add_child(VSeparator.new())
	for upper: bool in [false, true]:
		var box := preload("number_slider.gd").new()
		box.name = "ScaleUpper" if upper else "ScaleLower"
		box.prefix = "上" if upper else "下"
		box.max_value = 255
		box.value = 64 if upper else 0
		box.custom_minimum_size.x = 100
		bar.add_child(box)
		_scale_boxes.append(box)
		box.value_changed.connect(_edit_limit.bind(upper))
		box.get_line_edit().text_submitted.connect(func(_s: String) -> void: box.get_line_edit().release_focus())
	for whole: bool in [false, true]:
		var button := Button.new()
		button.text = "全体" if whole else "自動"
		button.tooltip_text = "縦横を全体に合わせる（Home）" if whole else "縦の目盛りを今の地形に合わせる"
		button.pressed.connect(_fit_plot.bind(whole))
		bar.add_child(button)
	bar.add_child(_padding_label)
	_padding_label.hide()
	_point_input.name = "PointHeight"
	_point_input.placeholder_text = "高さ"
	_point_slider.custom_minimum_size.x = 85
	_point_slider.min_value=-255;_point_slider.max_value=255
	add_child(_point_slider)
	_point_slider.value_changed.connect(func(v): if _point_slider.visible and not _point_slider.editing: _submit_point(str(roundi(v))))
	_point_slider.hide()
	_point_input.text_submitted.connect(_submit_point)
	_point_input.gui_input.connect(_point_input_event)
	_point_input.focus_exited.connect(func(): if not _point_slider.get_global_rect().has_point(get_global_mouse_position()): _point_slider.hide())
	_start_label.name = "StartCoordinate"
	_end_label.name = "EndCoordinate"
	for label in [_start_label, _end_label]:
		add_child(label)
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		label.add_theme_font_size_override("font_size", 13)
		label.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
		label.offset_left = 42
		label.offset_right = -18
		label.offset_top = -40
		label.offset_bottom = -20
	_end_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_details.name = "HoverDetails"
	add_child(_details)
	_details.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_details.add_theme_font_size_override("font_size", 14)
	_details.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	_details.offset_left = 42
	_details.offset_top = -21
	mouse_exited.connect(_leave_plot)


# Enter またはフォーカス移動で数値を確定し、地図の範囲に収める。
func _add_coordinate(parent: HBoxContainer, field: String, prefix: String) -> void:
	var box := preload("number_slider.gd").new()
	box.name = field
	box.prefix = prefix
	box.step = 1
	box.custom_minimum_size.x = 100
	parent.add_child(box)
	_coordinates[field] = box
	box.value_changed.connect(_edit_coordinate.bind(field))
	box.get_line_edit().text_submitted.connect(_submit_coordinate.bind(field))


# 初期表示の 0 をそのまま確定しても線を作れる。確定後は地図のキー操作に戻す。
func _submit_coordinate(_text: String, field: String) -> void:
	var box: SpinBox = _coordinates[field]
	if line_mode == "line" and _picking:
		_edit_coordinate(box.value, field)
	box.get_line_edit().release_focus()


# タブから復元した値も含めて、操作部品に今の向き・位置を映す。
func _sync_coordinates() -> void:
	if editor.map == null: return
	var state := [line_mode, _row, _col, line_a, line_b, editor.map.width, editor.map.height]
	if _control_state == state: return
	_control_state = state
	_axis_controls.visible = line_mode in ["column","row"]
	path_height_button.visible=line_mode=="path"
	_endpoint_controls.visible = line_mode == "line"
	_mode_buttons[line_mode].set_pressed_no_signal(true)
	if line_mode == "line":
		for field: String in _coordinates:
			if field == "SectionIndex": continue
			var c := line_a if field.begins_with("Start") else line_b
			var x_axis := field.ends_with("X")
			_sync_box(_coordinates[field], c.x if x_axis else c.y, editor.map.width if x_axis else editor.map.height)
	else:
		var row := line_mode == "row"
		var box: SpinBox = _coordinates.SectionIndex
		box.prefix = "y" if row else "x"
		_sync_box(box, _row if row else _col, editor.map.height if row else editor.map.width)


# 地図交換で範囲が縮んでも、入力したことにはしない。
func _sync_box(box: SpinBox, coord: int, extent: int) -> void:
	box.set_block_signals(true)
	box.max_value = extent - 1
	box.set_value_no_signal(maxi(0, coord))
	box.set_block_signals(false)


# 線の選択途中に数値から指定した場合も、そのまま両端を入力できる。
func _edit_coordinate(value: float, field: String) -> void:
	finish_drag()
	_selected = UNSET
	if field == "SectionIndex":
		if line_mode == "row": _row = clampi(int(value), 0, editor.map.height - 1)
		elif line_mode == "column": _col = clampi(int(value), 0, editor.map.width - 1)
	else:
		if line_a == UNSET: line_a = Vector2i.ZERO
		if line_b == UNSET: line_b = Vector2i.ZERO
		var c := line_a if field.begins_with("Start") else line_b
		if field.ends_with("X"): c.x = clampi(int(value), 0, editor.map.width - 1)
		else: c.y = clampi(int(value), 0, editor.map.height - 1)
		if field.begins_with("Start"): line_a = c
		else: line_b = c
		_picking = false
	_sync_coordinates()
	queue_redraw()


# 前後のボタンとキーが同じ一マスの移動を使う。
func _step_section(direction: int) -> void:
	if line_mode == "line": return
	_edit_coordinate((_row if line_mode == "row" else _col) + direction, "SectionIndex")


# 地図の上の I で場所を指定し、Shift と組み合わせたら直交する列を指定する。
func handle_section_key(key: InputEventKey, cell: Vector2i) -> bool:
	if not is_visible_in_tree() or _dragging or not _moving_end.is_empty(): return false
	if key.ctrl_pressed or key.alt_pressed or key.meta_pressed: return false
	if key.keycode == KEY_HOME:
		_fit_plot(true)
		return true
	if key.keycode == KEY_I and editor.map.in_bounds(cell):
		if line_mode == "line" or key.shift_pressed:
			_choose_mode("column" if line_mode == "row" else "row")
		_edit_coordinate(cell.y if line_mode == "row" else cell.x, "SectionIndex")
		return true
	if not key.shift_pressed and line_mode != "line" and key.keycode in [KEY_PAGEUP, KEY_PAGEDOWN]:
		_step_section(-1 if key.keycode == KEY_PAGEUP else 1)
		return true
	return false


# つかみ方を替える前に今の一筆を閉じる。
func _choose_grip(next: String) -> void:
	finish_drag()
	grip = next
	update_cursor()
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
	_sync_coordinates()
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
		_sync_coordinates()
		queue_redraw()
	return true


# 地図を交換したときには古い列を地図の中に収め、古い端点を消す。
func reset_map() -> void:
	_center_edges = false
	_moving_end = ""
	_geometry_key.clear()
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


# マウスの位置は、今の断面のどのマスを指しているかの表示にだけ使う。
func _process(_delta: float) -> void:
	if not is_visible_in_tree() or editor == null or editor.map == null:
		return
	var c: Vector2i = editor._hover
	if (line_mode == "row" and c.y != _row) or (line_mode == "column" and c.x != _col):
		c = UNSET
	# 帯の別描画にも、効き方・守り・視点を含めた表示条件の切り替えを伝える。
	var settings := [grip, radius, band_width, _height_tool.falloff, editor.mask_enabled, editor.view_mode, editor.get_viewport().get_screen_transform().get_scale(), editor.camera.zoom]
	if _revision != editor.revision or c != _last_hover or settings != _preview_settings:
		_revision = editor.revision
		_last_hover = c
		_preview_settings = settings
		queue_redraw()


# 断面とその隣の角に掛からない筆では、同じ断面を再構築しない。
func height_patch_changed(rect: Rect2i) -> void:
	var area := rect.grow(band_width + 1)
	var affects := true
	if line_mode == "row": affects = _row >= area.position.y and _row < area.end.y
	elif line_mode == "column": affects = _col >= area.position.x and _col < area.end.x
	if affects:
		queue_redraw()
	elif _revision == editor.revision - 1:
		_revision = editor.revision


var _axis_cells: Array[Vector2i] = []
var _axis_key := Vector3i(-1,-1,-1)

# 選んだ向きに並ぶマスを、断面の左から右の順で返す。
func cells() -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	if editor == null or editor.map == null:
		return result
	var map = editor.map
	match line_mode:
		"path":
			var lines:Array=editor.path_tool.active().get("lines",[])
			if not lines.is_empty():
				var line:Dictionary=lines[clampi(editor.path_tool.line_index,0,lines.size()-1)]
				var data:Dictionary=editor.path_tool.geometry(line)
				var dims:=Vector2i(map.width,map.height)
				if data.has("section_cells") and data.dimensions==dims:return data.section_cells
				for p:Vector2 in data.curve.get_baked_points():
					var cell:=Vector2i(p.floor())
					if map.in_bounds(cell) and (result.is_empty() or result.back()!=cell):result.append(cell)
				data.section_cells=result
				data.dimensions=dims
		"row", "column":
			var row := line_mode == "row"
			var length: int = map.width if row else map.height
			var coordinate := _row if row else _col
			var key := Vector3i(int(row),coordinate,length)
			if key != _axis_key:
				_axis_key = key
				_axis_cells.resize(length)
				for i in length:
					_axis_cells[i] = Vector2i(i,coordinate) if row else Vector2i(coordinate,i)
			return _axis_cells.duplicate()
		"line":
			if map.in_bounds(line_a) and map.in_bounds(line_b):
				return Shapes.line_cells(line_a, line_b, 0, map)
	return result


# 地面から物の上に歩いて乗れるマスでは、足元の面の高さを採る。
func heights() -> PackedInt32Array:
	return _path_heights(cells())

func _path_heights(path: Array[Vector2i]) -> PackedInt32Array:
	var values := PackedInt32Array()
	var map = editor.map
	var width: int = map.width
	var ground: PackedInt32Array = map.heights
	var walk: PackedByteArray = map.obj_walk
	values.resize(path.size())
	for k in path.size():
		var i := path[k].y * width + path[k].x
		values[k] = map.surface_at(i) if walk[i] == 1 else ground[i]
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


# 目盛り欄に示す上下限。拡大・移動の計算では丸める前の値を使う。
func value_range() -> Vector2i:
	return Vector2i(_vertical.round())


# 自動は一度だけ従来の目盛りに合わせ、全体では横の移動と倍率も戻す。
func _fit_plot(whole: bool) -> void:
	finish_drag()
	var peak := 0
	for h in heights():
		peak = maxi(peak, h)
	if whole:
		_zoom_x = 1.0
		_first_x = 0.0
		_center_edges = false
	var top := peak + 10 if whole else maxi(20, ceili((peak + 10) / 10.0) * 10)
	_set_vertical(0, top, 265 if whole else 255)


# 上下の欄のどちらを変えても、一単位以上の表示幅を保つ。
func _edit_limit(value: float, upper: bool) -> void:
	finish_drag()
	var limits := value_range()
	if upper: _set_vertical(limits.x, maxi(limits.x + 1, int(value)))
	else:
		var top := mini(255, limits.y)
		_set_vertical(mini(top - 1, int(value)), top)


# 高さの上限・下限に達したら、表示幅を保ったまま移動を止める。
func _set_vertical(bottom: float, top: float, ceiling := 255.0) -> void:
	var span := clampf(top - bottom, 1, ceiling)
	var low := clampf(bottom, 0, minf(254, ceiling - span))
	_vertical = Vector2(low, low + span)
	var limits := value_range()
	_scale_boxes[0].set_value_no_signal(limits.x)
	_scale_boxes[1].set_value_no_signal(mini(255, limits.y))
	_padding_label.visible = limits.y > 255
	if _padding_label.visible: _padding_label.text = "余白込み %d" % limits.y
	queue_redraw()


# 操作の帯、説明、縦横の目盛りを除いた描画範囲。
func _plot() -> Rect2:
	return Rect2(42, 68, maxf(1, size.x - 60), maxf(1, size.y - 128))


# 断面が短くなった場合にも、拡大した窓は最後のマスまでで止める。
func _first_visible(n: int) -> float:
	if _center_edges and n > 0:
		var half_width := n / (2 * _zoom_x)
		return clampf(_first_x, 0.5 - half_width, n - 0.5 - half_width)
	return clampf(_first_x, 0, maxf(0, n - n / _zoom_x))


# 表示中の最初と最後の番号。左右に一部だけ見えるマスも数える。
func visible_indices() -> Vector2i:
	return _visible_span(cells().size())


# マスの数をすでに持っている描画中は、同じ並びを何度も作らない。
func _visible_span(n: int) -> Vector2i:
	if n == 0: return UNSET
	var left := _first_visible(n)
	return Vector2i(maxi(0, floori(left)), mini(n - 1, ceili(left + n / _zoom_x) - 1))


# 縦横の拡大時も、マウスのすぐ下を基準に同じ地形を見続ける。
func _zoom_plot(pos: Vector2, amount: int, vertical: bool) -> void:
	var plot := _plot()
	var factor := pow(1.4, amount)
	if vertical:
		var fraction := (plot.end.y - pos.y) / plot.size.y
		var anchor := lerpf(_vertical.x, _vertical.y, fraction)
		var ceiling := maxf(255, _vertical.y)
		var span := clampf((_vertical.y - _vertical.x) / factor, 1, ceiling)
		var low := anchor - span * fraction
		_set_vertical(low, low + span, ceiling)
	else:
		var n := cells().size()
		if n == 0: return
		var fraction := (pos.x - plot.position.x) / plot.size.x
		var anchor := _first_visible(n) + fraction * n / _zoom_x
		_zoom_x = clampf(_zoom_x * factor, 1, n)
		_first_x = anchor - fraction * n / _zoom_x
		_first_x = _first_visible(n)
		queue_redraw()


# 紙をつかんで動かす向きに合わせて横のマスと縦の高さを移動する。
func _pan_plot(pos: Vector2) -> void:
	var motion := pos - _pan_last
	_pan_last = pos
	var n := cells().size()
	var plot := _plot()
	_first_x = _first_visible(n) - motion.x * n / (_zoom_x * plot.size.x)
	_first_x = _first_visible(n)
	var dy := motion.y * (_vertical.y - _vertical.x) / plot.size.y
	_set_vertical(_vertical.x + dy, _vertical.y + dy, maxf(255, _vertical.y))


# 横座標をマスの番号に戻し、両端で止める。空の断面は -1。
func index_at(px: float) -> int:
	var n := _drag_cells.size() if _dragging else cells().size()
	if n == 0:
		return -1
	var plot := _plot()
	return clampi(floori(_first_visible(n) + (px - plot.position.x) * n / (plot.size.x * _zoom_x)), 0, n - 1)


# 地図の端を中央にした時の左右の余白は、マスを指したり編集したりする場所から除く。
func _occupied_plot_index(pos: Vector2) -> int:
	var plot := _plot()
	if not plot.grow(0.5).has_point(pos): return -1
	var n := cells().size()
	var k := floori(_first_visible(n) + (pos.x - plot.position.x) * n / (plot.size.x * _zoom_x))
	return k if k >= 0 and k < n else -1


# 縦座標を高さに戻す。なぞっている間は開始時の目盛りを使い続ける。
func height_at(py: float) -> int:
	var plot := _plot()
	return clampi(roundi(lerpf(_vertical.x, _vertical.y, clampf((plot.end.y - py) / plot.size.y, 0, 1))), 0, 255)


# 高さを描画座標に戻す。窓の外にある点は外側のまま返す。
func _height_y(h: float) -> float:
	var plot := _plot()
	return plot.end.y - (h - _vertical.x) * plot.size.y / (_vertical.y - _vertical.x)


# 断面の番号と高さを、そのマスの幅の中央の画面座標にする。
func point_of(k: int, h: int) -> Vector2:
	var plot := _plot()
	var n := _drag_cells.size() if _dragging else cells().size()
	return Vector2(plot.position.x + (k + 0.5 - _first_visible(n)) * plot.size.x * _zoom_x / maxi(1, n), _height_y(h))


# 断面の操作中は地図の同じマスに白い枠を出す。
func map_marker_cell() -> Vector2i:
	if _hover_k < 0: return UNSET
	var path := _drag_cells if _dragging else cells()
	return path[_hover_k] if _hover_k >= 0 and _hover_k < path.size() else UNSET


# 地図で指しているマスが断面にある場合だけ縦の案内線を出す。
func plot_marker_index() -> int:
	return cells().find(editor._hover)


# 選んだ範囲を断面の左から順に地図にも渡す。
func selected_map_cells() -> Array[Vector2i]:
	if grip != "range" or _selected == UNSET: return []
	return cells().slice(_selected.x, _selected.y + 1)


# 一筆の前に表示していた高さを、左端から同じ順番で返す。
func shadow_heights() -> PackedInt32Array:
	return _shadow


# 既に線に載っていればそのまま中央に寄せ、列なら向きを保って場所を合わせる。
func center_on_map_cell(c: Vector2i) -> void:
	if not editor.map.in_bounds(c): return
	finish_drag()
	if line_mode == "line" and not cells().has(c):
		_choose_mode("row")
	if line_mode != "line":
		_edit_coordinate(c.x if line_mode == "column" else c.y, "SectionIndex")
	var path := cells()
	var k := path.find(c)
	if k < 0: return
	_center_edges = true
	_first_x = k + 0.5 - path.size() / (2 * _zoom_x)
	queue_redraw()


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
	var signature := [path, editor.map, band_width, band_blur, _height_tool.falloff]
	if _band_key != signature:
		_band_key = signature
		_strips = SectionMath.band(path,band_width,_height_tool.falloff,editor.map,band_blur,band_curve)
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
	var shifts := {}
	for k in deltas:
		for pair in strips[_drag_cells[k]]:
			var c: Vector2i = pair[0]
			var base := _original(c)
			var change: float = deltas[k] * pair[1]
			# なぞった中心は高さの絶対指定なので、元と同じ値を指定しても刻みにそろえる。
			var h := base
			if change != 0.0 or (drawing and c == _drag_cells[k]):
				h = HeightShapes.snap(roundi(base + change), _height_tool.snap_step)
			if editor.symmetry_mode != "none": shifts[c] = h - base
			if h != base: next[c] = h
	if not shifts.is_empty():
		var sources: Dictionary = editor.symmetry_sources(shifts.keys())
		for dest: Vector2i in sources:
			var source: Vector2i = sources[dest]
			if dest == source or shifts[source] == 0: continue
			var base := _original(dest)
			var h := clampi(base + int(shifts[source]), 0, 255)
			if base != h: next[dest] = h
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
	if event is InputEventMouse:
		_cursor_pos = event.position
	_gui_input_body(event)
	if event is InputEventMouse:
		update_cursor()


# 乗せた所と今の道具で、押したら何が起きるかをカーソルの形で見せる（docs/editor-cursor-rules.md）。
# 押したときの判定（_occupied_plot_index・範囲の中か）と同じ関数を使う。
func cursor_shape_at(pos: Vector2) -> Control.CursorShape:
	if _panning_plot:
		return Control.CURSOR_DRAG
	if _dragging:
		return Control.CURSOR_CROSS if _action == "draw" else Control.CURSOR_DRAG
	var k := _occupied_plot_index(pos)
	if k < 0:
		return Control.CURSOR_ARROW
	match grip:
		"draw":
			return Control.CURSOR_CROSS
		"pull":
			return Control.CURSOR_VSIZE
		"range":
			if _selected.x >= 0 and k >= _selected.x and k <= _selected.y:
				return Control.CURSOR_VSIZE
			return Control.CURSOR_HSIZE
	return Control.CURSOR_ARROW


func update_cursor() -> void:
	mouse_default_cursor_shape = cursor_shape_at(_cursor_pos)


func _gui_input_body(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_MIDDLE:
			if event.pressed:
				if _dragging or not _plot().has_point(event.position): return
				_panning_plot = true
				_pan_last = event.position
			else:
				_panning_plot = false
			accept_event()
			return
		if event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			if not _dragging and not _plot().has_point(event.position): return
			if event.pressed:
				var amount := 1 if event.button_index == MOUSE_BUTTON_WHEEL_UP else -1
				if event.ctrl_pressed or event.alt_pressed:
					if not _dragging: _zoom_plot(event.position, amount, event.ctrl_pressed)
					accept_event()
					return
				elif event.shift_pressed:
					band_width = clampi(band_width + amount, 0, 32)
				elif grip != "draw":
					radius = clampi(radius + amount, 0, 64)
				if _dragging and _action in ["draw", "pull", "range"]:
					_apply_changes(_action == "draw")
				queue_redraw()
			accept_event()
			return
		if event.button_index != MOUSE_BUTTON_LEFT or _panning_plot: return
		if event.pressed and not _dragging:
			if _occupied_plot_index(event.position) < 0: return
			if event.double_click:
				_open_point_input(event.position)
			else:
				_start_drag(event.position)
		elif not event.pressed and _dragging:
			if not event.canceled: _drag_to(event.position)
			finish_drag()
		accept_event()
	elif event is InputEventMouseMotion:
		if _panning_plot:
			_pan_plot(event.position)
			accept_event()
		elif _dragging:
			_drag_to(event.position)
			accept_event()
		else:
			var next_k := _occupied_plot_index(event.position)
			if next_k != _hover_k:
				_hover_k = next_k
				queue_redraw()


# 点のそばに入力欄を出し、元の高さを選択してすぐ打ち替えられるようにする。
func _open_point_input(pos: Vector2) -> void:
	var path := cells()
	var k := index_at(pos.x)
	if k < 0: return
	var h := heights()[k]
	if absf(pos.y - _height_y(h)) > 8: return
	_input_cell = path[k]
	_point_input.text = "0" if point_relative else "〔%d〕"%h
	_point_slider.position = (pos + Vector2(8, -16)).clamp(Vector2.ZERO, size - _point_slider.size)
	_point_slider.set_value_no_signal(0 if point_relative else h)
	_point_slider.show()
	_point_slider._edit()
	_point_input.text="0" if point_relative else "〔%d〕"%h
	_point_input.grab_focus()
	_point_input.select_all()


# Esc は入力した文字を捨てる。フォーカス移動だけでも地図には書き込まない。
func _point_input_event(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		_point_slider.hide()
		_point_input.accept_event()


# 数字で指定した点だけを、守りと履歴を通して一度書き換える。
func _submit_point(text: String) -> void:
	var value:=text.strip_edges()
	var signed_value:=value.begins_with("+") or value.begins_with("-")
	value=value.trim_prefix("〔").trim_suffix("〕")
	if not value.is_valid_int():
		_point_input.select_all()
		return
	var i: int = editor.map.idx(_input_cell)
	var object_height: int = editor.map.obj_add[i] if editor.map.obj_walk[i] == 1 else 0
	var reference:int=editor.map.heights[i]+object_height if point_relative else (editor._height_ui.sea_level() if signed_value else 0)
	var target := clampi(reference+value.to_int()-object_height,0,255)
	var shift: int = target - editor.map.heights[i]
	editor.begin_edit()
	var edits:Dictionary={}
	for pair in _bands(cells()).get(_input_cell,[]):
		for c in editor.symmetry_targets(pair[0]):
			edits[c]=clampi(editor.map.h_at(c)+roundi(shift*pair[1]),0,255)
	for c in edits:editor.set_cell(c,"",edits[c],-1)
	editor.end_edit("断面の高さを数値で指定")
	_point_slider.hide()
	queue_redraw()


# 地図の列とドラッグの開始位置を固定する。
func _start_drag(pos: Vector2) -> void:
	_drag_cells = cells()
	if _drag_cells.is_empty(): return
	_shadow = heights()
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
		var next_h := roundi((_start_pos.y - pos.y) * (_vertical.y - _vertical.x) / _plot().size.y)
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
	_drag_cells = []
	_applied.clear()
	_draw_targets.clear()


# 一筆を閉じ、次の操作には新しい地面の高さを使う。
func finish_drag() -> void:
	_moving_end = ""
	_panning_plot = false
	_point_slider.hide()
	if _dragging:
		_dragging = false
		_shadow.clear()
		_close_edit("断面で動かす")
		_action = ""
		queue_redraw()
	update_cursor()


# つかんだ位置か、下見を表示する位置を断面の番号で返す。
func _preview_center() -> int:
	if _dragging: return _last_point.x if _action == "draw" else _start_k
	if grip == "range" and _selected.x >= 0: return _selected.x
	return _hover_k


# 地面の傾斜や崖を含めて、このマス自身の四隅を現在の視点に映す。
func _tile_points(cell: Vector2i) -> PackedVector2Array:
	var points := PackedVector2Array()
	var hs: PackedFloat32Array = editor.corners(cell)
	for j in 4:
		var corner: Vector2i = cell + CORNERS[j]
		points.append(editor.to_screen(corner.x, corner.y, hs[j]))
	return points


# 帯で実際に編集されるマスについて、隣に帯のマスがない辺だけを描く。
func _band_edges(path: Array[Vector2i]) -> PackedVector2Array:
	var edges := PackedVector2Array()
	if path.is_empty() or band_width == 0: return edges
	var inside := {}
	for strip: Array in _bands(path).values():
		for pair in strip: inside[pair[0]] = true
	for c: Vector2i in inside:
		var corners := PackedVector2Array()
		for j in 4:
			if inside.has(c + NEIGHBORS[j]): continue
			if corners.is_empty(): corners = _tile_points(c)
			edges.append(corners[j])
			edges.append(corners[(j + 1) % 4])
	return edges


# 窓の並び順を描画・端の印・つかみ判定で共有する。点はカメラ適用前の描画座標。
func map_overlay_geometry() -> Dictionary:
	var signature := [editor.revision, editor.view_mode, line_mode, _row, _col, line_a, line_b, band_width, _zoom_x, _first_x]
	if line_mode=="path":signature.append(editor.path_tool.current_line().hash())
	if _geometry_key == signature: return _geometry
	var path := cells()
	var points := PackedVector2Array()
	for c in path:
		points.append(editor._g(c.x + 0.5, c.y + 0.5))
	var visible_range := _visible_span(path.size())
	_geometry_key = signature
	_geometry = {"cells": path, "points": points, "band_edges": _band_edges(path),
		"visible_points": points.slice(visible_range.x, visible_range.y + 1) if not path.is_empty() else PackedVector2Array(),
		"start": points[0] if not points.is_empty() else Vector2.ZERO,
		"end": points[-1] if not points.is_empty() else Vector2.ZERO}
	return _geometry


# 画面の拡大率と地図の倍率を両方含め、印の中心から実画面の8ピクセルで判定する。
func begin_endpoint_drag(pos: Vector2) -> bool:
	if line_mode != "line" or _picking or line_a == UNSET or line_b == UNSET: return false
	var geometry := map_overlay_geometry()
	var screen := get_viewport().get_screen_transform()
	var transform: Transform2D = screen * editor.get_canvas_transform()
	var start_dist := (screen * pos).distance_to(transform * geometry.start)
	var end_dist := (screen * pos).distance_to(transform * geometry.end)
	if minf(start_dist, end_dist) > 8.0001: return false
	finish_drag()
	_selected = UNSET
	_moving_end = "start" if start_dist < end_dist else "end"
	return true


# 地図の通常の道具へ入力を渡す前に、端の移動中かを調べる。
func is_moving_endpoint() -> bool:
	return not _moving_end.is_empty()


# ドラッグ中に地図の外へ出たときは、最後に通った有効なマスを保つ。
func move_endpoint(c: Vector2i) -> void:
	if not editor.map.in_bounds(c): return
	if _moving_end == "start": line_a = c
	elif _moving_end == "end": line_b = c
	else: return
	_sync_coordinates()
	queue_redraw()


# 端の印は線や地面と重なっても読めるように縁取りする。
func _draw_endpoint(node: Node2D, pos: Vector2, caption: String, scale_factor: float, offset: Vector2) -> void:
	node.draw_set_transform(pos, 0, Vector2.ONE * scale_factor)
	node.draw_circle(Vector2.ZERO, 6.5, Color.BLACK)
	node.draw_circle(Vector2.ZERO, 4.5, SECTION_COLOR)
	node.draw_string_outline(editor._font, offset, caption, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, 4, Color.BLACK)
	node.draw_string(editor._font, offset, caption, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, SECTION_COLOR)
	node.draw_set_transform(Vector2.ZERO)


# 断面そのものは下見の有無に関わらず描く。線の太さと印の大きさを画面で一定に保つ。
func draw_map_influence(node: Node2D) -> void:
	if not is_visible_in_tree() or editor.map == null: return
	var geometry := map_overlay_geometry()
	var path: Array[Vector2i] = geometry.cells
	var pixel := 1.0 / (get_viewport().get_screen_transform() * node.get_global_transform_with_canvas()).get_scale().x
	if path.is_empty():
		if line_mode == "line" and line_a != UNSET:
			_draw_endpoint(node, editor._g(line_a.x + 0.5, line_a.y + 0.5), "始", pixel, Vector2(8, -5))
		return
	for c in path:
		node.draw_primitive(_tile_points(c), PackedColorArray([Color(SECTION_COLOR, 0.22)]), PackedVector2Array())
	if band_width > 0 and _action.is_empty():
		for strip in _bands(path).values():
			for pair in strip:
				node.draw_colored_polygon(_tile_points(pair[0]),Color(SECTION_COLOR,.035+.085*float(pair[1])))
	_draw_influence_preview(node, path)
	var edges: PackedVector2Array = geometry.band_edges
	if not edges.is_empty():
		node.draw_multiline(edges, Color(SECTION_COLOR, 0.85), 1.5 * pixel, true)
	var points: PackedVector2Array = geometry.points
	if points.size() >= 2:
		node.draw_polyline(points, SECTION_COLOR, 3.5 * pixel, true)
		var shown: PackedVector2Array = geometry.visible_points
		if shown.size() < points.size():
			var light := SECTION_COLOR.lightened(0.32)
			if shown.size() == 1: node.draw_circle(shown[0], 3.0 * pixel, light)
			elif shown.size() > 1: node.draw_polyline(shown, light, 4.5 * pixel, true)
		var k := maxi(1, floori(points.size() * 0.5))
		var direction := points[k - 1].direction_to(points[k])
		var tip := (points[k - 1] + points[k]) / 2.0 + direction * 4.0 * pixel
		var tail := tip - direction * 10.0 * pixel
		var wing := direction.orthogonal() * 5.0 * pixel
		node.draw_polyline(PackedVector2Array([tail - wing, tip, tail + wing]), SECTION_COLOR, 3 * pixel, true)
	_draw_endpoint(node, geometry.start, "始", pixel, Vector2(-22, -5))
	_draw_endpoint(node, geometry.end, "終", pixel, Vector2(8, -5))
	for c in selected_map_cells():
		node.draw_primitive(_tile_points(c), PackedColorArray([Color(RANGE_COLOR, 0.32)]), PackedVector2Array())
	var marker := map_marker_cell()
	if marker != UNSET:
		var outline := _tile_points(marker)
		outline.append(outline[0])
		node.draw_polyline(outline, Color.WHITE, 2.5 * pixel, true)


# なぞる・引っぱる操作の効き方を、断面の塗りに重ねる。
func _draw_influence_preview(node: Node2D, path: Array[Vector2i]) -> void:
	var center := _preview_center()
	if center < 0: return
	var strips := _bands(path)
	var weights := _profile(path.size(), center, 1.0)
	for k in weights.size():
		if weights[k] <= 0.0: continue
		for pair in strips[path[k]]:
			var c: Vector2i = pair[0]
			if editor.mask_enabled and editor.is_masked(c): continue
			var color := Color(0.28, 0.91, 0.85, 0.12 + 0.26 * weights[k] * float(pair[1]))
			node.draw_primitive(_tile_points(c), PackedColorArray([color]), PackedVector2Array())


# 断面の説明と登れない段差の数を、操作の帯のすぐ下に示す。
func _caption() -> String:
	if line_mode=="path":return "パスに沿う"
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


# 文字の高さを確保できるうち最も細かい目盛りを選ぶ。
func grid_heights() -> Array[int]:
	var unit := _plot().size.y / (_vertical.y - _vertical.x)
	var step := 2 if 2 * unit >= 14 else (6 if 6 * unit >= 14 else 10)
	var result: Array[int] = []
	for h in range(ceili(_vertical.x / step) * step, floori(_vertical.y) + 1, step):
		result.append(h)
	return result


# 六段ごとの線は少し濃くし、ほかの目盛りと重なるときも一度だけ引く。
func _draw_scale(plot: Rect2, font: Font) -> void:
	for h in range(ceili(_vertical.x / 6.0) * 6, floori(_vertical.y) + 1, 6):
		var y := _height_y(h)
		draw_line(Vector2(plot.position.x, y), Vector2(plot.end.x, y), Color(1, 1, 1, 0.27))
	var last_y := INF
	for h in grid_heights():
		var y := _height_y(h)
		if h % 6 != 0:
			draw_line(Vector2(plot.position.x, y), Vector2(plot.end.x, y), Color(1, 1, 1, 0.14))
		if last_y - y >= 12:
			draw_string(font, Vector2(0, y + 4), str(h), HORIZONTAL_ALIGNMENT_RIGHT, plot.position.x - 8, 13)
			last_y = y


# 左隣（始点では右隣）に対する高さの差を、実際に断面に描いた面から求める。
func _update_details(path: Array[Vector2i], values: PackedInt32Array, k: int) -> void:
	if k < 0 or k >= path.size():
		_details.text = ""
		return
	var c := path[k]
	var terrain: Dictionary = editor.map.terrain_def(c)
	var delta_text := "隣なし"
	if path.size() > 1:
		var neighbor := k - 1 if k > 0 else 1
		delta_text = "%sとの差 %+d" % ["左隣" if k > 0 else "右隣", values[k] - values[neighbor]]
	_details.text = "マス %s　高さ %d　地形 %s　%s" % [c, values[k], terrain.get("name", ""), delta_text]


# ドラッグ前の折れ線を窓の方眼内に切り取る。上下とも窓の外の線は描かない。
func _draw_shadow(plot: Rect2, origin: float, pitch: float, shown: Vector2i) -> void:
	if _shadow.is_empty(): return
	var left := maxi(0, shown.x - 1)
	var right := mini(_shadow.size() - 1, shown.y + 1)
	var points := PackedVector2Array()
	for k in range(left, right + 1):
		points.append(Vector2(origin + (k + 0.5) * pitch, _height_y(_shadow[k])))
	var ink := Color(0.88, 0.92, 1, 0.55)
	if points.size() == 1:
		if plot.has_point(points[0]): draw_circle(points[0], 2, ink)
		return
	var bounds := PackedVector2Array([plot.position, Vector2(plot.end.x, plot.position.y), plot.end, Vector2(plot.position.x, plot.end.y)])
	for line in Geometry2D.intersect_polyline_with_polygon(points, bounds):
		if line.size() > 1: draw_polyline(line, ink, 1.5, true)


# 地形・水面・守り・崖を同じ座標で重ねて描く。
func _draw() -> void:
	if editor == null or editor.map == null:
		return
	_sync_coordinates()
	var plot := _plot()
	var font := get_theme_default_font()
	var path := cells()
	_start_label.text = str(path[0]) if not path.is_empty() else ""
	_end_label.text = str(path[-1]) if not path.is_empty() else ""
	var values := _path_heights(path)
	var marker := path.find(editor._hover)
	_update_details(path, values, _hover_k if _hover_k >= 0 else marker)
	var cliffs := _steep_indices(values)
	var caption := _caption() + "　幅 %d（Shift＋ホイール）" % band_width
	if grip != "draw": caption += "　半径 %d（ホイール）" % radius
	if grip == "range": caption += "　横に引いて範囲を選択・範囲内で上下に移動"
	if line_mode != "line": caption += "　地図上で I：この列を指定　Shift＋I：向きを切替"
	draw_string(font, Vector2(4, 53), caption, HORIZONTAL_ALIGNMENT_LEFT, -1, 16)
	draw_string(font, Vector2(0, 53), "登れない段差 %d か所" % cliffs.size(), HORIZONTAL_ALIGNMENT_RIGHT, plot.end.x, 16)
	draw_rect(plot, Color(0.075, 0.09, 0.11))
	_draw_scale(plot, font)
	if path.is_empty():
		return
	var column_width := plot.size.x * _zoom_x / path.size()
	var origin := plot.position.x - _first_visible(path.size()) * column_width
	var shown := _visible_span(path.size())
	# 同じ高さ・地形・守りの横続きは一枚の棒にする。区切り線と数字を別に描く。
	var start := shown.x
	var map = editor.map
	while start <= shown.y:
		var cell := path[start]
		var id: String = map.terrain[map.idx(cell)]
		var masked: bool = editor.is_masked(cell)
		var level := values[start]
		var stop := start+1
		while stop <= shown.y and values[stop] == level:
			var next := path[stop]
			if map.terrain[map.idx(next)] != id or editor.is_masked(next) != masked: break
			stop += 1
		var x := maxf(plot.position.x,origin+start*column_width)
		var width := minf(plot.end.x,origin+stop*column_width)-x
		var top := clampf(plot.end.y-(level-_vertical.x)*plot.size.y/(_vertical.y-_vertical.x),plot.position.y,plot.end.y)
		if masked:
			draw_rect(Rect2(x,plot.position.y,width,plot.size.y),Color(0.35,0.57,1,0.25))
		var terrain: Dictionary = map.terrain_def(cell)
		var color := Color(String(terrain.get("color","#808080")))
		draw_rect(Rect2(x,top,width,plot.end.y-top),color)
		if not terrain.get("passable",true) and level>=_vertical.x:
			draw_rect(Rect2(x,maxf(plot.position.y,top-4),width,4),Color(color,0.55))
		start = stop
	var grid := PackedVector2Array()
	for k in range(shown.x,shown.y+1):
		var edge := origin+k*column_width
		if edge>=plot.position.x:
			grid.append(Vector2(edge,plot.position.y))
			grid.append(Vector2(edge,plot.end.y))
	if not grid.is_empty(): draw_multiline(grid,Color(1,1,1,0.10))
	for k in range(shown.x+posmod(-shown.x,5),shown.y+1,5):
		var middle := origin+(k+0.5)*column_width
		if middle>=plot.position.x and middle<=plot.end.x:
			draw_string(font,Vector2(middle-16,plot.end.y+14),str(k),HORIZONTAL_ALIGNMENT_CENTER,32,12)
	var center := _preview_center()
	if center >= 0:
		var weights := _profile(path.size(), center, 1.0)
		for k in range(shown.x, shown.y + 1):
			if weights[k] <= 0.0: continue
			var column := Rect2(origin + k * column_width, plot.position.y, column_width, plot.size.y)
			draw_rect(column.intersection(plot), Color(0.28, 0.91, 0.85, 0.08 + 0.18 * weights[k]))
		if grip == "range" and _selected.x >= 0:
			var chosen := Rect2(origin + _selected.x * column_width, plot.position.y, (_selected.y - _selected.x + 1) * column_width, plot.size.y)
			if chosen.intersects(plot): draw_rect(chosen.intersection(plot), RANGE_COLOR, false, 2.0)
	for k in cliffs:
		var x := origin + (k + 1) * column_width
		if x < plot.position.x or x > plot.end.x: continue
		var y0 := clampf(_height_y(values[k]), plot.position.y, plot.end.y)
		var y1 := clampf(_height_y(values[k + 1]), plot.position.y, plot.end.y)
		draw_line(Vector2(x, y0), Vector2(x, y1), Color.RED, 2)
	_draw_shadow(plot, origin, column_width, shown)
	if marker >= shown.x and marker <= shown.y:
		var x := origin + (marker + 0.5) * column_width
		if x < plot.position.x or x > plot.end.x: return
		draw_line(Vector2(x, plot.position.y), Vector2(x, plot.end.y), Color.WHITE)

func open_profile() -> void:
	var path:=cells()
	if path.is_empty():return
	var dialog:=ConfirmationDialog.new()
	dialog.title="断面のベジェ";dialog.exclusive=true
	var box:=VBoxContainer.new();dialog.add_child(box)
	var relative:=CheckButton.new();relative.text="相対（今の高さから増減）";relative.button_pressed=point_relative;box.add_child(relative)
	var chart=preload("curve_editor.gd").new()
	chart.name="SectionBezier"
	chart.curve.span_cells=maxi(1,path.size()-1)
	var initialize:=func(rel:bool):
		chart.precision.relative=rel
		if profile_initialized and rel==profile_relative:chart.curve.from_dict(profile_curve.to_dict())
		else:
			var a:float=.5 if rel else editor.map.h_at(path[0])/255.
			var b:float=.5 if rel else editor.map.h_at(path.back())/255.
			chart.curve=preload("repeat_curve.gd").new()
			chart.curve.span_cells=maxi(1,path.size()-1)
			chart.curve.configure(PackedVector2Array([Vector2(0,a),Vector2(1,b)]),PackedByteArray([1,1]))
		chart.update_curve()
	initialize.call(point_relative)
	box.add_child(chart)
	relative.toggled.connect(initialize)
	var source=editor.map
	dialog.confirmed.connect(func():
		if editor.map==source:
			profile_curve=chart.curve;profile_relative=relative.button_pressed;point_relative=profile_relative;profile_initialized=true
			apply_bezier(path,profile_curve,point_relative)
		dialog.queue_free())
	dialog.canceled.connect(dialog.queue_free);add_child(dialog);dialog.popup_centered()

func apply_bezier(path:Array[Vector2i],shape,relative:bool) -> void:
	if path.is_empty():return
	finish_drag()
	_drag_cells=path.duplicate()
	shape.span_cells=maxi(1,path.size()-1)
	editor.begin_edit()
	for k in path.size():
		var t:=float(k)/maxi(1,path.size()-1)
		var v:float=shape.sample(t)
		var i:int=editor.map.idx(path[k])
		var obj:int=editor.map.obj_add[i] if editor.map.obj_walk[i] else 0
		_draw_targets[k]=clampf(_original(path[k])+v*510.-255. if relative else v*255.-obj,0,255)
	_apply_changes(true);_close_edit("断面のベジェ");queue_redraw()
