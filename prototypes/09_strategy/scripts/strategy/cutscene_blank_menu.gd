# レイヤー編集の空白メニュー。順序は AviUtl2 2.1.21a の実機記録。
extends RefCounted

const Selection := preload("cutscene_object_selection.gd")
const MENU := "res://scripts/strategy/cutscene_blank_menu.json"
const MEDIA := "メディアオブジェクトを追加"
const OPTIONS := "オプション"
const SWITCHES := {
	"音声波形の表示": "show_waveform",
	"マウスホイールで縦スクロール(レイヤー)": "wheel_vertical",
	"マウスホイールの拡大縮小を現在のフレーム基準にする": "wheel_playhead",
}
const TRACKS := {
	"画像ファイル": "background", "音声ファイル": "audio", "テキスト": "text",
	"カメラ制御": "camera", "パーティクル出力": "particle", "シーン": "composition",
}


static func build(board: Control, layer: int, at: float, can_place: bool) -> PopupMenu:
	var entries: Array = JSON.parse_string(FileAccess.get_file_as_string(MENU))
	var menu := PopupMenu.new()
	menu.name = &"StoryAddObjectMenu"
	_fill(menu, entries, "", board, layer, at, can_place)
	board._panel_layout.append_menu(menu, "timeline")
	style_popup(menu)
	return menu


# 空白・時間目盛・横倍率の末尾は同じ実機記録を持つ。
static func append_view(menu: PopupMenu, board: Control) -> void:
	var entries: Array = JSON.parse_string(FileAccess.get_file_as_string(MENU))
	_fill(menu, entries.slice(entries.find("グリッド(BPM)の表示")), "", board, 0, 0.0, false)
	board._panel_layout.append_menu(menu, "timeline")
	style_popup(menu)


static func _fill(menu: PopupMenu, entries: Array, parent: String, board: Control, layer: int, at: float, can_place: bool) -> void:
	for entry: Variant in entries:
		var label: String = entry[0] if entry is Array else entry
		if menu.item_count > 0 and parent.is_empty() and label in ["貼り付け", "選択範囲を切り取り", "オブジェクト選択", "グリッド(BPM)の表示", OPTIONS]:
			menu.add_separator()
		var index := menu.item_count
		if entry is Array:
			var child := PopupMenu.new()
			var branch := label if parent.is_empty() else parent
			_fill(child, entry[1], branch, board, layer, at, can_place)
			menu.add_submenu_node_item(label, child)
			if label == "オブジェクト選択":
				menu.set_item_disabled(index, not Selection.available(board, Selection.Mode.ALL))
			continue
		var action := Callable()
		if SWITCHES.has(label):
			menu.add_check_item(label)
			menu.set_item_checked(index, board._timeline.get(SWITCHES[label]))
			action = _toggle.bind(board._timeline, SWITCHES[label])
		else:
			menu.add_item(label)
			if parent == MEDIA and TRACKS.has(label) and can_place:
				if label != "シーン" or not board._available_compositions().is_empty():
					action = board._add_at_layer.bind(TRACKS[label], layer, at)
			elif parent == "オブジェクト選択" and Selection.COMMANDS.has(label):
				var mode: int = Selection.COMMANDS[label]
				if Selection.available(board, mode):
					action = Selection.apply.bind(board, mode)
			elif parent.is_empty() and label == "貼り付け" and board._last_copy_was_bands and not board._band_clipboard.is_empty():
				action = board._paste_at_layer.bind(layer, at)
		menu.set_item_disabled(index, not action.is_valid())
		if action.is_valid():
			menu.set_item_metadata(index, action)
	menu.index_pressed.connect(_activate.bind(menu))


static func _activate(index: int, menu: PopupMenu) -> void:
	if menu.is_item_disabled(index):
		return
	var action: Variant = menu.get_item_metadata(index)
	if action is Callable and action.is_valid():
		action.call()


static func _toggle(line: Control, property: String) -> void:
	line.set(property, not line.get(property))
	line.queue_redraw()


# 実機の明るいポップアップ。子メニューにも同じ色と余白を使う。
static func style_popup(menu: PopupMenu) -> void:
	var theme := Theme.new()
	var panel := StyleBoxFlat.new()
	panel.bg_color = Color("fafafa")
	panel.border_color = Color("d4d4d4")
	panel.set_border_width_all(1)
	panel.set_corner_radius_all(4)
	panel.set_content_margin_all(6)
	theme.set_stylebox("panel", "PopupMenu", panel)
	var hover := StyleBoxFlat.new()
	hover.bg_color = Color("eeeeee")
	hover.set_corner_radius_all(3)
	theme.set_stylebox("hover", "PopupMenu", hover)
	var rule := StyleBoxLine.new()
	rule.color = Color("d8d8d8")
	theme.set_stylebox("separator", "PopupMenu", rule)
	theme.set_color("font_color", "PopupMenu", Color("161616"))
	theme.set_color("font_hover_color", "PopupMenu", Color.BLACK)
	theme.set_color("font_disabled_color", "PopupMenu", Color("999999"))
	theme.set_font_size("font_size", "PopupMenu", 17)
	theme.set_constant("v_separation", "PopupMenu", 10)
	theme.set_constant("h_separation", "PopupMenu", 12)
	for icon: String in ["submenu", "checked", "unchecked"]:
		var bitmap := Image.new()
		var path := "M6 3L11 8L6 13" if icon == "submenu" else "M2 8L6 12L14 4" if icon == "checked" else ""
		bitmap.load_svg_from_string('<svg xmlns="http://www.w3.org/2000/svg" width="16" height="16"><path fill="none" stroke="#222" stroke-width="1.6" d="%s"/></svg>' % path)
		theme.set_icon(icon, "PopupMenu", ImageTexture.create_from_image(bitmap))

	menu.theme = theme
	for child: Node in menu.find_children("*", "PopupMenu", true, false):
		(child as PopupMenu).theme = theme
