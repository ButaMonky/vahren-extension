# 設定見出しの小ボタン。線と面から描き、記号フォントに依存させない。
extends Button

var symbol: String


func _init(key: String, hint: String, action: Callable = Callable()) -> void:
	symbol = key
	name = "StoryHeading" + key.capitalize()
	tooltip_text = hint
	accessibility_name = hint
	custom_minimum_size = Vector2({"camera": 24, "light": 20, "visible": 26}.get(key, 22), 24)
	flat = true
	disabled = not action.is_valid()
	if not disabled:
		pressed.connect(action)
		toggle_mode = true
	for state in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
		add_theme_stylebox_override(state, StyleBoxEmpty.new())


func _draw() -> void:
	var ink := Color("909090") if disabled or (symbol != "visible" and not button_pressed) else Color.WHITE
	if disabled and symbol in ["list", "cycle"]:
		ink = Color.WHITE
	if not disabled and is_hovered():
		draw_rect(Rect2(Vector2.ZERO, size), Color("606060"))
	var c := size / 2
	match symbol:
		"camera":
			for x in [-3, 3]:
				draw_circle(c + Vector2(x, -4), 2.4, ink, false, 1.5, true)
			draw_rect(Rect2(c + Vector2(-6, -1), Vector2(10, 6)), ink)
			draw_colored_polygon([c + Vector2(4, 2), c + Vector2(7, -1), c + Vector2(7, 5)], ink)
		"link":
			draw_set_transform(c, -PI / 4)
			for x in [-4, 4]:
				draw_arc(Vector2(x, 0), 3, 0, TAU, 18, ink, 1.6, true)
			draw_line(Vector2(-4, 0), Vector2(4, 0), ink, 1.6, true)
		"light":
			draw_circle(c, 3, ink, false, 1.5, true)
			for i in 8:
				var ray := Vector2.RIGHT.rotated(i * TAU / 8)
				draw_line(c + ray * 4, c + ray * 7, ink, 1.2, true)
			draw_line(c - Vector2(6, 7), c + Vector2(6, 7), ink, 1.6, true)
		"list":
			for y in [-5, 0, 5]:
				draw_circle(c + Vector2(-5, y), 1.5, ink, true, -1, true)
				draw_rect(Rect2(c + Vector2(-2, y - 1), Vector2(8, 2)), ink)
		"cycle":
			for sign_x in [-1, 1]:
				var start := PI if sign_x == 1 else 0.0
				draw_arc(c, 5, start, start + PI * 0.73, 16, ink, 1.6, true)
				draw_colored_polygon([c + Vector2(4, -3) * sign_x, c + Vector2(0, -3) * sign_x,
					c + Vector2(3, -7) * sign_x], ink)
		"lock":
			c.x += 1
			draw_arc(c + Vector2(0, -3), 2.8, PI, TAU, 16, ink, 1.5, true)
			draw_rect(Rect2(c + Vector2(-4, -2), Vector2(8, 7)), ink)
			draw_rect(Rect2(c + Vector2(-3, -4), Vector2(1, 2)), ink)
			if button_pressed:
				draw_rect(Rect2(c + Vector2(2, -4), Vector2(1, 2)), ink)
			draw_rect(Rect2(c + Vector2(-1, 1), Vector2(2, 1)), Color("383838"))
		"visible":
			draw_rect(Rect2(0, 4, 16, 16), Color("606060"))
			draw_rect(Rect2(0, 4, 16, 16), Color("909090"), false, 2)
			if button_pressed:
				draw_polyline([Vector2(3, 12), Vector2(7, 16), Vector2(13, 8)], ink, 2, true)
