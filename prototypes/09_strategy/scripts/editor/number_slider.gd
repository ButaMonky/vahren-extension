# 数値の入力と二段のドラッグを一つの横棒で扱う。
extends SpinBox

var scale_limit := INF
var curved := false
var initial: float
var digits := -1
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
var dragging := false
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
	add_child(strip)
	strip.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	strip.add_theme_constant_override("separation", 0)
	bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.mouse_default_cursor_shape = Control.CURSOR_HSIZE
	bar.tooltip_text = "上をドラッグ：位置で指定　下：微調整　Shift：さらに細かく　クリック：数字を入力"
	strip.add_child(bar)
	bar.draw.connect(_draw_bar)
	bar.gui_input.connect(_input_bar)
	bar.resized.connect(bar.queue_redraw)
	for symbol in ["−", "+", "↺"]:
		var button := Button.new()
		button.text = symbol
		button.flat = true
		button.mouse_filter = Control.MOUSE_FILTER_STOP
		button.focus_mode = Control.FOCUS_ALL
		button.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
		button.tooltip_text = {"−":"減らす","+":"増やす","↺":"初期値に戻す"}[symbol]
		strip.add_child(button)
		button.pressed.connect(_button.bind(symbol))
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
	var places := digits if digits >= 0 else step_decimals(step)
	var number := String.num(value, places)+suffix
	var remaining := bar.size.x-font.get_string_size(number,HORIZONTAL_ALIGNMENT_LEFT,-1,fs).x-10
	if remaining > 0: bar.draw_string(font,Vector2(4,baseline),prefix,HORIZONTAL_ALIGNMENT_LEFT,remaining,fs)
	bar.draw_string(font,Vector2(2,baseline),number,HORIZONTAL_ALIGNMENT_RIGHT,maxf(0,bar.size.x-6),fs)

func _input_bar(event: InputEvent) -> void:
	if not editable: return
	if event is InputEventMouseButton:
		if event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN] and event.pressed:
			value += _increment(event.shift_pressed) * (1 if event.button_index == MOUSE_BUTTON_WHEEL_UP else -1)
		elif event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed:
				held = true
				dragging = false
				origin = event.position
				start_value = value
			elif held:
				held = false
				if not dragging: _edit()
		else: return
	elif event is InputEventMouseMotion and held:
		var dx: float = event.position.x-origin.x
		if not dragging and absf(dx)<2: return
		dragging = true
		var high := minf(scale_limit,max_value)
		if origin.y < bar.size.y*0.5:
			var t := clampf(event.position.x/bar.size.x,0,1)
			var absolute := lerpf(min_value,high,t*t if curved else t)
			value = lerpf(start_value,absolute,0.1 if event.shift_pressed else 1.0)
		else:
			value = start_value+dx/bar.size.x*(high-min_value)*(0.01 if event.shift_pressed else 0.1)
	else: return
	bar.accept_event()

func _edit() -> void:
	if editing: return
	editing = true
	strip.hide()
	var field := formatted if formatted else get_line_edit()
	if formatted: formatted.move_to_front()
	field.mouse_filter = Control.MOUSE_FILTER_STOP
	field.self_modulate.a = 1
	field.grab_focus()
	if not formatted: field.text = str(value)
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
		strip.move_to_front()
	get_line_edit().mouse_filter = Control.MOUSE_FILTER_IGNORE
	get_line_edit().self_modulate.a = 0
	strip.show()
	bar.queue_redraw()
