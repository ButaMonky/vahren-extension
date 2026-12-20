# 数値の入力と位置に合わせるドラッグを一つの横棒で扱う。
extends SpinBox

# ドラッグを離したとき（値を決めたとき）に出す
signal released

var scale_limit := INF
var curved := false
var signed_value := false
var initial: float
var digits := -1
# 「初期値に戻す」（↺）のボタンを出すか。出さない欄ではボタンに文字を持たせない。
# ↺ は多くのフォントに無く、木に入るたびに代わりの字形を探して重くなる（帯の選択で欄を作り直すたびに効く）。
var reset_button := true
class ScaleBar extends Control:
	var picture:Texture2D
	func _make_custom_tooltip(text:String) -> Object:
		if not picture:return null
		var row:=HBoxContainer.new();var icon:=TextureRect.new();icon.texture=picture;row.add_child(icon)
		var label:=Label.new();label.text=text;row.add_child(label);return row

var bar:=ScaleBar.new()
var strip := HBoxContainer.new()
var origin := Vector2.ZERO
var start_value := 0.0
var held := false
var pending_text_click := false
var editing := false
var formatted:LineEdit

# 「〔絶対高度〕」などを受ける欄は、元の書式でキーボード入力する。
func formatted_input() -> LineEdit:
	formatted=LineEdit.new()
	add_child(formatted)
	formatted.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	formatted.self_modulate.a=0
	formatted.mouse_filter=Control.MOUSE_FILTER_IGNORE
	formatted.focus_entered.connect(_edit)
	formatted.focus_exited.connect(_end_edit)
	return formatted

func _ready() -> void:
	initial = value
	var row := get_parent()
	if prefix.is_empty() and row is HBoxContainer and get_index()>0:
		var label := row.get_child(get_index()-1) as Label
		if label:
			prefix = label.text
			if row.get_child_count()==2: label.hide()
	size_flags_horizontal |= Control.SIZE_EXPAND_FILL
	custom_minimum_size = custom_minimum_size.max(Vector2(122, 28))
	var field := get_line_edit()
	field.self_modulate.a = 0
	field.mouse_filter = Control.MOUSE_FILTER_IGNORE
	field.focus_entered.connect(_edit)
	field.focus_exited.connect(_end_edit)
	field.text_submitted.connect(func(_s): field.release_focus.call_deferred())
	field.gui_input.connect(_edit_key)
	strip.add_theme_constant_override("separation", 0)
	bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.mouse_default_cursor_shape = Control.CURSOR_HSIZE
	bar.tooltip_text = "クリック・ドラッグ：位置で指定　Shift：微調整　文字をクリック：直接入力"
	strip.add_child(bar)
	bar.draw.connect(_draw_bar)
	bar.gui_input.connect(_input_bar)
	bar.resized.connect(bar.queue_redraw)
	for symbol in ["−", "+", "↺"]:
		var button := Button.new()
		button.text = "" if symbol == "↺" and not reset_button else symbol
		button.visible = symbol != "↺" or reset_button
		button.flat = true
		button.mouse_filter = Control.MOUSE_FILTER_STOP
		button.focus_mode = Control.FOCUS_ALL
		button.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
		button.tooltip_text = {"−":"減らす","+":"増やす","↺":"初期値に戻す"}[symbol]
		strip.add_child(button)
		button.pressed.connect(_button.bind(symbol))
	# 部品をそろえてから木に入れる。木に入った後で1つずつ足すと、そのたびに大きさの計算が走る。
	add_child(strip)
	strip.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	value_changed.connect(func(_v): bar.queue_redraw())
	changed.connect(bar.queue_redraw)

func _button(symbol: String) -> void:
	if not editable: return
	if symbol == "↺": value = initial
	else: value += _increment(false) * (-1 if symbol == "−" else 1)

func _increment(fine: bool) -> float:
	return maxf(step, 1.0 if not fine else 0.1)

func _draw_bar() -> void:
	var high := minf(scale_limit, max_value)
	var fraction := clampf(inverse_lerp(min_value, high, value), 0, 1) if high > min_value else 0.0
	if curved: fraction = sqrt(fraction)
	bar.draw_rect(Rect2(Vector2.ZERO,bar.size), Color("#303946"))
	bar.draw_rect(Rect2(0,0,bar.size.x*fraction,bar.size.y), Color("#386783"))
	var font := get_theme_default_font()
	var fs := get_theme_default_font_size()
	var baseline := (bar.size.y-font.get_height(fs))*0.5+font.get_ascent(fs)
	var bounds := _number_bounds()
	var label_bounds := _label_bounds(bounds)
	if label_bounds.size.x > 0:
		bar.draw_string(font, Vector2(label_bounds.position.x, baseline), prefix, HORIZONTAL_ALIGNMENT_LEFT, label_bounds.size.x, fs)
	bar.draw_string(font, Vector2(bounds.position.x, baseline), _display_number(), HORIZONTAL_ALIGNMENT_LEFT, bounds.size.x, fs)

# 符号が必要な高さは海面より上の値にも「+」を付ける。
func _display_number() -> String:
	var places := digits if digits >= 0 else step_decimals(step)
	var sign_text := "+" if signed_value and value >= 0 else ""
	return sign_text + String.num(value, places) + suffix

# 描画と当たり判定で同じ文字の幅を使う。
func _number_bounds() -> Rect2:
	var font := get_theme_default_font()
	var fs := get_theme_default_font_size()
	var width := minf(font.get_string_size(_display_number(), HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x, maxf(0, bar.size.x - 4))
	var height := font.get_height(fs)
	return Rect2(bar.size.x - 4 - width, (bar.size.y - height) * 0.5, width, height)

# 名前も文字が見えている部分だけを直接入力の入口にする。
func _label_bounds(number_bounds: Rect2) -> Rect2:
	var width := get_theme_default_font().get_string_size(prefix, HORIZONTAL_ALIGNMENT_LEFT, -1, get_theme_default_font_size()).x
	return Rect2(4, number_bounds.position.y, clampf(width, 0, maxf(0, number_bounds.position.x - 8)), number_bounds.size.y)

# 棒の右外にも一幅ぶん目盛りを延ばし、画面内の短い移動で入力上限に届かせる。
func _at_position(x: float, fine: bool) -> void:
	var high := minf(scale_limit, max_value)
	var width := maxf(bar.size.x, 1)
	var fraction := clampf(x / maxf(width - 1, 1), 0, 1)
	if x > width: fraction += minf((x - width) / width, 1)
	var absolute: float
	if fraction > 1:
		absolute = lerpf(high, max_value, fraction - 1)
	else:
		absolute = lerpf(min_value, high, fraction * fraction if curved else fraction)
	value = lerpf(start_value, absolute, 0.1 if fine else 1.0)

func _input_bar(event: InputEvent) -> void:
	if not editable: return
	if event is InputEventMouseButton:
		if event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN] and event.pressed:
			value += _increment(event.shift_pressed) * (1 if event.button_index == MOUSE_BUTTON_WHEEL_UP else -1)
		elif event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed:
				held = true
				origin = event.position
				start_value = value
				var bounds := _number_bounds()
				pending_text_click = bounds.has_point(origin) or _label_bounds(bounds).has_point(origin)
				if not pending_text_click: _at_position(origin.x, event.shift_pressed)
			elif held:
				held = false
				if pending_text_click: _edit()
				else: released.emit()
		else: return
	elif event is InputEventMouseMotion and held:
		if pending_text_click and absf(event.position.x - origin.x) < 2: return
		pending_text_click = false
		_at_position(event.position.x, event.shift_pressed)
	else: return
	bar.accept_event()

func _edit() -> void:
	if editing: return
	editing = true
	strip.hide()
	var field := formatted if formatted else get_line_edit()
	field.mouse_filter = Control.MOUSE_FILTER_STOP
	field.self_modulate.a = 1
	field.grab_focus()
	if not formatted: field.text = ("+" if signed_value and value >= 0 else "") + str(value)
	field.select_all()

func _edit_key(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and event.keycode in [KEY_ENTER,KEY_KP_ENTER,KEY_ESCAPE]:
		if event.keycode == KEY_ESCAPE: get_line_edit().text = str(value)
		else: apply()
		get_line_edit().accept_event()
		get_line_edit().release_focus()

func _end_edit() -> void:
	editing = false
	if formatted:
		formatted.self_modulate.a=0
		formatted.mouse_filter=Control.MOUSE_FILTER_IGNORE
	get_line_edit().mouse_filter = Control.MOUSE_FILTER_IGNORE
	get_line_edit().self_modulate.a = 0
	strip.show()
	bar.queue_redraw()
