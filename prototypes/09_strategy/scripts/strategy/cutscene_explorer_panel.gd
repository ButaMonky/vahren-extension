# メディアエクスプローラーの一枠。履歴と選択は各枠で独立させる。
# ドラッグには素材のパスだけを渡し、読み込みは既存の取り込みに任せる。
extends VBoxContainer

signal folder_changed

const DIRS := ["アプリケーションデータ", "スクリプト", "プラグイン", "図形ファイル", "遷移画像", "フォント", "エイリアス",
	"オブジェクトプリセット", "初期値・プリセット", "バックアップファイル", "ログファイル", "言語ファイル"]

var board: Variant
var panel_id: String
var path := LineEdit.new()
var files := FileRows.new()
var history: Array[String] = []
var cursor := -1
var back: Button
var forward: Button
var up: Button
var bookmarks: Array[String] = []


class FileRows extends ItemList:
	# 選択中のファイルだけを順番に渡す。
	func _get_drag_data(at: Vector2) -> Variant:
		var index := get_item_at_position(at, true)
		if index < 0 or get_item_metadata(index).folder:
			return null
		var paths := PackedStringArray()
		for i in get_selected_items():
			var item: Dictionary = get_item_metadata(i)
			if not item.folder:
				paths.append(item.path)
		if not paths.has(get_item_metadata(index).path):
			paths = PackedStringArray([get_item_metadata(index).path])
		var preview := Label.new()
		preview.text = get_item_text(index)
		set_drag_preview(preview)
		return {"cutscene_files": paths}


# 上部の履歴ボタンとパス欄を作る。
func setup(editor: Control, id: String) -> void:
	board = editor
	panel_id = id
	add_theme_constant_override("separation", 0)
	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 1)
	add_child(bar)
	back = _button(bar, "←", _step.bind(-1))
	forward = _button(bar, "→", _step.bind(1))
	up = _button(bar, "↑", _parent_folder)
	path.size_flags_horizontal = SIZE_EXPAND_FILL
	path.expand_to_text_length = false
	path.add_theme_font_size_override("font_size", 11)
	path.text_submitted.connect(navigate)
	bar.add_child(path)
	_button(bar, "📁", _folders)
	var heading := Label.new()
	heading.text = "     名前"
	heading.add_theme_color_override("font_color", Color("385682"))
	var paper := StyleBoxFlat.new()
	paper.bg_color = Color.WHITE
	heading.add_theme_stylebox_override("normal", paper)
	add_child(heading)
	files.size_flags_vertical = SIZE_EXPAND_FILL
	files.select_mode = ItemList.SELECT_MULTI
	files.add_theme_stylebox_override("panel", paper)
	files.add_theme_color_override("font_color", Color("161616"))
	files.add_theme_color_override("font_hovered_color", Color.BLACK)
	files.add_theme_color_override("font_selected_color", Color.BLACK)
	var selection := StyleBoxFlat.new()
	selection.bg_color = Color("cce8ff")
	for style in ["selected", "selected_focus", "hovered", "hovered_selected", "hovered_selected_focus"]:
		files.add_theme_stylebox_override(style, selection)
	files.add_theme_constant_override("v_separation", 6)
	files.item_activated.connect(_activate)
	add_child(files)
	visibility_changed.connect(_first_show)


# 初めて表示したときだけフォルダを読む。
func _first_show() -> void:
	if is_visible_in_tree() and cursor < 0:
		navigate(ProjectSettings.globalize_path("res://"))


# 操作ボタンは等幅で並べる。
func _button(bar: Control, label: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = label
	button.custom_minimum_size.x = 26
	button.pressed.connect(action)
	bar.add_child(button)
	return button


# 実在するフォルダに移動した場合だけ履歴を進める。
func navigate(folder: String) -> void:
	var next := folder.replace("\\", "/").simplify_path()
	if not next.is_absolute_path() and cursor >= 0:
		next = history[cursor].path_join(next).simplify_path()
	var directory := DirAccess.open(ProjectSettings.globalize_path(next))
	if not directory:
		path.text = folder_label() if cursor >= 0 else ""
		return
	next = directory.get_current_dir()
	if cursor < 0 or history[cursor] != next:
		history.resize(cursor + 1)
		history.append(next)
		cursor += 1
	_fill(directory)


# 未表示の枠を開かず、入力途中の文字列にも左右されない現在位置を返す。
func folder_label() -> String:
	var folder := history[cursor] if cursor >= 0 else ProjectSettings.globalize_path("res://").simplify_path()
	var local := OS.get_user_data_dir().replace("\\", "/")
	if folder == local:
		return "user://"
	return "user://" + folder.trim_prefix(local + "/") if folder.begins_with(local + "/") else folder


# 名前と実パスを分けて保持し、同名でも開いている枠を基準にする。
func _fill(directory: DirAccess) -> void:
	var folder := history[cursor]
	path.text = folder_label()
	path.caret_column = path.text.length()
	path.tooltip_text = folder
	back.disabled = cursor <= 0
	forward.disabled = cursor >= history.size() - 1
	up.disabled = folder.get_base_dir() == folder
	files.clear()
	for is_folder in [true, false]:
		var names := directory.get_directories() if is_folder else directory.get_files()
		for entry in names:
			var index := files.add_item(("📁  " if is_folder else "▧  ") + entry)
			files.set_item_metadata(index, {"folder": is_folder, "path": folder.path_join(entry)})
	files.get_v_scroll_bar().value = 0
	folder_changed.emit()


# 戻る・進むでは戻り先の履歴を消さない。
func _step(direction: int) -> void:
	var next := cursor + direction
	if next < 0 or next >= history.size():
		return
	var directory := DirAccess.open(history[next])
	if directory:
		cursor = next
		_fill(directory)


# 親フォルダを表示する。
func _parent_folder() -> void:
	if cursor >= 0:
		navigate(history[cursor].get_base_dir())


# フォルダを開く。ファイルはドラッグと同じ入口を使う。
func _activate(index: int) -> void:
	var item: Dictionary = files.get_item_metadata(index)
	if item.folder:
		navigate(item.path)
	else:
		board._import_dropped_media(PackedStringArray([item.path]))


# ブックマークから選ぶ。
func _folders() -> void:
	var menu := PopupMenu.new()
	for i in bookmarks.size():
		menu.add_item(bookmarks[i], i)
	if bookmarks.is_empty():
		open_context()
		menu.free()
		return
	menu.id_pressed.connect(func(i: int): navigate(bookmarks[i]))
	board._panel_layout._show_popup(menu, panel_id)


# アプリ固有の保存先は採用判断を待ち、メニューには残す。
func open_context() -> void:
	var menu := PopupMenu.new()
	menu.add_item("ブックマークに追加", 0)
	menu.add_item("ブックマークから削除", 1)
	menu.set_item_disabled(0, cursor < 0 or bookmarks.has(history[cursor]))
	menu.set_item_disabled(1, cursor < 0 or not bookmarks.has(history[cursor]))
	menu.id_pressed.connect(_bookmark)
	var dirs := PopupMenu.new()
	for folder: String in DIRS:
		dirs.add_item(folder + "フォルダ")
		dirs.set_item_disabled(dirs.item_count - 1, true)
	menu.add_submenu_node_item("アプリケーションデータ", dirs)
	board._panel_layout.append_menu(menu, panel_id)
	board._panel_layout._show_popup(menu, panel_id)


# 編集中の枠に登録する。
func _bookmark(action: int) -> void:
	if action == 0:
		bookmarks.append(history[cursor])
	elif action == 1:
		bookmarks.erase(history[cursor])
