# ユニットの情報パネル（見るだけ）。中身の文は unit_profile.gd が作り、ここは窓に並べるだけ。
#   編成画面（test_battle_picker.gd）と戦闘画面（main.gd、一時停止中にユニットをクリック）の両方で使う。
#   show_unit(兵種の定義, 属性の一覧, rules, 戦闘中の今の値) で開く。閉じるボタンか hide() で閉じる。
extends PanelContainer

const UnitProfile := preload("res://scripts/unit_profile.gd")

const TITLE_COLOR := Color("#efd189")
const PANEL_SIZE := Vector2(460, 560)

var _body := VBoxContainer.new()
var _font: Font


func _init() -> void:
	visible = false
	custom_minimum_size = PANEL_SIZE
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.05, 0.06, 0.1, 0.94)
	style.border_color = Color(0.7, 0.75, 0.9, 0.9)
	style.set_border_width_all(1)
	style.set_corner_radius_all(6)
	style.set_content_margin_all(12)
	add_theme_stylebox_override("panel", style)
	var outer := VBoxContainer.new()
	add_child(outer)
	var close := Button.new()
	close.text = "閉じる"
	close.size_flags_horizontal = Control.SIZE_SHRINK_END
	close.pressed.connect(hide)
	outer.add_child(close)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	outer.add_child(scroll)
	_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_body)


func set_font(font: Font) -> void:
	_font = font


func show_unit(def: Dictionary, attributes: Dictionary, rules: Dictionary, live := {}) -> void:
	for child in _body.get_children():
		child.queue_free()
	for section: Dictionary in UnitProfile.sections(def, attributes, rules, live):
		if not String(section.title).is_empty():
			_body.add_child(_label(String(section.title), 16, TITLE_COLOR))
		_body.add_child(_label("\n".join(PackedStringArray(section.lines)), 15, Color.WHITE))
	visible = true


func _label(text: String, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	if _font != null:
		label.add_theme_font_override("font", _font)
	return label
