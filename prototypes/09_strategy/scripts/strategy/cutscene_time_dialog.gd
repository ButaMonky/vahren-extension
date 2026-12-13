# 秒数とフレーム数を並べる共通入力窓。値の制約と確定処理は用途別。
extends Window

const UiFont := preload("cutscene_ui_font.gd")
var board: Control
var seconds := LineEdit.new()
var frames := LineEdit.new()
var ok := Button.new()


func _show_time(initial: float, changed: Callable, submit: Callable, extent := Vector2i(409, 106)) -> void:
	exclusive = true
	transient = true
	unresizable = true
	var border := StyleBoxFlat.new()
	border.bg_color = Color("68778c")
	border.expand_margin_top = 31
	border.expand_margin_bottom = 1
	border.set_corner_radius_all(6)
	add_theme_stylebox_override("embedded_border", border)
	add_theme_font_override("title_font", UiFont.regular())
	add_theme_font_size_override("title_font_size", 13)
	var background := ColorRect.new()
	background.color = Color("efefef")
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(background)
	_field(seconds, "秒数指定", 12, int((extent.x - 217) / 2.0))
	_field(frames, "フレーム数指定", 39, int((extent.x - 217) / 2.0))
	ok.text = "OK"
	ok.position = Vector2(extent.x - 96, extent.y - 33)
	_style(ok)
	for state in ["normal", "hover", "pressed", "disabled", "focus"]:
		var box := StyleBoxFlat.new()
		box.bg_color = Color("fbfbfb") if state == "normal" else Color("deebfa")
		box.border_color = Color("c8c8c8") if state == "normal" else Color("2979c5")
		box.set_border_width_all(1)
		box.set_corner_radius_all(4)
		if state == "focus":
			box.draw_center = false
		ok.add_theme_stylebox_override(state, box)
	ok.add_theme_color_override("font_disabled_color", Color("808080"))
	add_child(ok)
	ok.size = Vector2(84, 21)
	seconds.text = String.num(initial, 6).trim_suffix(".0")
	frames.text = str(roundi(initial * board.MARKER_FPS))
	seconds.text_changed.connect(changed.bind(false))
	frames.text_changed.connect(changed.bind(true))
	ok.pressed.connect(submit)
	seconds.text_submitted.connect(func(_value: String): submit.call())
	frames.text_submitted.connect(func(_value: String): submit.call())
	close_requested.connect(_dismiss)
	popup_centered(extent)
	seconds.grab_focus()
	seconds.select_all()


func _style(control: Control) -> void:
	control.add_theme_font_override("font", UiFont.regular())
	control.add_theme_font_size_override("font_size", 13)
	for key in ["font_color", "font_focus_color", "font_hover_color", "font_pressed_color", "caret_color"]:
		control.add_theme_color_override(key, Color.BLACK)


func _field(field: LineEdit, caption: String, y: int, x: int) -> void:
	var label := Label.new()
	label.text = caption
	label.position = Vector2(x - 83, y + 1)
	_style(label)
	add_child(label)
	_style(field)
	field.position = Vector2(x, y)
	field.add_theme_color_override("selection_color", Color("0078d7"))
	field.add_theme_color_override("font_selected_color", Color.WHITE)
	for state in ["normal", "read_only", "focus"]:
		var box := StyleBoxFlat.new()
		box.bg_color = Color.WHITE
		box.border_color = Color("656565")
		box.set_border_width_all(1)
		box.content_margin_left = 3
		box.draw_center = state != "focus"
		field.add_theme_stylebox_override(state, box)
	add_child(field)
	field.size = Vector2(300, 21)
func _dismiss() -> void:
	hide()
	queue_free()


func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		set_input_as_handled()
		_dismiss()
