# プレビュー編集とシーン再生で共用する操作列。
extends RefCounted

const Icons := preload("cutscene_transport_icons.gd")


# 操作できないものは無効表示にする。
static func key_for(row: Control, symbol: String, hint: String, action: Callable) -> Button:
	var key := Button.new()
	key.text = symbol
	key.tooltip_text = hint
	key.custom_minimum_size = Vector2(28, 28)
	key.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	key.clip_text = true
	key.add_theme_font_size_override("font_size", 8)
	for state in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_disabled_color", "font_focus_color"]:
		key.add_theme_color_override(state, Color.TRANSPARENT)
	key.draw.connect(_draw_key.bind(key))
	var box := StyleBoxFlat.new()
	box.bg_color = Color("606060")
	box.border_color = Color("909090")
	box.set_border_width_all(2)
	if symbol in ["♪", "⊕", "☷"]:
		key.custom_minimum_size.x = 22
		key.flat = true
	for state in ["normal", "hover", "pressed", "disabled"]:
		var face := box.duplicate() as StyleBoxFlat
		if state == "hover":
			face.bg_color = Color("808080")
		elif state == "pressed":
			face.bg_color = Color("a0a0a0")
		elif state == "disabled":
			face.bg_color = Color("484848")
		key.add_theme_stylebox_override(state, face)
	key.disabled = not action.is_valid()
	if not key.disabled:
		key.pressed.connect(action)
	row.add_child(key)
	return key


# フォントに依存しないコマ移動・セクション移動・範囲設定の記号。
static func _draw_key(key: Button) -> void:
	var ink := Color("909090") if key.disabled else Color.WHITE
	var center := (key.size / 2).floor()
	if not key.flat and key.get_draw_mode() == BaseButton.DRAW_NORMAL:
		key.draw_rect(Rect2(Vector2(1.5, 1.5), key.size - Vector2(3, 3)), Color("787878"), false, 1)
	match key.text:
		"続ける":
			key.draw_string(key.get_theme_font("font"), Vector2(0, center.y + 3), key.text, HORIZONTAL_ALIGNMENT_CENTER, key.size.x, 8, ink)
		"Ⅱ":
			for x in [-6, 2]:
				key.draw_rect(Rect2(center + Vector2(x, -7), Vector2(4, 14)), ink)
		_:
			var origin := center - Vector2(14, 14)
			if key.flat:
				origin.x = {"♪": 0, "⊕": -4, "☷": -6}[key.text]
			key.draw_texture(Icons.texture(key.text), origin, ink)


# つまみの中心を現在時刻に合わせ、背景の中央に6pxの溝を描く。
static func setup_scrub(scrub: HSlider) -> void:
	var track := StyleBoxFlat.new()
	track.bg_color = Color("484848")
	track.content_margin_top = 3
	track.content_margin_bottom = 3
	for state in ["slider", "grabber_area", "grabber_area_highlight"]:
		scrub.add_theme_stylebox_override(state, track)
	for state in ["grabber", "grabber_highlight"]:
		var thumb := GradientTexture2D.new()
		thumb.width = 12
		thumb.height = 32
		thumb.gradient = Gradient.new()
		var fill := Color("606060") if state == "grabber" else Color("909090")
		thumb.gradient.colors = PackedColorArray([fill, fill])
		scrub.add_theme_icon_override(state, thumb)
