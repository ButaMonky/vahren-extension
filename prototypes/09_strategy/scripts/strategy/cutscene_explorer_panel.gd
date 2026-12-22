# メディアエクスプローラーの一枠。履歴と選択は各枠で独立させる。
# ドラッグには素材のパスだけを渡し、読み込みは既存の取り込みに任せる。
extends VBoxContainer

signal folder_changed

const Style := preload("cutscene_explorer_style.gd")
const DIRS := ["アプリケーションデータ", "スクリプト", "プラグイン", "図形ファイル", "遷移画像ファイル", "フォントファイル", "エイリアスファイル",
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
var _history_notice: PanelContainer
var _history_timer: Timer


class FileRows extends ItemList:
	var prefix := ""
	var _last_key := 0
	var _space_continuation := false


	# 複数選択の一覧でも、入力した名前の行をそのままドラッグできるようにする。
	func _gui_input(event: InputEvent) -> void:
		# マウスで選び直した後は、連続入力の接頭辞が残っていてもSpaceを奪わない。
		if event is InputEventMouseButton and event.pressed:
			_space_continuation = false
			return
		if not event is InputEventKey or not event.pressed or event.is_command_or_control_pressed() or event.alt_pressed:
			return
		if event.unicode < 32 or event.unicode == 127:
			_space_continuation = false
			return
		var now := Time.get_ticks_msec()
		var continuing := now - _last_key < 1000
		var space: bool = event.unicode == 32
		# 入力途中で該当する名前があるときだけ、Spaceを選択切替でなく文字として扱う。
		if space:
			var selected_rows := get_selected_items()
			var current: int = selected_rows[0] if selected_rows.size() == 1 else -1
			if not _space_continuation or not continuing or prefix.is_empty() \
					or event.shift_pressed or event.ctrl_pressed or event.meta_pressed \
					or current < 0 or not is_selected(current) or not get_item_text(current).to_lower().begins_with(prefix):
				return
		var letter := String.chr(event.unicode).to_lower()
		var next_prefix := prefix + letter if continuing else letter
		var match_index := -1
		for i in item_count:
			if get_item_text(i).to_lower().begins_with(next_prefix):
				match_index = i
				break
		if space and match_index < 0:
			_space_continuation = false
			return
		accept_event()
		_space_continuation = true
		prefix = next_prefix
		_last_key = now
		if match_index >= 0:
			deselect_all()
			select(match_index)
			ensure_current_is_visible()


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
	bar.add_theme_constant_override("separation", 0)
	add_child(bar)
	back = Style.navigation(bar, "戻る", _step.bind(-1))
	forward = Style.navigation(bar, "進む", _step.bind(1))
	up = Style.navigation(bar, "上へ", _parent_folder)
	Style.address(path)
	path.text_submitted.connect(_submit_address)
	bar.add_child(path)
	Style.navigation(bar, "ブックマーク", _folders)
	var heading := Label.new()
	Style.listing(heading, files)
	add_child(heading)
	files.allow_search = false
	files.item_activated.connect(_activate)
	add_child(files)
	visibility_changed.connect(_first_show)
	visibility_changed.connect(_hide_history_notice)


# 初めて表示したときだけフォルダを読む。
func _first_show() -> void:
	if is_visible_in_tree() and cursor < 0:
		navigate(ProjectSettings.globalize_path("res://"))


# Windowsのパス欄だけ、同じフォルダなら元の表記で一覧を読み直す。
func _submit_address(folder: String) -> void:
	if OS.get_name() == "Windows" and cursor >= 0 and folder.begins_with("user://"):
		var parts := folder.trim_prefix("user://").split("/", true)
		for part in parts:
			if part.is_empty() or part.begins_with(" ") or part.ends_with(" ") \
					or part.ends_with(".") or part.contains("\\") or part.contains(":"):
				navigate(folder, true)
				return
		var user_root := OS.get_user_data_dir().replace("\\", "/").trim_suffix("/")
		var candidate := user_root.path_join("/".join(parts))
		var current := history[cursor]
		if not user_root.begins_with("//") and _same_case_variant(user_root, current, candidate):
			navigate(current, true)
			return
	navigate(folder, true)


# 名前のうち一致しない文字には、ASCIIの英字の大小違いだけを許す。
static func _same_ascii_case(left: String, right: String) -> bool:
	if left.length() != right.length():
		return false
	for i in left.length():
		var a := left.unicode_at(i)
		var b := right.unicode_at(i)
		if a != b:
			if a >= 65 and a <= 90:
				a += 32
			if b >= 65 and b <= 90:
				b += 32
			if a != b:
				return false
	return true


# 約束した親直下だけを調べ、リンクや区別できない候補があれば通常の移動に戻す。
func _same_case_variant(user_root: String, current: String, candidate: String) -> bool:
	var base := current.get_base_dir()
	var leaf := current.get_file()
	if not current.begins_with(user_root + "/") or base != candidate.get_base_dir() \
			or current == candidate or not _same_ascii_case(leaf, candidate.get_file()):
		return false
	var parent := DirAccess.open(base)
	if parent == null or not parent.dir_exists(current) or not parent.dir_exists(candidate) \
			or parent.is_link(current) or parent.is_link(candidate):
		return false
	var ancestor := base
	while ancestor.begins_with(user_root + "/"):
		if parent.is_link(ancestor):
			return false
		ancestor = ancestor.get_base_dir()
	if ancestor != user_root or parent.is_link(user_root):
		return false
	parent.include_hidden = true
	var actual := ""
	for entry in parent.get_directories():
		if entry.nocasecmp_to(leaf) == 0:
			if not actual.is_empty():
				return false
			actual = entry
	# 一意な実名に、両表記の実パスがともに厳密一致する場合だけ採用する。
	if (actual != leaf and actual != candidate.get_file()) \
			or DirAccess.open(current) == null or DirAccess.open(candidate) == null:
		return false
	var exact := base.path_join(actual)
	return parent.read_link(current).replace("\\", "/").trim_prefix("//?/") == exact \
		and parent.read_link(candidate).replace("\\", "/").trim_prefix("//?/") == exact


# 実在するフォルダに移動した場合だけ履歴を進める。
func navigate(folder: String, from_address := false) -> void:
	var next := folder.replace("\\", "/").simplify_path()
	if not next.is_absolute_path() and cursor >= 0:
		next = history[cursor].path_join(next).simplify_path()
	var directory := DirAccess.open(ProjectSettings.globalize_path(next))
	if not directory:
		path.text = folder_label() if cursor >= 0 else ""
		if from_address:
			_show_history_unavailable("指定のフォルダーを開けません")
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
	_hide_history_notice()
	var folder := history[cursor]
	path.text = folder_label()
	path.caret_column = 0
	path.tooltip_text = folder
	back.disabled = cursor <= 0
	forward.disabled = cursor >= history.size() - 1
	up.disabled = folder.get_base_dir() == folder
	files.clear()
	files.prefix = ""
	for is_folder in [true, false]:
		var names := directory.get_directories() if is_folder else directory.get_files()
		for entry in names:
			var index := files.add_item(entry, Style.file_icon(entry, is_folder))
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
	else:
		_show_history_unavailable()


# 入力を遮らず、この素材枠にだけ表示する。履歴やパス欄の値は変えない。
func _show_history_unavailable(reason := "履歴先を開けません") -> void:
	if _history_notice == null:
		_history_notice = PanelContainer.new()
		_history_notice.name = "HistoryUnavailable"
		_history_notice.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_history_notice.z_index = 1
		_history_notice.custom_minimum_size.y = 22
		var background := StyleBoxFlat.new()
		background.bg_color = Color("303030")
		background.border_color = Color("909090")
		background.set_border_width_all(1)
		_history_notice.add_theme_stylebox_override("panel", background)
		var message := Label.new()
		message.name = "HistoryMessage"
		message.mouse_filter = Control.MOUSE_FILTER_IGNORE
		message.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		message.add_theme_font_size_override("font_size", 12)
		message.add_theme_color_override("font_color", Color.WHITE)
		_history_notice.add_child(message)
		_history_timer = Timer.new()
		_history_timer.name = "HistoryTimer"
		_history_timer.wait_time = 2.5
		_history_timer.one_shot = true
		_history_timer.timeout.connect(_hide_history_notice)
		_history_notice.add_child(_history_timer)
		files.add_child(_history_notice)
		_history_notice.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	var label: Label = _history_notice.get_node("HistoryMessage")
	label.text = reason
	_history_notice.show()
	_history_timer.start()


func _hide_history_notice() -> void:
	if _history_notice != null:
		_history_timer.stop()
		_history_notice.hide()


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
	if bookmarks.is_empty():
		open_context(true)
		return
	var menu := PopupMenu.new()
	for i in bookmarks.size():
		menu.add_item(bookmarks[i], i)
	preload("cutscene_popup_style.gd").apply(menu)
	menu.id_pressed.connect(func(i: int): navigate(bookmarks[i]))
	board._panel_layout._show_popup(menu, panel_id)


# アプリ固有の保存先は採用判断を待ち、メニューには残す。
func open_context(from_empty_bookmark := false) -> void:
	var menu := PopupMenu.new()
	if from_empty_bookmark and bookmarks.is_empty():
		menu.add_separator("追加したフォルダーはここに表示されます", 0x1638)
	var add_index := menu.item_count
	menu.add_item("ブックマークに追加", 0)
	menu.add_item("ブックマークから削除", 1)
	menu.set_item_disabled(add_index, cursor < 0 or bookmarks.has(history[cursor]))
	menu.set_item_disabled(add_index + 1, cursor < 0 or not bookmarks.has(history[cursor]))
	menu.id_pressed.connect(_bookmark)
	var dirs := PopupMenu.new()
	# Ex の置き場所に読み替えた表（cutscene_app_folders.gd）で移動する。Ex に無いフォルダは説明を出す。
	for folder: String in DIRS:
		dirs.add_item(folder + "フォルダ")
	dirs.index_pressed.connect(_open_app_folder.bind(dirs))
	menu.add_submenu_node_item("アプリケーションデータ", dirs)
	board._panel_layout.append_menu(menu, panel_id)
	board._panel_layout._show_popup(menu, panel_id)


# 「アプリケーションデータ」の各フォルダへ移動する。
func _open_app_folder(index: int, dirs: PopupMenu) -> void:
	var label := dirs.get_item_text(index)
	var found := preload("cutscene_app_folders.gd").folder_for(label)
	if String(found.path).is_empty():
		preload("cutscene_app_menu.gd").show_info(board, label.trim_suffix("フォルダ"), String(found.note))
	else:
		navigate(String(found.path))


# 編集中の枠に登録する。
func _bookmark(action: int) -> void:
	if action == 0:
		bookmarks.append(history[cursor])
	elif action == 1:
		bookmarks.erase(history[cursor])
