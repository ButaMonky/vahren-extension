# 上部、レイヤー編集、配置のポップアップに共通の配色と書体を使う。
extends RefCounted

const ShortcutSettings := preload("cutscene_shortcuts.gd")


static var _shared: Theme
static var _arrow_image: Image
static var _spaced_arrows := {}


static func apply(menu: PopupMenu) -> void:
	if _shared == null:
		_shared = _build()
	menu.theme = _shared
	for child: Node in menu.find_children("*", "PopupMenu", true, false):
		(child as PopupMenu).theme = _shared


# 現在の割り当てを右列に表示する。既存の入力処理にはキーを登録しない。
static func shortcut_hint(menu: PopupMenu, index: int, command: String) -> void:
	var existing := menu.get_item_shortcut(index)
	if existing != null and not menu.is_item_shortcut_disabled(index):
		return
	var assigned: Array = ShortcutSettings.bindings().get(command, [])
	var text := ""
	for key: String in assigned:
		if not key.is_empty():
			text = key
			break
	if existing != null and existing.get_as_text() == text:
		return
	menu.set_item_shortcut_disabled(index, true)
	var code := OS.find_keycode_from_string(text)
	if code == KEY_NONE:
		if existing != null:
			menu.set_item_shortcut(index, null)
		return
	var hint := Shortcut.new()
	var event := InputEventKey.new()
	event.keycode = code & KEY_CODE_MASK
	event.ctrl_pressed = (code & KEY_MASK_CTRL) != 0
	event.shift_pressed = (code & KEY_MASK_SHIFT) != 0
	event.alt_pressed = (code & KEY_MASK_ALT) != 0
	event.meta_pressed = (code & KEY_MASK_META) != 0
	hint.events = [event]
	menu.set_item_shortcut(index, hint, false)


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
		if icon == "submenu":
			_arrow_image = bitmap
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


# 空白から開く追加メニュー。チェック欄がない階層でも項目名の左端をそろえる。
static func space_blank(menu: PopupMenu) -> void:
	_space_column(menu,72,false)
	var media := _named_child(menu,"メディアオブジェクトを追加")
	if media:
		_space_column(media,22,true)
		media.visibility_changed.connect(_overlap_right.bind(menu, media, 1))
		var control := _named_child(media,"オブジェクト制御")
		if control:
			_space_column(control,36,true)
			control.visibility_changed.connect(_overlap_right.bind(media, control, 6))


# 実機の右開きで重なる外枠分。左開きや画面端で補正済みの座標には触れない。
static func _overlap_right(parent: PopupMenu, child: PopupMenu, pixels: int) -> void:
	if child.visible and child.position.x == parent.position.x + parent.size.x:
		child.position -= Vector2i(pixels, 0)


static func _named_child(menu: PopupMenu, label: String) -> PopupMenu:
	for i in menu.item_count:
		if menu.get_item_text(i) == label and not menu.get_item_submenu(i).is_empty():
			return menu.get_item_submenu_node(i)
	return null


static func _space_column(menu: PopupMenu, extra: int, indent: bool) -> void:
	var panel := _shared.get_stylebox("panel","PopupMenu").duplicate() as StyleBoxFlat
	panel.border_color = Color("e5e5e5")
	panel.set_border_width_all(2)
	panel.content_margin_left = 8
	panel.content_margin_right = 8
	menu.add_theme_stylebox_override("panel",panel)
	menu.add_theme_color_override("font_disabled_color", Color("9f9f9f"))
	# 背景を左右8pxまで広げ、文字と矢印は項目の内側の余白で元の位置を保つ。
	menu.add_theme_constant_override("item_start_padding", menu.get_theme_constant("item_start_padding") + 8)
	menu.add_theme_constant_override("item_end_padding", menu.get_theme_constant("item_end_padding") + 5)
	var rule := _shared.get_stylebox("separator", "PopupMenu").duplicate() as StyleBoxLine
	rule.grow_begin = -5
	rule.grow_end = 0
	menu.add_theme_stylebox_override("separator", rule)
	# 最長項目の後ろに余白を置き、追加した項目が長ければ自然に広げる。
	var has_branch := false
	for i in menu.item_count:
		if not menu.get_item_submenu(i).is_empty():
			has_branch = true
			break
	if has_branch:
		if not _spaced_arrows.has(extra):
			var size := _arrow_image.get_size()
			var padded := Image.create(size.x+extra,size.y,false,_arrow_image.get_format())
			padded.blit_rect(_arrow_image,Rect2i(Vector2i.ZERO,size),Vector2i(extra,0))
			_spaced_arrows[extra] = ImageTexture.create_from_image(padded)
		menu.add_theme_icon_override("submenu",_spaced_arrows[extra])
	else:
		menu.add_theme_constant_override("item_end_padding",7+extra)
	if indent:
		menu.add_theme_constant_override("indent",16)
		for i in menu.item_count:
			menu.set_item_indent(i,1)
