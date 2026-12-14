# メディアエクスプローラー4枠の共通描画。素材の読み込みは一覧描画から切り離す。
extends RefCounted

const UiFont := preload("cutscene_ui_font.gd")
const Canvas := preload("cutscene_canvas.gd")
const Psd := preload("cutscene_psd_import.gd")
const Media := preload("cutscene_media_import.gd")
const ICONS := {
	"folder": '<path fill="#ffb629" d="M0 4H7L10 7H22V21H0Z"/><path fill="#ffe394" d="M0 7H22V20H0Z"/><path fill="#ffd05c" d="M0 14H22V20H0Z"/>',
	"file": '<path stroke="#adb4bd" fill="#fff" d="M5 2H15L20 7V22H5Z"/><path stroke="#adb4bd" fill="none" d="M15 2V7H20"/>',
	"image": '<rect x="7" y="8" width="11" height="9" rx="1" fill="#7ed8ed"/><path fill="#237962" d="M7 17L11 11L14 15L16 13L18 17Z"/>',
	"audio": '<path stroke="#7557be" stroke-width="2" fill="none" d="M10 16V10L16 9V15"/><circle cx="9" cy="16" r="2" fill="#7557be"/><circle cx="15" cy="15" r="2" fill="#7557be"/>',
	"video": '<rect x="7" y="8" width="11" height="10" fill="#556880"/><path fill="white" d="M11 10L15 13L11 16Z"/>',
}
static var _icons := {}


static func file_icon(entry: String, folder: bool) -> Texture2D:
	var kind := "file"
	if folder:
		kind = "folder"
	else:
		var extension := entry.get_extension().to_lower()
		if extension in Canvas.IMAGE_EXTENSIONS or extension in Psd.EXTENSIONS or extension == "gif":
			kind = "image"
		elif extension in Canvas.AUDIO_EXTENSIONS:
			kind = "audio"
		elif Media.INPUT_FORMATS.has(extension):
			kind = "video"
	if not _icons.has(kind):
		var image := Image.new()
		var body: String = ICONS[kind]
		if kind not in ["folder","file"]:
			body = ICONS.file + body
		image.load_svg_from_string('<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24">%s</svg>' % body)
		_icons[kind] = ImageTexture.create_from_image(image)
	return _icons[kind]


static func _box(color: String, border := 0) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = Color(color)
	box.border_color = Color("909090")
	box.set_border_width_all(border)
	return box


# アイコンの描画名と読み上げ名は変えず、2.1.21a のホバー文だけを使う。
static func navigation(bar: Control, label: String, action: Callable) -> Button:
	var button := Button.new()
	button.custom_minimum_size = Vector2(28,28)
	button.tooltip_text = {
		"戻る": "前に戻る",
		"進む": "次に移動",
		"上へ": "親のフォルダに移動",
		"ブックマーク": "ブックマークを表示",
	}.get(label, label)
	button.accessibility_name = label
	for state in ["normal", "hover", "pressed", "disabled"]:
		var color: String = {"hover":"808080","pressed":"a0a0a0"}.get(state,"606060")
		button.add_theme_stylebox_override(state,_box(color,2))
	button.draw.connect(_draw_navigation.bind(button,label))
	button.pressed.connect(action)
	bar.add_child(button)
	return button


static func _draw_navigation(button: Button, label: String) -> void:
	button.draw_rect(Rect2(1.5,1.5,25,25), Color("787878"), false, 1)
	if label == "ブックマーク":
		button.draw_polyline(PackedVector2Array([Vector2(5,21),Vector2(5,7),Vector2(11,7),Vector2(14,10),Vector2(23,10),Vector2(23,21),Vector2(5,21),Vector2(5,19)]),Color.WHITE,2.6,true)
		return
	var angle: float = {"戻る":0.0,"進む":PI,"上へ":PI/2}[label]
	button.draw_set_transform(Vector2(14,14),angle)
	button.draw_line(Vector2(-7,0), Vector2(8,0), Color.WHITE, 2.8, true)
	button.draw_polyline(PackedVector2Array([Vector2(-1,-6),Vector2(-7,0),Vector2(-1,6)]),Color.WHITE,2.8,true)
	for p in [Vector2(-1,-6),Vector2(-1,6),Vector2(8,0)]:
		button.draw_circle(p,1.4,Color.WHITE,true,-1,true)


static func address(path: LineEdit) -> void:
	path.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	path.expand_to_text_length = false
	path.add_theme_constant_override("minimum_character_width", 1)
	path.add_theme_font_size_override("font_size", 12)
	var mono := SystemFont.new()
	mono.font_names = PackedStringArray(["Consolas","Courier New"])
	mono.font_weight = 700
	path.add_theme_font_override("font", mono)
	path.add_theme_color_override("font_color", Color.WHITE)
	var box := _box("202020",1)
	box.content_margin_left = 3
	box.content_margin_right = 3
	path.add_theme_stylebox_override("normal", box)


static func listing(heading: Label, files: ItemList) -> void:
	heading.text = "名前"
	heading.custom_minimum_size.y = 41
	heading.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	heading.add_theme_font_override("font",UiFont.regular())
	heading.add_theme_font_size_override("font_size",18)
	heading.add_theme_color_override("font_color", Color("385682"))
	var head := _box("ffffff")
	head.content_margin_left = 45
	heading.add_theme_stylebox_override("normal", head)
	files.size_flags_vertical = Control.SIZE_EXPAND_FILL
	files.select_mode = ItemList.SELECT_MULTI
	files.add_theme_color_override("guide_color",Color.TRANSPARENT)
	files.fixed_icon_size = Vector2i(24,24)
	files.add_theme_font_override("font", UiFont.regular())
	files.add_theme_font_size_override("font_size",18)
	var paper := _box("ffffff")
	paper.content_margin_left = 24
	paper.content_margin_top = 6
	files.add_theme_stylebox_override("panel", paper)
	for state in ["font_color","font_hovered_color","font_selected_color"]:
		files.add_theme_color_override(state, Color.BLACK)
	for style in ["selected", "selected_focus", "hovered", "hovered_selected", "hovered_selected_focus"]:
		files.add_theme_stylebox_override(style, _box("e5f3ff" if style=="hovered" else "cce8ff"))
	files.add_theme_constant_override("h_separation",9)
	files.add_theme_constant_override("v_separation",18)
