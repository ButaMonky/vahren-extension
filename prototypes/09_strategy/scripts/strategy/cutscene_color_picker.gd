# AviUtl2の色設定。上端の基準角度から時計回りに色相が増える。無彩色でも選んだ色相を覚える。
# 色は RGB だけを扱う。半透明は物の「不透明度」の項目で決める。前のデータに入っている色の透明度は変えずに残す。
extends Control

signal color_changed(value: Color)

class Channel extends "cutscene_track_bar.gd":
	func _display_number() -> String:
		return "%.1f" % value if step < 1 else str(roundi(value))


const LABELS := ["R", "G", "B", "H", "S", "V"]
const LIMITS := [255, 255, 255, 360, 100, 100]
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
var _wheel_diameter := 0
var _wheel_thickness := 0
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
	hex.position = Vector2(floorf(size.x / 2), 258)
	hex.size = Vector2(floorf(size.x / 2) - 6, 26)
	var side := clampf(floorf((size.x - 16) / 16) * 8, 0, 160)
	palette = Rect2(size.x - side - 6, 172 - side / 2, side, side)
	center = Vector2(floorf(palette.position.x / 2), 172)
	# 色相環の領域は、開発版ではパレットと同じ辺長を仮に採用する。
	_wheel_diameter = maxi(0, int(side) - 2)
	_wheel_thickness = _wheel_diameter >> 3
	radius = _wheel_diameter / 2.0
	var square_width := PackedFloat32Array([(_wheel_diameter - 2 * _wheel_thickness) * 0.7071067691])
	var square_side := maxi(0, int(square_width[0]) - 4)
	var offset := (_wheel_diameter - square_side) >> 1
	square = Rect2(center + Vector2.ONE * (offset - radius), Vector2.ONE * square_side)
	queue_redraw()


func _sync() -> void:
	if fields.is_empty():
		return
	var values := [color.r8, color.g8, color.b8, hue * 360, saturation * 100, color.v * 100]
	for i in fields.size():
		fields[i].set_value_no_signal(values[i])
		fields[i].bar.queue_redraw()
	hex.text = "#" + color.to_html(false)
	queue_redraw()


func _hex_key(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		hex.text = "#" + color.to_html(false)
		hex.accept_event()
		hex.release_focus()


# 色設定とオブジェクト設定で同じコードを受け付ける。色コードは6桁（RRGGBB）。
# 前のデータの8桁（RRGGBBAA）は後ろの2桁を無視して6桁として読む。透明度は元の値を残す。
static func parse_code(value: String, previous: Color) -> Color:
	if not valid_code(value):
		return previous
	return Color(Color(value.strip_edges().trim_prefix("#").left(6)), previous.a)


static func valid_code(value: String) -> bool:
	var code := value.strip_edges().trim_prefix("#")
	return code.length() in [6, 8] and ("#" + code).is_valid_html_color()


# 同じコードもEnterなら選択全体に反映し、欄を離れただけなら変更しない。
func _submit(value: String, explicit := false) -> void:
	var next := parse_code(value, color)
	if valid_code(value) and (explicit or next.to_html(false) != color.to_html(false)):
		_apply(next, false, "rgb", true)
	hex.text = "#" + color.to_html(false)
	hex.release_focus()


func _change_channel(value: float, i: int) -> void:
	var next := color
	match i:
		0: next.r8 = roundi(value)
		1: next.g8 = roundi(value)
		2: next.b8 = roundi(value)
		3: hue = value / 360.0
		4: saturation = value / 100.0
	if i in [3, 4, 5]:
		next = Color.from_hsv(hue, saturation, value / 100 if i == 5 else color.v, color.a)
	_apply(next, i in [3, 4, 5])


func _apply(next: Color, keep_hsv := false, part := "rgb", force_emit := false) -> void:
	var previous := color
	# 透明度0（何も描かない色。名前の板の既定など）に色を選んだときは、見えるように不透明にする。
	if next.a == 0.0 and next.to_html(false) != previous.to_html(false):
		next.a = 1.0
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
	# 編集中の色ではなく、ポインターの下にあるマスの色と所属パレットを示す。
	var book: Dictionary = palettes.books[palettes.active]
	var item: Array = book.cells[cell.y * 8 + cell.x]
	var shade := Color(item[0])
	var preset: String = "プリセット名 : %s\n" % item[1] if item[1] != "" else ""
	var note: String = "　" + item[2] if item.size() > 2 and item[2] != "" else ""
	return "%sパレット : %s\nR : %d\nG : %d\nB : %d\n#%s%s　右クリックでメニュー" % [
		preset, book.name, shade.r8, shade.g8, shade.b8, item[0], note]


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
		_drag = _wheel_hit(p)
	elif not (event is InputEventMouseMotion and event.button_mask & MOUSE_BUTTON_MASK_LEFT):
		return
	if _drag.is_empty() or not square.has_area():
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


# 色相環と四角までの整数距離を比較する。どちらも9未満でなければ選ばず、同点では四角を選ぶ。
func _wheel_hit(point: Vector2) -> String:
	if not square.has_area():
		return ""
	var local := Vector2i(point - center + Vector2.ONE * radius)
	var offset := (_wheel_diameter - int(square.size.x)) >> 1
	var end := offset + int(square.size.x)
	var distance := int((Vector2(local) - Vector2.ONE * radius).length())
	var ring := absi(distance - ((_wheel_diameter - _wheel_thickness) >> 1)) - (_wheel_thickness >> 1)
	var sv := maxi(maxi(offset - local.x, local.x - end), maxi(offset - local.y, local.y - end))
	if mini(ring, sv) >= 9:
		return ""
	return "sv" if sv <= ring else "h"


# 描画は線の中心から両側に広がるので、実機の外半径から環の半幅を引く。
func _wheel_centerline() -> float:
	return radius - _wheel_thickness / 2.0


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
	if square.has_area():
		var reach := _wheel_centerline()
		for i in 180:
			var angle := _circle_angle(i / 180.0)
			draw_arc(center, reach, angle, angle + TAU / 180 + 0.012, 3, Color.from_hsv(i / 180.0, 1, 1), _wheel_thickness)
		var a := square.position
		var b := square.end
		var points := PackedVector2Array([a, Vector2(b.x, a.y), b, Vector2(a.x, b.y)])
		var tint := Color.from_hsv(hue, 1, 1)
		draw_polygon(points, PackedColorArray([Color.WHITE, tint, tint, Color.WHITE]))
		draw_polygon(points, PackedColorArray([Color(0, 0, 0, 0), Color(0, 0, 0, 0), Color.BLACK, Color.BLACK]))
		for pos: Vector2 in [center + Vector2.from_angle(_circle_angle(hue)) * reach, a + square.size * Vector2(saturation, 1 - color.v)]:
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
