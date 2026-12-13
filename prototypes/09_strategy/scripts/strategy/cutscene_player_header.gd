# シーン再生のフィルム記号、シーン名、閉じるボタン。
extends HBoxContainer

var close := Button.new()


func setup(title: Label, dismiss: Callable) -> void:
	custom_minimum_size.y = 26
	add_theme_constant_override("separation", 0)
	var space := Control.new()
	space.custom_minimum_size.x = 28
	space.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(space)
	title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	title.clip_text = true
	title.add_theme_font_override("font", preload("cutscene_ui_font.gd").regular())
	title.add_theme_font_size_override("font_size", 14)
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	title.size_flags_horizontal = SIZE_EXPAND_FILL
	add_child(title)
	close.name = &"StoryPlayerClose"
	close.tooltip_text = "ウィンドウを閉じる"
	close.accessibility_name = close.tooltip_text
	close.custom_minimum_size.x = 30
	close.flat = true
	close.pressed.connect(dismiss)
	close.draw.connect(_draw_close)
	add_child(close)


func _draw_close() -> void:
	var c := close.size / 2
	for direction in [Vector2(5,5), Vector2(5,-5)]:
		close.draw_line(c - direction, c + direction, Color.WHITE, 3, true)


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color("383838"))
	draw_rect(Rect2(3,3,20,20), Color.BLACK)
	for x in [3,22]:
		draw_rect(Rect2(x,3,1,20), Color("c0c0c0"))
	for x in [7,18]:
		draw_rect(Rect2(x,3,1,20), Color("808080"))
	for x in [5,20]:
		for y in range(4,22,3):
			draw_rect(Rect2(x,y,1,2), Color.WHITE)
	for y in [7,18]:
		draw_rect(Rect2(7,y,12,1), Color.WHITE)
