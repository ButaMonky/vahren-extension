# AviUtl2の色設定。上端の基準角度から時計回りに色相が増える。無彩色でも選んだ色相を覚える。
extends Control

signal color_changed(value: Color)

class Channel extends "cutscene_track_bar.gd":
	func _display_number() -> String:
		return "%.1f" % value if step < 1 else str(roundi(value))


const LABELS := ["R", "G", "B", "H", "S", "V", "A"]
const LIMITS := [255, 255, 255, 360, 100, 100, 255]
var fields: Array[Channel] = []
var hex := LineEdit.new()
var hex_visible := false:
	set(value):
		hex_visible = value
		hex.visible = value
var _value := Color.WHITE
var color: Color:
	get:
		return _value
	set(value):
		_value = value
		hue = color.h
		saturation = color.s
		_sync()
var circle_angle := 60:
	set(value):
		circle_angle = posmod(value, 360)
		queue_redraw()
var hue := 0.0
var saturation := 0.0
var center := Vector2.ZERO
var radius := 0.0
var square := Rect2()
var palette := Rect2()
var palettes: MenuButton
var _drag := ""
var edit_part := "rgb"


func _ready() -> void:
	custom_minimum_size = Vector2(284, 286)
	add_theme_font_override("font", preload("cutscene_ui_font.gd").regular())
	for i in LABELS.size():
		var field := Channel.new()
		field.name = LABELS[i]
		field.inspector_row = true
		field.max_value = LIMITS[i]
		field.step = 0.1 if i in [3, 4, 5] else 1.0
		field.value_changed.connect(_change_channel.bind(i))
		add_child(field)
		field.custom_minimum_size.x = 72
		fields.append(field)
	hex.name = "ColorCode"
	hex.visible = hex_visible
	hex.context_menu_enabled = true
	hex.add_theme_font_size_override("font_size", 12)
	hex.text_submitted.connect(_submit.bind(true))
	hex.focus_exited.connect(func(): _submit(hex.text))
	hex.gui_input.connect(_hex_key)
	add_child(hex)
	resized.connect(_layout)
	_layout()
	_sync()


func _layout() -> void:
	var column := floorf((size.x - 88) / 2)
	for i in fields.size():
		var field := fields[i]
		field.position = Vector2(84 + (column + 4 if i >= 3 else 0), 12 + (i % 3) * 24)
		field.size = Vector2(column - 16, 22)
	fields[6].position = Vector2(22, 260)
	fields[6].size.x = floorf(size.x / 2) - 28
	hex.position = Vector2(floorf(size.x / 2), 258)
	hex.size = Vector2(floorf(size.x / 2) - 6, 26)
	var side := minf(160, floorf((size.x - 16) / 16) * 8)
	palette = Rect2(size.x - side - 6, 172 - side / 2, side, side)
	radius = side / 2
	center = Vector2(floorf(palette.position.x / 2), 172)
	var half := floorf(radius * 0.625)
	square = Rect2(center - Vector2.ONE * half, Vector2.ONE * 2 * half)
	queue_redraw()


func _sync() -> void:
	if fields.is_empty():
		return
	var values := [color.r8, color.g8, color.b8, hue * 360, saturation * 100, color.v * 100, color.a8]
	for i in fields.size():
		fields[i].set_value_no_signal(values[i])
		fields[i].bar.queue_redraw()
	hex.text = "#" + color.to_html()
	queue_redraw()


func _hex_key(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		hex.text = "#" + color.to_html()
		hex.accept_event()
		hex.release_focus()


# 色設定とオブジェクト設定で同じコードを受け付ける。
static func parse_code(value: String, previous: Color) -> Color:
	var code := value.strip_edges().trim_prefix("#")
	if code.length() not in [6, 8] or not ("#" + code).is_valid_html_color():
		return previous
	var next := Color(code)
	if code.length() == 6:
		next.a = previous.a
	return next


# 同じコードもEnterなら選択全体に反映し、欄を離れただけなら変更しない。
func _submit(value: String, explicit := false) -> void:
	var next := parse_code(value, color)
	var code := value.strip_edges().trim_prefix("#")
	if code.length() in [6, 8] and ("#" + code).is_valid_html_color() and (explicit or value != "#" + color.to_html()):
		_apply(next, false, "rgba" if code.length() == 8 else "rgb", true)
	hex.text = "#" + color.to_html()
	hex.release_focus()


func _change_channel(value: float, i: int) -> void:
	var next := color
	match i:
		0: next.r8 = roundi(value)
		1: next.g8 = roundi(value)
		2: next.b8 = roundi(value)
		3: hue = value / 360.0
		4: saturation = value / 100.0
		6: next.a8 = roundi(value)
	if i in [3, 4, 5]:
		next = Color.from_hsv(hue, saturation, value / 100 if i == 5 else color.v, color.a)
	_apply(next, i in [3, 4, 5, 6], "alpha" if i == 6 else "rgb")


func _apply(next: Color, keep_hsv := false, part := "rgb", force_emit := false) -> void:
	var previous := color
	_value = next
	if not keep_hsv:
		if next.s > 0:
			hue = next.h
		saturation = next.s
	_sync()
	if force_emit or previous != color:
		edit_part = part
		color_changed.emit(color)
		edit_part = "rgb"


func _cell(column: int, row: int) -> Color:
	return Color(palettes.books[palettes.active].cells[row * 8 + column][0])


func _get_tooltip(at_position: Vector2) -> String:
	if not palette.has_point(at_position):
		return ""
	var cell := Vector2i((at_position - palette.position) * 8 / palette.size)
	var item: Array = palettes.books[palettes.active].cells[cell.y * 8 + cell.x]
	return "%s  #%s　右クリックで設定" % [item[1], item[0]]


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		_drag = ""
		if not event.pressed:
			return
		var p: Vector2 = event.position
		if palette.has_point(p):
			var cell := Vector2i((p - palette.position) * 8 / palette.size)
			_apply(Color(_cell(cell.x, cell.y), color.a), false, "rgb", true)
			accept_event()
			return
		if square.has_point(p):
			_drag = "sv"
		elif absf(p.distance_to(center) - radius + 4) <= 6:
			_drag = "h"
	elif not (event is InputEventMouseMotion and event.button_mask & MOUSE_BUTTON_MASK_LEFT):
		return
	if _drag.is_empty():
		return
	var point: Vector2 = event.position
	var light := color.v
	if _drag == "h":
		hue = fposmod(((point - center).angle() + PI / 2) / TAU + circle_angle / 360.0, 1.0)
	else:
		var uv := (point - square.position) / square.size
		saturation = clampf(uv.x, 0, 1)
		light = clampf(1 - uv.y, 0, 1)
	_apply(Color.from_hsv(hue, saturation, light, color.a), true)
	accept_event()


# 同じ座標変換で環と選択マーカーを描く。
func _circle_angle(h: float) -> float:
	return (h - circle_angle / 360.0) * TAU - PI / 2


func _draw() -> void:
	if fields.is_empty():
		return
	var font := get_theme_font("font")
	for i in fields.size():
		draw_string(font, fields[i].position + Vector2(-14, 16), LABELS[i], HORIZONTAL_ALIGNMENT_LEFT, 14, 12)
	draw_rect(Rect2(10, 12, 50, 50), Color(color, 1))
	draw_rect(Rect2(10, 12, 50, 50), Color("909090"), false)
	for i in 180:
		var angle := _circle_angle(i / 180.0)
		draw_arc(center, radius - 4, angle, angle + TAU / 180 + 0.012, 3, Color.from_hsv(i / 180.0, 1, 1), 8)
	var a := square.position
	var b := square.end
	var points := PackedVector2Array([a, Vector2(b.x, a.y), b, Vector2(a.x, b.y)])
	var tint := Color.from_hsv(hue, 1, 1)
	draw_polygon(points, PackedColorArray([Color.WHITE, tint, tint, Color.WHITE]))
	draw_polygon(points, PackedColorArray([Color(0, 0, 0, 0), Color(0, 0, 0, 0), Color.BLACK, Color.BLACK]))
	for pos: Vector2 in [center + Vector2.from_angle(_circle_angle(hue)) * (radius - 4), a + square.size * Vector2(saturation, 1 - color.v)]:
		draw_circle(pos, 4, Color.BLACK, false, 2, true)
		draw_circle(pos, 3, Color.WHITE, false, 1, true)
	var step_px := palette.size / 8
	for i in 64:
		var col := i % 8
		var row := floori(i / 8.0)
		var rect := Rect2(palette.position + Vector2(col, row) * step_px, step_px)
		draw_rect(rect, _cell(col, row))
		if palettes.books[palettes.active].cells[i][1] != "":
			draw_rect(rect.grow(-1), Color.WHITE, false, 1)
