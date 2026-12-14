# 数値名の右端に時計を収め、横棒の始点を固定する。
extends Button

var key := Button.new()
var color_icon: Button
var animated := false
var at_key := false


func _init() -> void:
	custom_minimum_size = Vector2(96, 22)
	clip_text = true
	text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	add_theme_font_override("font", preload("cutscene_ui_font.gd").regular())
	add_theme_font_size_override("font_size", 13)
	add_theme_color_override("font_color", Color.WHITE)
	for state in ["normal", "hover", "pressed", "disabled", "focus"]:
		var face := StyleBoxFlat.new()
		face.bg_color = Color("747474") if state == "hover" else Color("606060")
		face.border_color = Color("909090") if state != "focus" else Color.WHITE
		face.set_border_width_all(1)
		face.draw_center = state != "focus"
		add_theme_stylebox_override(state, face)
		key.add_theme_stylebox_override(state, StyleBoxEmpty.new())
	add_child(key)
	key.set_anchors_and_offsets_preset(Control.PRESET_RIGHT_WIDE)
	key.offset_left = -22
	key.flat = true
	key.draw.connect(_draw_clock)
	for event in [mouse_entered, mouse_exited, key.mouse_entered, key.mouse_exited, key.focus_entered, key.focus_exited]:
		event.connect(_refresh_clock)


# 色設定は項目の右端に固定し、キーの時計は反対側に分ける。
func add_color_icon(action: Callable) -> void:
	color_icon = Button.new()
	color_icon.name = &"StoryColorSettings"
	color_icon.tooltip_text = "色設定を開く（複数選択時は同じ種類の色をまとめて変更）"
	color_icon.accessibility_name = "色設定"
	color_icon.flat = true
	color_icon.pressed.connect(action)
	add_child(color_icon)
	color_icon.set_anchors_and_offsets_preset(Control.PRESET_RIGHT_WIDE)
	color_icon.offset_left = -22
	for state in ["normal", "hover", "pressed", "disabled", "focus"]:
		color_icon.add_theme_stylebox_override(state, StyleBoxEmpty.new())
	color_icon.draw.connect(_draw_color_icon)
	color_icon.mouse_entered.connect(_refresh_clock)
	color_icon.mouse_exited.connect(_refresh_clock)
	key.set_anchors_and_offsets_preset(Control.PRESET_LEFT_WIDE)
	key.offset_right = 22
	_refresh_clock()


func _draw_color_icon() -> void:
	var area := Rect2(0, 1, 21, 20)
	color_icon.draw_rect(area, Color("808080") if color_icon.is_hovered() else Color("606060"))
	color_icon.draw_rect(area.grow(-0.5), Color("8080e0") if color_icon.has_focus() else Color("a0a0a0"), false, 1)
	for i in 24:
		var angle := -TAU * i / 24
		color_icon.draw_arc(Vector2(11, 11), 4.5, angle, angle - 0.3, 2.5, Color.from_hsv(i / 24.0, 1, 1), 4, true)


# 実機の枠は外周144、内周120の二重線。
func _draw() -> void:
	draw_rect(Rect2(Vector2(1.5, 1.5), size - Vector2(3, 3)), Color("787878"), false, 1)


func sync_clock(has_keys: bool, current: bool) -> void:
	if animated == has_keys and at_key == current:
		return
	animated = has_keys
	at_key = current
	_refresh_clock()


func _show_clock() -> bool:
	return key.visible and (animated or is_hovered() or key.is_hovered() or key.has_focus())


func _refresh_clock() -> void:
	var margin := 22 if _show_clock() else 1
	for state in ["normal", "hover", "pressed", "disabled"]:
		var face := get_theme_stylebox(state)
		face.content_margin_right = 22 if color_icon else margin
		if color_icon:
			face.content_margin_left = margin
	key.queue_redraw()


func _draw_clock() -> void:
	if not _show_clock():
		return
	var center := Vector2(11, 11)
	var ink := Color("ababab") if key.disabled else Color.WHITE
	key.draw_rect(Rect2(0, 1, 21, 20), Color("a0a0a0") if animated else Color("747474"))
	key.draw_circle(center, 6, ink, false, 1.5, true)
	key.draw_polyline([center + Vector2(0, -4), center, center + Vector2(4, 0)], ink, 1.5, true)
	if at_key:
		key.draw_circle(center, 1.7, ink)
