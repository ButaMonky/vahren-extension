# 数値名の右端に時計を収め、横棒の始点を固定する。
extends Button

var key := Button.new()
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
		get_theme_stylebox(state).content_margin_right = margin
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
