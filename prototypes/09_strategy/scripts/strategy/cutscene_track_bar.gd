# カットシーンの数値欄。中央の値と左右の増減ボタンを同じ高さに揃える。
# 共通の数値入力、ドラッグ、Shift微調整、履歴の操作はそのまま使う。
extends "res://scripts/editor/number_slider.gd"


var inspector_row := false
var endpoint := false
var coordinate := false
var key_time := INF
var pair: HBoxContainer
var pair_active := false


# 数値の両端に増減を置き、他のエディターには影響させない。
func _ready() -> void:
	super()
	self_modulate.a = 0
	get_line_edit().add_theme_font_size_override("font_size", 12)
	get_line_edit().add_theme_stylebox_override("normal", StyleBoxEmpty.new())
	get_line_edit().add_theme_stylebox_override("read_only", StyleBoxEmpty.new())
	strip.move_child(strip.get_child(1), 0)
	strip.get_child(3).hide()
	var menu := get_line_edit().get_menu()
	menu.add_separator()
	menu.add_item("設定を初期化", 1625)
	menu.id_pressed.connect(_reset_from_menu)
	if endpoint:
		strip.get_child(0).hide()
		strip.get_child(2).hide()
	custom_minimum_size = Vector2(60 if endpoint else 94, 22 if inspector_row else 23)
	add_theme_font_size_override("font_size", 12)
	get_line_edit().alignment = HORIZONTAL_ALIGNMENT_CENTER
	for node in strip.get_children():
		if node is Button:
			node.add_theme_font_size_override("font_size", 12)
			node.custom_minimum_size.x = 11 if inspector_row else 15
			if inspector_row and node.visible:
				node.clip_text = true
				for color in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color", "font_disabled_color"]:
					node.add_theme_color_override(color, Color.TRANSPARENT)
				node.draw.connect(_draw_step.bind(node, node.text == "+"))
			for style in ["hover", "pressed", "disabled", "focus"]:
				node.add_theme_stylebox_override(style, StyleBoxEmpty.new())
			if not inspector_row:
				node.add_theme_color_override("font_color", Color("ababab"))


func _draw_step(button: Button, plus: bool) -> void:
	var ink := Color("606060") if not button.is_hovered() else Color.WHITE
	button.draw_rect(Rect2(1, 9, 9, 4), ink)
	if plus:
		button.draw_rect(Rect2(4, 6, 3, 10), ink)


# 小数部は最低2桁を確保する。
func _display_number() -> String:
	return "%.*f" % [maxi(2, step_decimals(step)), value]


# 数字に重ねてクリックしたときだけ直接入力に入る。
func _number_bounds() -> Rect2:
	var width := minf(bar.size.x, get_theme_default_font().get_string_size(_display_number(), HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x + 6)
	return Rect2((bar.size.x - width) * 0.5, 0, width, bar.size.y)


# 灰色の数値欄に現在の位置を縦線で表示する。
func _draw_bar() -> void:
	var font := get_theme_default_font()
	var bounds := Rect2(Vector2.ZERO, bar.size)
	bar.draw_rect(bounds, Color("606060"))
	if endpoint:
		var left := get_index() == 0
		var edge := 0.0 if left else bar.size.x - 2
		var inner := 3.0 if left else bar.size.x - 4
		bar.draw_rect(Rect2(edge, 0, 2, bar.size.y), Color("909090"))
		bar.draw_rect(Rect2(inner, 0, 1, bar.size.y), Color("909090"))
	elif inspector_row:
		for x in [0.0, bar.size.x - 2]:
			bar.draw_rect(Rect2(x, 0, 2, bar.size.y), Color("909090"))
	else:
		bar.draw_rect(bounds, Color("858585"), false)
	if not endpoint and max_value > min_value:
		var x := clampf(inverse_lerp(min_value, max_value, value), 0, 1) * bar.size.x
		bar.draw_line(Vector2(x, 1), Vector2(x, bar.size.y - 1), Color("373737"), 2)
	var baseline := (bar.size.y - font.get_height(12)) * 0.5 + font.get_ascent(12)
	bar.draw_string(font, Vector2(0, baseline), _display_number(), HORIZONTAL_ALIGNMENT_CENTER, bar.size.x, 12)

# 数値を直接入力するときのメニューから、その行だけを元の値に戻す。
func _reset_from_menu(id: int) -> void:
	if id != 1625 or not editable:
		return
	get_line_edit().text = str(initial)
	_button("↺")
	get_line_edit().release_focus()


# 端点の短い横棒では、押した位置からの移動量で調整する。
func _at_position(x: float, fine: bool) -> void:
	if not endpoint:
		super(x, fine)
		return
	# 2.1.21aのX・Yは12pxで120変化する。
	var unit := 10.0 if coordinate else minf(_increment(false), maxf(step, (max_value - min_value) / 100.0))
	value = start_value + (x - origin.x) * unit * (0.1 if fine else 1.0)


# 現在値の直接入力を終えたときは表示中の区間に戻す。
func _end_edit() -> void:
	super()
	if pair != null:
		show_pair(pair_active)


func show_pair(active: bool) -> void:
	pair_active = active
	if pair == null and active:
		pair = HBoxContainer.new()
		pair.add_theme_constant_override("separation", 2)
		add_child(pair)
		pair.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if pair != null:
		pair.visible = active and not editing
		strip.visible = not active and not editing
