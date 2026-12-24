# GPU 粒子の寿命と発生数の点を、グラフと数値入力で編集する。
# 描画が読む [時刻, 値] の配列をそのまま更新する。
extends VBoxContainer

const Gpu := preload("cutscene_gpu_particles.gd")
const CHANNELS := {
	"size_over_life": ["大きさ", " 倍", 0.0, 2.0],
	"opacity_over_life": ["透明度", " 倍", 0.0, 1.0],
	"velocity_over_life": ["速さ", " 倍", 0.0, 2.0],
	"gradient": ["寿命の色", "", 0.0, 1.0],
	"rate_keys": ["発生数", " 粒/秒", 0.0, 100.0],
	"blend_over_life": ["加算の割合", "", 0.0, 1.0],
	"spin_over_life": ["回転の加算角度", "°", -180.0, 180.0],
	"random_gradient": ["粒ごとに選ぶ色", "", 0.0, 1.0],
}
const COLOR_LABELS := {
	"start": "発生時の色",
	"over_life": "寿命に合わせる",
	"random_gradient": "粒ごとに色を選ぶ",
	"source_over_life": "元絵の色に寿命の色を掛ける",
}

var _settings: Dictionary
var _starting_duration := 1.0
var _notify_change: Callable
var _channel := "size_over_life"
var _selected := -1
var _guard := false
var _drag_changed := false

var _graph: CurveGraph
var _points: OptionButton
var _time: SpinBox
var _value: SpinBox
var _color: ColorPickerButton
var _color_mode: OptionButton
var _add: Button
var _remove: Button
var _time_label: Label
var _note: Label


# 下書きに接続し、初期表示では点を足さない。
func build(settings: Dictionary, duration: float, changed: Callable) -> void:
	_settings = settings
	_starting_duration = duration
	_notify_change = changed
	add_theme_constant_override("separation", 8)
	var label := Label.new()
	label.text = "曲線と色の途中点"
	add_child(label)
	var menu := OptionButton.new()
	menu.name = &"GpuCurveChannel"
	for id: String in CHANNELS:
		menu.add_item(CHANNELS[id][0])
		menu.set_item_metadata(menu.item_count - 1, id)
	menu.item_selected.connect(_select_channel.bind(menu))
	add_child(menu)

	_graph = CurveGraph.new()
	_graph.name = &"GpuCurveGraph"
	_graph.custom_minimum_size = Vector2(160, 150)
	_graph.tooltip_text = "点をドラッグして動かします。空いている位置をダブルクリックすると点を追加します。"
	_graph.point_picked.connect(_pick)
	_graph.point_created.connect(_add_at)
	_graph.point_dragged.connect(_drag)
	_graph.drag_ended.connect(_end_drag)
	add_child(_graph)

	_points = OptionButton.new()
	_points.name = &"GpuCurvePoints"
	_points.item_selected.connect(_pick)
	add_child(_points)
	var actions := HBoxContainer.new()
	add_child(actions)
	_add = _button(actions, &"GpuCurveAdd", "点を足す", _insert_between)
	_remove = _button(actions, &"GpuCurveRemove", "選んだ点を削除", _remove_point)
	_time = _spin(&"GpuCurveTime", _edit_time)
	_time_label = _row("位置", _time)
	_value = _spin(&"GpuCurveValue", _edit_value)
	_row("値", _value)
	_color = ColorPickerButton.new()
	_color.name = &"GpuCurveColor"
	_color.edit_alpha = true
	_color.text = "点の色を編集"
	_color.color_changed.connect(_edit_color)
	add_child(_color)
	_color_mode = OptionButton.new()
	_color_mode.name = &"GpuCurveColorMode"
	_color_mode.fit_to_longest_item = false
	for mode: String in COLOR_LABELS:
		_color_mode.add_item(COLOR_LABELS[mode])
		_color_mode.set_item_metadata(_color_mode.item_count - 1, mode)
	_color_mode.item_selected.connect(_edit_color_mode)
	add_child(_color_mode)
	_note = Label.new()
	_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(_note)
	_sync()


# 外側で発生を続ける秒数が変わったら、点を保ったまま目盛りを更新する。
func refresh_duration() -> void:
	_sync()


# 同じ操作列のボタンを組み立てる。
func _button(row: HBoxContainer, id: StringName, caption: String, pressed: Callable) -> Button:
	var button := Button.new()
	button.name = id
	button.text = caption
	button.size_flags_horizontal = SIZE_EXPAND_FILL
	button.pressed.connect(pressed)
	row.add_child(button)
	return button


# 入力欄を数値の更新先につなぐ。
func _spin(id: StringName, edited: Callable) -> SpinBox:
	var field := SpinBox.new()
	field.name = id
	field.step = 0.001
	field.size_flags_horizontal = SIZE_EXPAND_FILL
	field.value_changed.connect(edited)
	return field


# ラベルと入力欄を一行に並べ、表示切り替え時は一緒に隠す。
func _row(caption: String, field: Control) -> Label:
	var row := HBoxContainer.new()
	add_child(row)
	var label := Label.new()
	label.text = caption
	row.add_child(label)
	row.add_child(field)
	return label


# 編集する項目を切り替える。
func _select_channel(index: int, menu: OptionButton) -> void:
	_channel = menu.get_item_metadata(index)
	_selected = -1
	_sync()


# 保存する点の配列を得る。
func _keys() -> Array:
	return _settings.get(_channel, [])


# 色の帯では高さを使わず、横の位置だけを動かす。
func _uses_color() -> bool:
	return _channel in ["gradient", "random_gradient"]


# 入力の上限と、保存された点を見せる横軸の範囲を分ける。
func _end_time(keys: Array) -> float:
	if _channel != "rate_keys":
		return 1.0
	var duration := clampf(float(_settings.get("duration", _starting_duration)), 0.0, 600.0)
	var last := float(keys.back()[0]) if not keys.is_empty() else 0.0
	return maxf(0.001, maxf(duration, last))


# 空の曲線を表示するときは、実際に描画される定数を使う。
func _fallback_number() -> float:
	match _channel:
		"rate_keys":
			return float(_settings.get("rate", Gpu.DEFAULTS.rate))
		"blend_over_life":
			return clampf(float(_settings.get("blend", Gpu.DEFAULTS.blend)) * 0.01, 0.0, 1.0)
		_:
			return Gpu.CURVE_DEFAULTS.get(_channel, 1.0)


# 選択と数値入力を揃え、必要なら縦軸と横軸も広げる。
func _sync() -> void:
	_guard = true
	var keys := _keys()
	var spec: Array = CHANNELS[_channel]
	var seconds := _channel == "rate_keys"
	var colored := _uses_color()
	var time_scale := 1.0 if seconds else 100.0
	var key_format := "%.3f 秒" if seconds else "%.3f%%"
	_points.clear()
	for key: Array in keys:
		_points.add_item(key_format % (float(key[0]) * time_scale))
	_selected = -1 if keys.is_empty() else clampi(_selected, 0, keys.size() - 1)
	if _selected < 0:
		_points.add_item("点なし")
	_points.select(maxi(_selected, 0))
	_points.disabled = _selected < 0
	_add.disabled = keys.size() >= Gpu.MAX_KEYS
	_remove.disabled = _selected < 0
	_time_label.text = "発生から" if seconds else "寿命の位置"
	_time.max_value = 600.0 if seconds else 100.0
	_time.suffix = " 秒" if seconds else "%"
	_time.editable = _selected >= 0
	_value.min_value = 0.0 if seconds else -100000.0
	_value.max_value = float(Gpu.MAX_PARTICLES) if seconds else 100000.0
	_value.suffix = spec[1]
	_value.editable = _selected >= 0
	_value.get_parent().visible = not colored
	_color.visible = colored
	_color.disabled = _selected < 0
	_color_mode.visible = colored
	_color_mode.select(COLOR_LABELS.keys().find(_settings.get("color_mode", "start")))
	_note.text = _channel_note()
	_note.visible = not _note.text.is_empty()
	_time.set_value_no_signal(float(keys[_selected][0]) * time_scale if _selected >= 0 else 0.0)
	if colored:
		_color.color = Color(keys[_selected][1]) if _selected >= 0 else Color(_settings.get("color", "#ffffff"))
	else:
		_value.set_value_no_signal(float(keys[_selected][1]) if _selected >= 0 else _fallback_number())
	_graph.keys = keys
	_graph.active = _selected
	_graph.color_stops = colored
	_graph.seconds = seconds
	_graph.fallback_number = _fallback_number()
	_graph.fallback_color = Color(_settings.get("color", "#ffffff"))
	_graph.base_colors = _settings.get("gradient", []) if _channel == "random_gradient" else []
	_graph.time_limit = _end_time(keys)
	_graph.low = minf(float(spec[2]), _graph.fallback_number)
	_graph.high = maxf(float(spec[3]), _graph.fallback_number)
	if not colored:
		for key: Array in keys:
			_graph.low = minf(_graph.low, float(key[1]))
			_graph.high = maxf(_graph.high, float(key[1]))
	_graph.queue_redraw()
	_guard = false


# 選んだ曲線が実際の描画で使われる条件を示す。
func _channel_note() -> String:
	if _channel == "rate_keys":
		if _settings.get("behavior", "continuous") == "explode" or _settings.get("emitter", {}).get("kind") in ["image", "text", "object"]:
			return "発生数の曲線は、点や四角などから一定時間出すときに使います。"
		return "左端は発生開始です。"
	var mode: String = _settings.get("color_mode", "start")
	if _channel == "random_gradient" and mode != "random_gradient":
		return "この色を使うには「粒ごとに色を選ぶ」を選びます。"
	if _channel == "gradient" and mode == "start":
		return "「発生時の色」では途中点を使いません。"
	return ""


# グラフと一覧で選択する点を共有する。
func _pick(index: int) -> void:
	_selected = index
	_sync()


# 一番広く空いている区間に、現在の線を保つ点を足す。
func _insert_between() -> void:
	var keys := _keys()
	var previous := 0.0
	var start := 0.0
	var widest := 0.0
	for key: Array in keys:
		var at := float(key[0])
		if at - previous > widest:
			widest = at - previous
			start = previous
		previous = at
	var end := _end_time(keys)
	if end - previous > widest:
		widest = end - previous
		start = previous
	var time := start + widest * 0.5
	var value := Gpu.curve_at(keys, time, _fallback_number()) if not _uses_color() else 0.0
	_add_at(Vector2(time, value))


# クリックした値または補間した色で、時刻順に点を追加する。
func _add_at(point: Vector2) -> void:
	var keys := _keys()
	for index in keys.size():
		if absf(float(keys[index][0]) - point.x) <= 1e-8:
			_pick(index)
			return
	if keys.size() >= Gpu.MAX_KEYS:
		return
	var value: Variant = point.y
	if _uses_color():
		var from := keys if not keys.is_empty() else _graph.base_colors
		value = "#" + Gpu.gradient_at(from, point.x, _graph.fallback_color).to_html()
	var key := [float(point.x), value]
	keys.append(key)
	_settings[_channel] = keys
	_sort_and_select(keys, key)
	_commit()


# 最後の点を消した場合は、定数の設定に戻る。
func _remove_point() -> void:
	if _selected < 0:
		return
	var keys := _keys()
	keys.remove_at(_selected)
	if keys.is_empty():
		_settings.erase(_channel)
	_commit()


# 時刻の入力を保存形式の単位に戻す。
func _edit_time(value: float) -> void:
	if _guard or _selected < 0:
		return
	var at := value if _channel == "rate_keys" else value / 100.0
	if _move_point(at):
		_commit()
	else:
		_sync()


# 選択中の数値を設定する。
func _edit_value(value: float) -> void:
	if _guard or _selected < 0:
		return
	_keys()[_selected][1] = value
	_commit()


# 途中の色と透明度を文字列の色にする。
func _edit_color(value: Color) -> void:
	if _guard or _selected < 0:
		return
	_keys()[_selected][1] = "#" + value.to_html()
	_commit()


# 寿命の色、元絵との掛け算、ランダムのどれを描画で使うか選ぶ。
func _edit_color_mode(index: int) -> void:
	_settings["color_mode"] = _color_mode.get_item_metadata(index)
	_commit()


# 同じ時刻には置かず、選択した点を移動後も指し続ける。
func _move_point(at: float) -> bool:
	var keys := _keys()
	var key: Array = keys[_selected]
	for other: Array in keys:
		if absf(float(other[0]) - at) <= 1e-8:
			return false
	key[0] = at
	_sort_and_select(keys, key)
	return true


# 時刻順に戻す。入力値を調べず、配列中で同じ点を探す。
func _sort_and_select(keys: Array, key: Array) -> void:
	keys.sort_custom(func(a: Array, b: Array) -> bool: return float(a[0]) < float(b[0]))
	_selected = keys.find(key)


# ドラッグ中は縦軸を固定し、描画データの再生成は待つ。
func _drag(point: Vector2) -> void:
	if _selected < 0:
		return
	var key: Array = _keys()[_selected]
	if _move_point(point.x):
		_drag_changed = true
	if not _uses_color() and not is_equal_approx(float(key[1]), point.y):
		key[1] = point.y
		_drag_changed = true
	_time.set_value_no_signal(float(key[0]) * (1.0 if _channel == "rate_keys" else 100.0))
	if not _uses_color():
		_value.set_value_no_signal(float(key[1]))
	_graph.active = _selected
	_graph.queue_redraw()


# 一回のドラッグを一回の変更として反映する。
func _end_drag() -> void:
	if _drag_changed:
		_drag_changed = false
		_commit()


# 描画の更新より先に、エディター側の入力を揃える。
func _commit() -> void:
	_sync()
	if _notify_change.is_valid():
		_notify_change.call()


# グラフは編集内容を持たず、受け取った点を描いてマウス位置を値へ写す。
class CurveGraph extends Control:
	signal point_picked(index: int)
	signal point_created(point: Vector2)
	signal point_dragged(point: Vector2)
	signal drag_ended

	const ACCENT := Color("#81d5b3")
	const MUTED := Color("#a5bac0")
	var keys: Array = []
	var active := -1
	var color_stops := false
	var seconds := false
	var low := 0.0
	var high := 2.0
	var time_limit := 1.0
	var fallback_number := 1.0
	var fallback_color := Color.WHITE
	var base_colors: Array = []
	var _dragging := false

	# 縦軸と下の時刻のための余白を取る。
	func plot_rect() -> Rect2:
		return Rect2(48, 12, maxf(1.0, size.x - 62.0), maxf(1.0, size.y - 38.0))

	# 色の点はグラデーションの帯の中央に並べる。
	func point_position(key: Array) -> Vector2:
		var plot := plot_rect()
		var x := float(key[0]) / time_limit
		var y := 0.5 if color_stops else inverse_lerp(high, low, float(key[1]))
		return plot.position + plot.size * Vector2(x, y)

	# 実際の描画が読む線の形と、選択中の点を見せる。
	func _draw() -> void:
		var plot := plot_rect()
		draw_rect(plot, Color("#172428"))
		if color_stops:
			_draw_gradient(plot)
		else:
			for index in range(1, 4):
				var origin := plot.position + Vector2(0, plot.size.y * index / 4.0)
				draw_line(origin, origin + Vector2(plot.size.x, 0), Color("#344449"))
			var previous := point_position([0.0, Gpu.curve_at(keys, 0.0, fallback_number)])
			for key: Array in keys:
				var point := point_position(key)
				draw_line(previous, point, ACCENT, 2.0, true)
				previous = point
			draw_line(previous, point_position([time_limit, Gpu.curve_at(keys, time_limit, fallback_number)]), ACCENT, 2.0, true)
			var font := ThemeDB.fallback_font
			draw_string(font, Vector2(2, plot.position.y + 8), _axis_number(high), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, MUTED)
			draw_string(font, Vector2(2, plot.end.y), _axis_number(low), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, MUTED)
		var end_caption := "%s 秒" % _axis_number(time_limit) if seconds else "100%"
		var font := ThemeDB.fallback_font
		var caption_width := font.get_string_size(end_caption, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x
		draw_string(font, Vector2(plot.position.x, plot.end.y + 17), "0 秒" if seconds else "0%",
			HORIZONTAL_ALIGNMENT_LEFT, -1, 12, MUTED)
		draw_string(font, Vector2(plot.end.x - caption_width, plot.end.y + 17), end_caption,
			HORIZONTAL_ALIGNMENT_LEFT, -1, 12, MUTED)
		for index in keys.size():
			var point := point_position(keys[index])
			var tint := Color(keys[index][1]) if color_stops else ACCENT
			draw_circle(point, 6.0, Color.WHITE if index == active else Color("#10191c"), true, -1.0, true)
			draw_circle(point, 3.8, tint, true, -1.0, true)

	# 軸の表示幅を抑える。
	func _axis_number(value: float) -> String:
		return ("%d" % int(value)) if is_equal_approx(value, roundf(value)) else ("%.2f" % value)

	# 半透明の色が分かるように市松模様の上へ描く。
	func _draw_gradient(plot: Rect2) -> void:
		var band := Rect2(plot.position.x, plot.position.y + plot.size.y * 0.22, plot.size.x, plot.size.y * 0.56)
		var stops := keys if not keys.is_empty() else base_colors
		const SAMPLES := 48
		var width := band.size.x / SAMPLES
		for i in SAMPLES:
			var x := band.position.x + float(i) * width
			var strip := Rect2(x, band.position.y, width + 0.5, band.size.y)
			var tint := Gpu.gradient_at(stops, float(i) / (SAMPLES - 1), fallback_color)
			var top := Color("#526264") if (i / 2) % 2 == 0 else Color("#273538")
			var bottom := Color("#273538") if (i / 2) % 2 == 0 else Color("#526264")
			draw_rect(Rect2(strip.position, Vector2(strip.size.x, strip.size.y * 0.5)), top)
			draw_rect(Rect2(strip.position + Vector2(0, strip.size.y * 0.5), Vector2(strip.size.x, strip.size.y * 0.5)), bottom)
			draw_rect(strip, tint)

	# 点をクリックして選ぶか、空き位置のダブルクリックで足す。
	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
			if not event.pressed:
				if _dragging:
					_dragging = false
					drag_ended.emit()
					accept_event()
				return
			var found := _near_point(event.position)
			if found >= 0:
				_dragging = true
				point_picked.emit(found)
				accept_event()
			elif event.double_click and plot_rect().has_point(event.position):
				point_created.emit(_data_at(event.position))
				accept_event()
		elif event is InputEventMouseMotion and _dragging:
			if event.button_mask & MOUSE_BUTTON_MASK_LEFT:
				point_dragged.emit(_data_at(event.position))
			else:
				_dragging = false
				drag_ended.emit()
			accept_event()

	# 重なった場合もクリック位置に一番近い点を選ぶ。
	func _near_point(at: Vector2) -> int:
		var closest := -1
		var distance := 9.0
		for index in keys.size():
			var next := point_position(keys[index]).distance_to(at)
			if next < distance:
				distance = next
				closest = index
		return closest

	# グラフの外へドラッグしても値は目盛りの範囲内に収める。
	func _data_at(at: Vector2) -> Vector2:
		var plot := plot_rect()
		var relative := ((at - plot.position) / plot.size).clamp(Vector2.ZERO, Vector2.ONE)
		return Vector2(relative.x * time_limit, lerpf(high, low, relative.y))
