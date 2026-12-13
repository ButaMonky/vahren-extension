# 色コード、見本、RGBをオブジェクト設定の1行に収める。
extends Button

var presets := MenuButton.new()
var code_button := Button.new()
var field: LineEdit
var dropper := preload("cutscene_eyedropper.gd").Icon.new()
var sample := Color.WHITE
var code := ""
var rgb := ""


func _init() -> void:
	custom_minimum_size.y = 22
	clip_text = true
	code_button.name = &"StoryColorCode"
	code_button.accessibility_name = "カラーコードを入力"
	code_button.tooltip_text = "カラーコードを入力（RRGGBB または RRGGBBAA）"
	code_button.mouse_default_cursor_shape = Control.CURSOR_IBEAM
	code_button.flat = true
	for state in ["normal", "hover", "pressed", "disabled", "focus"]:
		code_button.add_theme_stylebox_override(state, StyleBoxEmpty.new())
	add_child(code_button)
	for event in [code_button.mouse_entered, code_button.mouse_exited, code_button.focus_entered, code_button.focus_exited]:
		event.connect(queue_redraw)
	presets.name = &"StoryColorPresets"
	presets.tooltip_text = "プリセット色を選択"
	presets.flat = true
	for state in ["normal", "hover", "pressed", "disabled", "focus"]:
		presets.add_theme_stylebox_override(state, StyleBoxEmpty.new())
	presets.draw.connect(_draw_arrow)
	add_child(presets)
	add_child(dropper)
	dropper.size = Vector2(22, 22)
	resized.connect(_place_icon)
	for state in ["normal", "hover", "pressed", "disabled", "focus"]:
		add_theme_stylebox_override(state, StyleBoxEmpty.new())
	add_theme_font_override("font", preload("cutscene_ui_font.gd").regular())


func show_value(value: String) -> void:
	var next := Color.from_string(value, Color.TRANSPARENT)
	if code != "" and sample == next:
		return
	sample = next
	code = "#" + sample.to_html(false)
	rgb = "%d,%d,%d" % [sample.r8, sample.g8, sample.b8]
	tooltip_text = "#%s  RGB %s  α %d" % [sample.to_html(), rgb, sample.a8]
	accessibility_name = tooltip_text
	queue_redraw()


func _place_icon() -> void:
	dropper.position = Vector2(minf(90, floorf(size.x / 2) - 23), 0)
	presets.size = Vector2(14, 22)
	presets.position = Vector2(dropper.position.x - 14, 0)
	code_button.size = Vector2(presets.position.x, 22)
	if field:
		field.size = Vector2(dropper.position.x, 22)


# 再構築後の色行にだけ入力欄を作る。閉じるときのフォーカス通知で二重に確定しない。
func edit_code(commit: Callable) -> void:
	if field:
		return
	field = LineEdit.new()
	field.name = &"StoryColorCodeInput"
	field.alignment = HORIZONTAL_ALIGNMENT_CENTER
	field.text = code
	field.select_all_on_focus = true
	field.add_theme_font_override("font", get_theme_font("font"))
	field.add_theme_font_size_override("font_size", 12)
	field.add_theme_constant_override("minimum_character_width", 1)
	var face := StyleBoxFlat.new()
	face.bg_color = Color("303030")
	face.border_color = Color.WHITE
	face.set_border_width_all(1)
	field.add_theme_stylebox_override("normal", face)
	field.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	add_child(field)
	field.size = Vector2(dropper.position.x, 22)
	field.gui_input.connect(_code_key)
	field.text_submitted.connect(func(_text: String): field.release_focus())
	field.focus_exited.connect(_finish_code.bind(commit))
	field.grab_focus()
	field.select_all()


func _code_key(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		field.accept_event()
		field.text = code
		field.release_focus()


func _finish_code(commit: Callable) -> void:
	var input := field
	field = null
	input.hide()
	input.queue_free()
	if not is_inside_tree() or not commit.is_valid():
		return
	var next := preload("cutscene_color_picker.gd").parse_code(input.text, sample)
	if next.to_html() != sample.to_html():
		commit.call(next)


func _draw_arrow() -> void:
	if presets.is_hovered() or presets.has_focus():
		presets.draw_rect(Rect2(0, 1, 13, 20), Color("808080"))
	presets.draw_colored_polygon([Vector2(2, 9), Vector2(11, 9), Vector2(6.5, 14)], Color.WHITE)


func _draw() -> void:
	var font := get_theme_font("font")
	var gap := 6.0
	var width := dropper.position.x
	var box := Rect2(0, 0, width, 22)
	draw_rect(box, Color("747474") if code_button.is_hovered() else Color("606060"))
	draw_rect(box.grow(-0.5), Color.WHITE if code_button.has_focus() else Color("909090"), false, 1)
	draw_string(font, Vector2(0, 16), code, HORIZONTAL_ALIGNMENT_CENTER, width - 14, 12)
	var chip := Rect2(width + 22 + gap, 0, 22, 22)
	draw_rect(chip, Color("909090"))
	if sample.a < 1.0:
		for i in 16:
			var tile := Vector2(i % 4, i / 4)
			draw_rect(Rect2(chip.position + Vector2.ONE + tile * 5, Vector2(5, 5)), Color("777777") if (i + i / 4) % 2 else Color("bbbbbb"))
	draw_rect(chip.grow(-1), sample)
	var start := chip.end.x + gap
	draw_string(font, Vector2(start, 16), rgb, HORIZONTAL_ALIGNMENT_LEFT, size.x - start, 12)
