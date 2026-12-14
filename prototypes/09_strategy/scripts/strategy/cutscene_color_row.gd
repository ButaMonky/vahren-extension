# 色コード、見本、RGBをオブジェクト設定の1行に収める。色は RGB だけを見せる（半透明は物の不透明度で決める）。
extends Button

static var _edit_font: SystemFont
var presets := MenuButton.new()
var code_button := Button.new()
var field: LineEdit
var dropper := preload("cutscene_eyedropper.gd").Icon.new()
var sample := Color.WHITE
var code := ""
var rgb := ""


func _init() -> void:
	if _edit_font == null:
		_edit_font = SystemFont.new()
		_edit_font.font_names = PackedStringArray(["Consolas", "DejaVu Sans Mono", "monospace"])
	custom_minimum_size.y = 22
	clip_text = true
	code_button.name = &"StoryColorCode"
	code_button.accessibility_name = "カラーコードを入力"
	code_button.tooltip_text = "カラーコードを入力（RRGGBB）"
	code_button.mouse_default_cursor_shape = Control.CURSOR_IBEAM
	code_button.flat = true
	for state in ["normal", "hover", "pressed", "disabled", "focus"]:
		code_button.add_theme_stylebox_override(state, StyleBoxEmpty.new())
	add_child(code_button)
	for event in [code_button.mouse_entered, code_button.mouse_exited, code_button.focus_entered, code_button.focus_exited]:
		event.connect(_refresh_arrow)
	presets.name = &"StoryColorPresets"
	presets.tooltip_text = "プリセット色を選択"
	# 下端で候補がボタンの上に開く場合、同じクリックで色を確定させない。
	presets.action_mode = BaseButton.ACTION_MODE_BUTTON_RELEASE
	presets.flat = true
	for state in ["normal", "hover", "pressed", "disabled", "focus"]:
		presets.add_theme_stylebox_override(state, StyleBoxEmpty.new())
	presets.draw.connect(_draw_arrow)
	for event in [presets.mouse_entered, presets.mouse_exited, presets.focus_entered, presets.focus_exited]:
		event.connect(_refresh_arrow)
	presets.toggled.connect(_refresh_arrow.unbind(1))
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
	tooltip_text = "%s  RGB %s" % [code, rgb]
	accessibility_name = tooltip_text
	queue_redraw()


func _place_icon() -> void:
	# 標準幅ではコード96、隙間2、スポイト22。狭い欄ではRGBの幅も確保する。
	var width := clampf(size.x - 118, 60, 96)
	dropper.position = Vector2(width + 2, 0)
	presets.size = Vector2(14, 22)
	presets.position = Vector2(width - 14, 0)
	code_button.size = Vector2(presets.position.x, 22)
	if field:
		field.size = Vector2(width, 22)


func _refresh_arrow() -> void:
	queue_redraw()
	presets.queue_redraw()


func _show_arrow() -> bool:
	return not field and (presets.is_hovered() or presets.has_focus() or presets.button_pressed or code_button.is_hovered() or code_button.has_focus())


# 再構築後の色行にだけ入力欄を作る。閉じるときのフォーカス通知で二重に確定しない。
func edit_code(commit: Callable) -> void:
	if field:
		return
	field = LineEdit.new()
	field.name = &"StoryColorCodeInput"
	field.alignment = HORIZONTAL_ALIGNMENT_CENTER
	field.text = code
	field.select_all_on_focus = true
	field.add_theme_font_override("font", _edit_font)
	field.add_theme_font_size_override("font_size", 13)
	field.add_theme_constant_override("minimum_character_width", 1)
	var face := StyleBoxFlat.new()
	face.bg_color = Color("303030")
	face.border_color = Color.WHITE
	face.set_border_width_all(1)
	field.add_theme_stylebox_override("normal", face)
	field.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	add_child(field)
	field.size = Vector2(dropper.position.x - 2, 22)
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


# 代替書体でも、プリセット矢印の横で7文字を欠かさない。
func _code_size(width: float) -> int:
	var pixels := 13
	while pixels > 8 and _edit_font.get_string_size(code, HORIZONTAL_ALIGNMENT_LEFT, -1, pixels).x > width - 2:
		pixels -= 1
	return pixels


func _draw_arrow() -> void:
	if not _show_arrow():
		return
	if presets.is_hovered() or presets.has_focus():
		presets.draw_rect(Rect2(0, 1, 13, 20), Color("808080"))
	presets.draw_colored_polygon([Vector2(2, 9), Vector2(11, 9), Vector2(6.5, 14)], Color.WHITE)


func _draw() -> void:
	var font := get_theme_font("font")
	var gap := 6.0
	var width := dropper.position.x - 2
	var box := Rect2(0, 0, width, 22)
	draw_rect(box, Color("808080") if code_button.is_hovered() else Color("606060"))
	if code_button.has_focus():
		draw_rect(box.grow(-0.5), Color("8080e0"), false, 1)
	var reserve := 14 if _show_arrow() else 0
	draw_string(_edit_font, Vector2(0, 15), code, HORIZONTAL_ALIGNMENT_CENTER, width - reserve, _code_size(width - reserve))
	var chip := Rect2(dropper.position.x + 22 + gap, 0, 22, 22)
	draw_rect(chip, Color("333333") if sample.get_luminance() > 0.5 else Color("a8a8a8"))
	draw_rect(chip.grow(-1), Color(sample, 1))
	var start := chip.end.x + gap
	draw_string(font, Vector2(start, 16), rgb, HORIZONTAL_ALIGNMENT_LEFT, maxf(0, size.x - start), 13)
