# 採色中だけ編集画面の各ウィンドウで入力を受ける。画素は確定時に一度だけ読む。
extends Control

signal picked(value: Color)
signal cancelled

var bounds: Control
var _down := false


class Icon extends Button:
	func _init() -> void:
		name = &"StoryEyedropper"
		tooltip_text = "スポイト　画面内の色を選択（Esc・右クリックで中止）"
		accessibility_name = "スポイト"
		custom_minimum_size = Vector2(22, 22)
		flat = true
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		for state in ["normal", "hover", "pressed", "disabled", "focus"]:
			add_theme_stylebox_override(state, StyleBoxEmpty.new())


	func _draw() -> void:
		var face := Rect2(Vector2.ZERO, size)
		var fill := Color("484848") if disabled else Color("a0a0a0") if is_pressed() else Color("808080") if is_hovered() else Color("606060")
		draw_rect(face, fill)
		draw_rect(face.grow(-0.5), Color("8080e0") if has_focus() else Color("909090"), false, 1)
		draw_rect(face.grow(-1.5), Color("787878"), false, 1)
		var ink := Color("909090") if disabled else Color.WHITE
		var c := size / 2
		draw_line(c + Vector2(-3, -3), c + Vector2(3, 3), ink, 1.5, true)
		draw_line(c, c + Vector2(5, -5), ink, 4, true)
		draw_polyline([c + Vector2(-2, -1), c + Vector2(-6, 3), c + Vector2(-7, 7), c + Vector2(-3, 6), c + Vector2(1, 2)], ink, 1, true)


func _ready() -> void:
	name = &"StoryColorCapture"
	mouse_default_cursor_shape = Control.CURSOR_CROSS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func _input(event: InputEvent) -> void:
	if not is_visible_in_tree() or is_queued_for_deletion():
		return
	if event is InputEventKey:
		get_viewport().set_input_as_handled()
		if event.pressed and event.keycode == KEY_ESCAPE:
			cancelled.emit()
		return
	if not event is InputEventMouseButton:
		return
	get_viewport().set_input_as_handled()
	if event.button_index == MOUSE_BUTTON_RIGHT and event.pressed:
		cancelled.emit()
	elif event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			_down = true
		elif _down:
			_sample(event.position)


func _sample(point: Vector2) -> void:
	if bounds and not bounds.get_global_rect().has_point(point):
		cancelled.emit()
		return
	var viewport := get_viewport()
	var image := viewport.get_texture().get_image()
	if image == null or image.is_empty():
		cancelled.emit()
		return
	var pixel := Vector2i((point * Vector2(image.get_size()) / viewport.get_visible_rect().size).floor())
	if Rect2i(Vector2i.ZERO, image.get_size()).has_point(pixel):
		picked.emit(image.get_pixelv(pixel))
	else:
		cancelled.emit()
