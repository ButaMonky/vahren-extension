# 上部、レイヤー編集、配置のポップアップに共通の配色と書体を使う。
extends RefCounted

static var _shared: Theme


static func apply(menu: PopupMenu) -> void:
	if _shared == null:
		_shared = _build()
	menu.theme = _shared
	for child: Node in menu.find_children("*", "PopupMenu", true, false):
		(child as PopupMenu).theme = _shared


static func _build() -> Theme:
	var theme := Theme.new()
	var panel := StyleBoxFlat.new()
	panel.bg_color = Color("f9f9f9")
	panel.border_color = Color("d4d4d4")
	panel.set_border_width_all(1)
	panel.set_corner_radius_all(4)
	panel.set_content_margin_all(3)
	panel.content_margin_left = 15
	panel.content_margin_right = 17
	theme.set_stylebox("panel", "PopupMenu", panel)
	var hover := StyleBoxFlat.new()
	hover.bg_color = Color("f0f0f0")
	hover.set_corner_radius_all(3)
	theme.set_stylebox("hover", "PopupMenu", hover)
	var rule := StyleBoxLine.new()
	rule.color = Color("d7d7d7")
	theme.set_stylebox("separator", "PopupMenu", rule)
	theme.set_color("font_color", "PopupMenu", Color("161616"))
	theme.set_color("font_hover_color", "PopupMenu", Color.BLACK)
	theme.set_color("font_disabled_color", "PopupMenu", Color("999999"))
	theme.set_font("font", "PopupMenu", preload("cutscene_ui_font.gd").regular())
	theme.set_font_size("font_size", "PopupMenu", 18)
	theme.set_constant("v_separation", "PopupMenu", 10)
	theme.set_constant("h_separation", "PopupMenu", 22)
	for icon: String in ["submenu", "checked", "unchecked", "radio_checked", "radio_unchecked"]:
		var bitmap := Image.new()
		var path := "M6 3L11 8L6 13" if icon == "submenu" else "M2 8L6 12L14 4" if icon in ["checked", "radio_checked"] else ""
		bitmap.load_svg_from_string('<svg xmlns="http://www.w3.org/2000/svg" width="16" height="16"><path fill="none" stroke="#222" stroke-width="1.6" d="%s"/></svg>' % path)
		theme.set_icon(icon, "PopupMenu", ImageTexture.create_from_image(bitmap))
	return theme


# 「表示」では文字の右に空きを取り、矢印を右端に寄せる。親の行高は変えない。
static func space_view(menu: PopupMenu) -> void:
	var arrow := Image.new()
	arrow.load_svg_from_string('<svg xmlns="http://www.w3.org/2000/svg" width="90" height="16"><path fill="none" stroke="#222" stroke-width="1.6" d="M80 3L85 8L80 13"/></svg>')
	menu.add_theme_icon_override("submenu", ImageTexture.create_from_image(arrow))
	var layout := menu.get_item_submenu_node(0)
	var panel := _shared.get_stylebox("panel", "PopupMenu").duplicate() as StyleBoxFlat
	panel.content_margin_left += 12
	panel.content_margin_right += 36
	layout.add_theme_stylebox_override("panel", panel)
