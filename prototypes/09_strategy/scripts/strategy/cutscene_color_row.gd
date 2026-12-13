# 色コード、見本、RGBをオブジェクト設定の1行に収める。
extends Button

var dropper := preload("cutscene_eyedropper.gd").Icon.new()
var sample := Color.WHITE
var code := ""
var rgb := ""


func _init() -> void:
	custom_minimum_size.y = 22
	clip_text = true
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


func _draw() -> void:
	var font := get_theme_font("font")
	var gap := 6.0
	var width := dropper.position.x
	var box := Rect2(0, 0, width, 22)
	draw_rect(box, Color("747474") if is_hovered() else Color("606060"))
	draw_rect(box.grow(-0.5), Color.WHITE if has_focus() else Color("909090"), false, 1)
	draw_string(font, Vector2(0, 16), code, HORIZONTAL_ALIGNMENT_CENTER, width, 12)
	var chip := Rect2(width + 22 + gap, 0, 22, 22)
	draw_rect(chip, Color("909090"))
	if sample.a < 1.0:
		for i in 16:
			var tile := Vector2(i % 4, i / 4)
			draw_rect(Rect2(chip.position + Vector2.ONE + tile * 5, Vector2(5, 5)), Color("777777") if (i + i / 4) % 2 else Color("bbbbbb"))
	draw_rect(chip.grow(-1), sample)
	var start := chip.end.x + gap
	draw_string(font, Vector2(start, 16), rgb, HORIZONTAL_ALIGNMENT_LEFT, size.x - start, 12)
