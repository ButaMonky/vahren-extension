# 色設定の見出し。パレットは作品から独立した編集者の設定。
# AviUtl2 と同じく、1つのパレットを1つのファイル（「名前.palette」）にして、
# エディタのデータフォルダ（user:// の下のパレット用フォルダ）に置く。
# 今選んでいるパレットは、色設定の設定（SelectPalette）として別のファイルに名前で残す。
extends MenuButton

signal palette_changed
# FILE はパレットのファイルを置くフォルダ（1パレット1ファイル）。
const FILE := "user://cutscene_palettes"
# 今選んでいるパレットの記録（色設定ウィンドウの設定）。
const SETTINGS := "user://cutscene_color_settings.cfg"
# 前の形（全部のパレットを1つにまとめた保存）。パレットのフォルダがまだ無いときに一度だけ写す。
const OLD_FILE := "user://cutscene_color_palettes.cfg"
const EXTENSION := ".palette"
const NAMES := ["white", "red", "yellow", "green", "aqua", "blue", "magenta", "black"]
# 既定のパレットの各行の基本色。各行は、この色を明るさ 8/8, 7/8, …, 1/8 に落とした8マス。
const BASES := [Color(1, 1, 1), Color(1, 0, 0), Color(1, 1, 0), Color(0, 1, 0), Color(0, 1, 1), Color(0, 0, 1), Color(1, 0, 1), Color(0, 0, 0)]
const CREATE := 1
const RENAME := 2
const FIRST := 10
# 切り替えメニューの階層（子メニュー）の項目番号。パレットの番号と重ならない大きな値から振る。
const FOLDER_ID := 1 << 30
const ColorNames := preload("cutscene_color_names.gd")
# パレットのマスの右クリックの項目。
const CELL_STORE := 1
const CELL_COPY := 2
const CELL_PASTE := 3
const CELL_NAME := 4
const CELL_UNNAME := 5
const CELL_SHARED_TEXT := 6
const MenuOrder := preload("cutscene_menu_order.gd")

# コピーしたマスの色（6桁）。パレットを切り替えても残す。
static var copied := ""
# 試験で一時的な場所へ切り替えられるよう、置き場所は変数にする。
static var folder := FILE
static var settings := SETTINGS
static var old_file := OLD_FILE
# 今読んでいるパレットのフォルダ。
var path := FILE
# パレットは名前順に並べて持つ。1つは {"name", "label", "cells"}、マスは [色, プリセット名, ラベル]。
# プリセット名を書き写すゲームの色の名前の表。編集者の本来のパレット以外（試験など）では書かない。
var names_path := ""
var books: Array = []
var active := 0
var dialog: ConfirmationDialog
var label_field: LineEdit
# 「ラベル」の欄。パレットの作成では切り替えメニューでの置き場所（\ で区切ると階層）、
# プリセット名の設定では名前とは別の短い説明。
var note_field: LineEdit
var warning: Label
var cell_menu: PopupMenu
var ask: ConfirmationDialog


func _init() -> void:
	name = &"StoryPaletteSwitch"
	accessibility_name = "パレット切り替え"
	custom_minimum_size = Vector2(22, 22)
	flat = true
	about_to_popup.connect(_list)
	get_popup().id_pressed.connect(_select)
	load_palettes(folder)


# フォルダの *.palette を全部読む。1つも無いときは「default」を作って保存する。
func load_palettes(file: String) -> void:
	path = file
	names_path = ColorNames.FILE if file == FILE else ""
	books = []
	active = 0
	var dir := ProjectSettings.globalize_path(path)
	if file == folder and not DirAccess.dir_exists_absolute(dir):
		_migrate()
	if DirAccess.dir_exists_absolute(dir):
		for entry in DirAccess.get_files_at(dir):
			if entry.ends_with(EXTENSION) and entry.length() > EXTENSION.length():
				var book := _read_book(path.path_join(entry))
				if not book.is_empty():
					books.append(book)
	if books.is_empty():
		books.append(default_book())
		if _write_book(books[0]) != OK:
			push_warning("色設定のパレットを保存できませんでした。")
		_write_selection()
	books.sort_custom(_by_name)
	var config := ConfigFile.new()
	if FileAccess.file_exists(settings) and config.load(settings) == OK:
		var chosen: Variant = config.get_value("color", "SelectPalette", "")
		for i in books.size():
			if chosen is String and books[i].name == chosen:
				active = i
	_update_title()


# 試験用：パレットのフォルダと選択の記録、前の形のファイルを、まとめて一時的な場所に切り替える。
# 空文字を渡すと元の場所に戻す。切り替えた後に作るパレット切り替えから効く。
static func use_folder(dir: String) -> void:
	folder = dir if not dir.is_empty() else FILE
	settings = dir + ".cfg" if not dir.is_empty() else SETTINGS
	old_file = dir + "_old.cfg" if not dir.is_empty() else OLD_FILE


# 既定のパレット「default」。8行の基本色を明るさ8段に落とし、各行の先頭マスにだけ名前を付ける。
static func default_book() -> Dictionary:
	var cells := []
	for i in 64:
		var y := floori(i / 8.0)
		var level := (8 - i % 8) / 8.0
		var base: Color = BASES[y]
		var shade := Color8(roundi(base.r * level * 255), roundi(base.g * level * 255), roundi(base.b * level * 255))
		cells.append([shade.to_html(false), NAMES[y] if i % 8 == 0 else "", ""])
	return {"name": "default", "label": "", "cells": cells}


# 名前順（大文字と小文字は区別せずに並べ、同じなら区別して並べる）。
static func _by_name(a: Dictionary, b: Dictionary) -> bool:
	var order: int = a.name.nocasecmp_to(b.name)
	return order < 0 if order != 0 else a.name < b.name


# 1つのファイルを読む。1行が1マスで「番号=色」か「番号=色|プリセット名」（ラベルがあれば「|ラベル」を足す）。
# 番号は 0〜63。足りないマスは黒の名前なしにする。読めないときは空を返す。
func _read_book(file: String) -> Dictionary:
	if not FileAccess.file_exists(file):
		return {}
	var text := FileAccess.get_file_as_string(file)
	var cells := []
	for i in 64:
		cells.append(["000000", "", ""])
	var book := {"name": file.get_file().trim_suffix(EXTENSION), "label": "", "cells": cells}
	for line in text.split("\n"):
		var row := line.strip_edges(false, true)
		var at := row.find("=")
		if at <= 0:
			continue
		var key := row.substr(0, at)
		var value := row.substr(at + 1)
		if key == "label":
			book.label = value
			continue
		if not key.is_valid_int() or key.to_int() < 0 or key.to_int() >= 64:
			continue
		var parts := value.split("|")
		var code := parts[0].to_lower()
		if code.length() != 6 or not ("#" + code).is_valid_html_color():
			continue
		cells[key.to_int()] = [code, parts[1] if parts.size() > 1 else "", parts[2] if parts.size() > 2 else ""]
	return book


# 1つのパレットをファイルに書く。改行は CRLF、文字は UTF-8。
# 途中で止まっても前のファイルが残るよう、別名に書いてから置き換える。
func _write_book(book: Dictionary) -> Error:
	var dir := ProjectSettings.globalize_path(path)
	if not DirAccess.dir_exists_absolute(dir) and DirAccess.make_dir_recursive_absolute(dir) != OK:
		return ERR_CANT_CREATE
	var lines := PackedStringArray()
	if book.get("label", "") != "":
		lines.append("label=" + book.label)
	for i in 64:
		var cell: Array = book.cells[i]
		var row := "%d=%s" % [i, cell[0]]
		var note: String = cell[2] if cell.size() > 2 else ""
		if cell[1] != "" or note != "":
			row += "|" + cell[1]
		if note != "":
			row += "|" + note
		lines.append(row)
	var target := dir.path_join(book.name + EXTENSION)
	var temp := target + ".tmp"
	var out := FileAccess.open(temp, FileAccess.WRITE)
	if out == null:
		return FileAccess.get_open_error()
	out.store_string("\r\n".join(lines) + "\r\n")
	out.close()
	return DirAccess.rename_absolute(temp, target)


# 今選んでいるパレットの名前を残す。
func _write_selection() -> Error:
	var config := ConfigFile.new()
	if FileAccess.file_exists(settings):
		config.load(settings)
	config.set_value("color", "SelectPalette", books[active].name if active < books.size() else "")
	return config.save(settings)


# 前の形（1つの設定ファイルに全部のパレット）を、パレットごとのファイルへ一度だけ写す。
# パレットのフォルダがまだ無いときだけ動く。前のファイルは消さずに残す。
func _migrate() -> void:
	var config := ConfigFile.new()
	if not FileAccess.file_exists(old_file) or config.load(old_file) != OK:
		return
	var saved: Variant = config.get_value("colors", "palettes", [])
	var index: Variant = config.get_value("colors", "selected", 0)
	if not saved is Array:
		return
	var chosen := ""
	var taken := {}
	for i in saved.size():
		if not _valid_book(saved[i]):
			continue
		var book: Dictionary = saved[i].duplicate(true)
		book.name = _file_name(book.name)
		if book.name.is_empty() or taken.has(book.name.to_lower()):
			continue
		taken[book.name.to_lower()] = true
		book.label = book.get("label", "")
		for cell: Array in book.cells:
			if cell.size() < 3:
				cell.append("")
		if _write_book(book) != OK:
			push_warning("前のパレット「%s」を写せませんでした。" % book.name)
			continue
		if index is int and i == index:
			chosen = book.name
	if not chosen.is_empty():
		books = [{"name": chosen}]
		_write_selection()
		books = []


# ファイル名に使えない文字を「_」に置き換える（前の形から写すときだけ使う）。
static func _file_name(text: String) -> String:
	var result := text.strip_edges()
	for mark in ["\\", "/", ":", "*", "?", "\"", "<", ">", "|", "%"]:
		result = result.replace(mark, "_")
	return result


# 前の形のマスは [色, プリセット名] か [色, プリセット名, ラベル]。
func _valid_book(book: Variant) -> bool:
	if not book is Dictionary or not book.get("name") is String or not book.get("label", "") is String or not book.get("cells") is Array or book.cells.size() != 64:
		return false
	for cell in book.cells:
		if not cell is Array or cell.size() not in [2, 3] or not cell[0] is String or not cell[1] is String or cell.size() == 3 and not cell[2] is String:
			return false
		if cell[0].length() != 6 or not ("#" + cell[0]).is_valid_html_color():
			return false
	return true


func _draw() -> void:
	var ink := Color.WHITE if is_hovered() or button_pressed else Color("d0d0d0")
	var p := size / 2
	draw_rect(Rect2(p + Vector2(-3, -7), Vector2(10, 10)), ink, false, 1.5)
	draw_rect(Rect2(p + Vector2(-7, -3), Vector2(10, 10)), Color("393939"))
	draw_rect(Rect2(p + Vector2(-7, -3), Vector2(10, 10)), ink, false, 1.5)


func _update_title() -> void:
	tooltip_text = "パレットを切替\n" + str(books[active].name)


# パレットの一覧（名前順、今のものにチェック）。ラベルがあるパレットは、ラベルの名前の子メニューに入れる。
# ラベルを「\」で区切ると、子メニューの中にさらに子メニューを作る（エイリアスのラベルと同じ仕組み）。
func _list() -> void:
	var menu := get_popup()
	menu.clear(true)
	var folders := {}
	for i in books.size():
		var parent := menu
		var key := ""
		for part: String in str(books[i].get("label", "")).split("\\", false):
			key += "\\" + part
			if not folders.has(key):
				var child := PopupMenu.new()
				child.id_pressed.connect(_select)
				parent.add_submenu_node_item(part, child, FOLDER_ID + folders.size())
				folders[key] = child
			parent = folders[key]
		parent.add_radio_check_item(books[i].name, FIRST + i)
		parent.set_item_checked(parent.item_count - 1, i == active)
	menu.add_separator()
	menu.add_item("新しいパレットを作成", CREATE)
	menu.add_item("パレット名を変更", RENAME)


func _select(id: int) -> void:
	if id >= FOLDER_ID:
		return
	if id >= FIRST:
		_save(books, id - FIRST)
	elif id == CREATE:
		_form("パレットを作成 - 色設定", "", -1)
	else:
		_form("パレット名を変更 - 色設定", books[active].name, -2)


# パレットのマスの右クリック。今の色の登録、色のコピーと貼り付け、プリセット名の設定と解除を選ぶ。
func edit_cell(index: int, current: Color) -> void:
	if is_instance_valid(cell_menu):
		cell_menu.queue_free()
	cell_menu = PopupMenu.new()
	cell_menu.name = &"StoryPaletteCellMenu"
	cell_menu.add_item("現在の色を登録", CELL_STORE)
	cell_menu.add_separator()
	cell_menu.add_item("コピー", CELL_COPY)
	cell_menu.add_item("貼り付け", CELL_PASTE)
	cell_menu.set_item_disabled(cell_menu.get_item_index(CELL_PASTE), copied.is_empty())
	cell_menu.add_separator()
	cell_menu.add_item("プリセット名を設定", CELL_NAME)
	cell_menu.add_item("プリセット名を解除", CELL_UNNAME)
	cell_menu.set_item_disabled(cell_menu.get_item_index(CELL_UNNAME), books[active].cells[index][1] == "")
	var request := _shared_text_request(index)
	if not request.is_empty():
		cell_menu.add_item("本文のプリセット色を更新…", CELL_SHARED_TEXT)
	cell_menu.id_pressed.connect(_cell_action.bind(index, current, request), CONNECT_DEFERRED)
	add_child(cell_menu)
	var window := get_window()
	var point := window.get_mouse_position()
	cell_menu.position = Vector2i(point if window.gui_embed_subwindows else window.get_screen_transform() * point)
	cell_menu.popup()


func _cell_action(id: int, index: int, current: Color, request := {}) -> void:
	if id == CELL_SHARED_TEXT:
		_confirm_shared_text(request)
		return
	var cell: Array = books[active].cells[index]
	var note: String = cell[2] if cell.size() > 2 else ""
	match id:
		CELL_STORE:
			_save_cell(index, [current.to_html(false), cell[1], note])
		CELL_COPY:
			copied = cell[0]
		CELL_PASTE:
			if not copied.is_empty():
				_save_cell(index, [copied, cell[1], note])
		CELL_NAME:
			_form("プリセット名を設定 - 色設定", cell[1], index, note)
		CELL_UNNAME:
			_save_cell(index, [cell[0], "", ""])


# 共有本文の名前はパレットマスとは別に保存される。通常の色登録・貼り付けは更新しない。
func _shared_text_request(index: int) -> Dictionary:
	if names_path.is_empty() or ColorNames.path != names_path or active < 0 or active >= books.size():
		return {}
	var book: Dictionary = books[active]
	if index < 0 or index >= book.cells.size():
		return {}
	var cell: Array = book.cells[index]
	var label: String = cell[1]
	var rgb: Variant = ColorNames.hex_color(cell[0])
	if not ColorNames.valid_name(label) or ColorNames.hex_color(label) != null or not rgb is Color:
		return {}
	var old: Variant = ColorNames.lookup(label)
	if not old is Color or old == rgb:
		return {}
	return {"book": book, "slot": index, "name": label, "rgb": rgb, "old": old,
		"file": names_path, "revision": ColorNames.revision}


func _same_shared_text_request(request: Dictionary) -> bool:
	if request.is_empty() or request.file != names_path or request.revision != ColorNames.revision:
		return false
	var current := _shared_text_request(request.slot)
	return not current.is_empty() and is_same(current.book, request.book) and current.name == request.name \
		and current.rgb == request.rgb and current.old == request.old


func _confirm_shared_text(request: Dictionary) -> void:
	if not _same_shared_text_request(request) or has_node("StoryPaletteSharedTextConfirm"):
		return
	var prompt := ConfirmationDialog.new()
	prompt.name = &"StoryPaletteSharedTextConfirm"
	prompt.title = "本文のプリセット色を更新 - 色設定"
	prompt.dialog_text = "「%s」の共有色を #%s から #%s に更新します。\n" % [
		request.name, request.old.to_html(false).to_upper(), request.rgb.to_html(false).to_upper()]
	prompt.dialog_text += "同じ色名表を使う別作品でも、既存の同じ名前のタグの表示色が変わります。\n作品本文・編集履歴は書き換えません。"
	prompt.ok_button_text = "更新"
	prompt.cancel_button_text = "キャンセル"
	prompt.dialog_hide_on_ok = false
	prompt.confirmed.connect(_store_shared_text.bind(prompt, request))
	add_child(prompt)
	prompt.popup_centered()
	prompt.get_cancel_button().grab_focus()
	prompt.visibility_changed.connect(func():
		if not prompt.visible:
			prompt.queue_free())


# 同じ有効な表を見たときだけ、既存の正準ライターで書く。読めない外部変更を正規化して失わない。
func _shared_text_table_matches(file: String) -> bool:
	if not FileAccess.file_exists(file):
		return false
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(file))
	if not parsed is Dictionary or parsed.size() != 2 or parsed.get("version") != ColorNames.VERSION \
			or not parsed.get("colors") is Dictionary:
		return false
	var table := ColorNames.read_file(file)
	return parsed.colors.size() == table.size() and table == ColorNames.table()


func _store_shared_text(prompt: ConfirmationDialog, request: Dictionary) -> void:
	if not _same_shared_text_request(request) or not _shared_text_table_matches(request.file):
		prompt.dialog_text += "\n対象のパレットまたは色名表が変わりました。更新せずに閉じ、選び直してください。"
	elif ColorNames.store(request.name, request.rgb) != OK:
		prompt.dialog_text += "\n共有の色名表を保存できませんでした。色は更新していません。"
	else:
		prompt.hide()
		return
	prompt.get_ok_button().disabled = true
	prompt.get_cancel_button().grab_focus()


func _save_cell(index: int, cell: Array) -> void:
	var next := books.duplicate(true)
	next[active].cells[index] = cell
	_save(next, active)


# 名前の入力窓。slot は 0〜63 がマス（プリセット名）、-1 がパレットの作成、-2 がパレット名の変更。
func _form(caption: String, value: String, slot: int, note := "") -> void:
	if is_instance_valid(dialog):
		dialog.queue_free()
	dialog = ConfirmationDialog.new()
	dialog.title = caption
	dialog.dialog_hide_on_ok = false
	dialog.ok_button_text = "決定"
	dialog.cancel_button_text = "キャンセル"
	add_child(dialog)
	var box := VBoxContainer.new()
	dialog.add_child(box)
	var label := Label.new()
	label.text = "プリセット名" if slot >= 0 else "パレット名"
	box.add_child(label)
	label_field = LineEdit.new()
	label_field.text = value
	label_field.placeholder_text = "名前を入力"
	box.add_child(label_field)
	label_field.text_submitted.connect(func(_s: String): _confirm(slot))
	note_field = null
	if slot != -2:
		var heading := Label.new()
		heading.text = "ラベル"
		box.add_child(heading)
		note_field = LineEdit.new()
		note_field.text = note
		note_field.placeholder_text = "空欄でもよい"
		box.add_child(note_field)
		note_field.text_submitted.connect(func(_s: String): _confirm(slot))
	warning = Label.new()
	warning.add_theme_color_override("font_color", Color("ffad91"))
	box.add_child(warning)
	dialog.confirmed.connect(_confirm.bind(slot))
	dialog.popup_centered(Vector2i(340, 146 if slot == -2 else 196))
	label_field.grab_focus()
	label_field.select_all()


# 同じ名前があるときは上書きしてよいか聞く。「はい」で上書きし、「いいえ」で入力窓に戻る。
func _confirm(slot: int, overwrite := false) -> void:
	var label := label_field.text.strip_edges()
	var note := note_field.text.strip_edges() if is_instance_valid(note_field) else ""
	if label.is_empty():
		warning.text = "プリセット名を入力してください。" if slot >= 0 else "パレット名を入力してください。"
		return
	# パレット名はそのままファイル名になるので、ファイル名に使えない文字は断る。
	if slot < 0 and not label.is_valid_filename():
		warning.text = "パレット名に \\ / : * ? \" < > | % は使えません。"
		return
	# マスは「色|プリセット名|ラベル」の1行で保存するので、「|」は使えない。
	if slot >= 0 and (label.contains("|") or note.contains("|")):
		warning.text = "プリセット名とラベルに | は使えません。"
		return
	var next := books.duplicate(true)
	var selected := active
	var taken := -1
	if slot < 0:
		for i in next.size():
			# 同じ名前かどうかは大文字と小文字を区別しない（Windows ではファイル名が同じになるため）。
			if next[i].name.nocasecmp_to(label) == 0 and (slot == -1 or i != active):
				taken = i
	else:
		for i in 64:
			if i != slot and next[active].cells[i][1] == label:
				taken = i
	if taken >= 0 and not overwrite:
		_ask_overwrite(slot, label)
		return
	if slot == -1:
		var book: Dictionary = next[active].duplicate(true)
		book.name = label
		book.label = note
		if taken >= 0:
			next[taken] = book
			selected = taken
		else:
			next.append(book)
			selected = next.size() - 1
	elif slot == -2:
		next[active].name = label
		if taken >= 0:
			next.remove_at(taken)
			if taken < active:
				selected -= 1
	else:
		if taken >= 0:
			next[active].cells[taken] = [next[active].cells[taken][0], "", ""]
		next[active].cells[slot] = [next[active].cells[slot][0], label, note]
	if _save(next, selected):
		if slot >= 0:
			_share_name(label, books[active].cells[slot][0])
		dialog.hide()
	else:
		warning.text = "パレットを保存できませんでした。"


func _ask_overwrite(slot: int, label: String) -> void:
	if is_instance_valid(ask):
		ask.queue_free()
	ask = ConfirmationDialog.new()
	ask.name = &"StoryPaletteOverwrite"
	ask.title = dialog.title
	if slot >= 0:
		ask.dialog_text = "「%s」は別の色のプリセット名です。\nこの色の名前に付け替えますか？" % label
	else:
		ask.dialog_text = "「%s」という名前のパレットがあります。\n上書きしますか？" % label
	ask.ok_button_text = "はい"
	ask.cancel_button_text = "いいえ"
	ask.confirmed.connect(_confirm.bind(slot, true))
	ask.canceled.connect(_back_to_form)
	dialog.add_child(ask)
	ask.popup_centered()


func _back_to_form() -> void:
	if is_instance_valid(dialog) and dialog.visible:
		label_field.grab_focus()
		label_field.select_all()


# パレットを保存する。変わったパレットのファイルだけを書き直し、無くなったパレットのファイルは消す。
# 並びは名前順に直し、選んでいるパレットの名前も残す。
func _save(next: Array, selected: int) -> bool:
	var chosen: Dictionary = next[selected]
	next.sort_custom(_by_name)
	selected = next.find(chosen)
	var kept := {}
	for book: Dictionary in next:
		kept[book.name] = book
	var ok := true
	# 先に消してから書く（名前の大文字と小文字だけを変えたとき、Windows でも新しい名前のファイルになる）。
	for book: Dictionary in books:
		if not kept.has(book.name):
			var file := ProjectSettings.globalize_path(path.path_join(book.name + EXTENSION))
			if FileAccess.file_exists(file) and DirAccess.remove_absolute(file) != OK:
				ok = false
	var before := {}
	for book: Dictionary in books:
		before[book.name] = book
	for book: Dictionary in next:
		if before.get(book.name) != book or not FileAccess.file_exists(path.path_join(book.name + EXTENSION)):
			if _write_book(book) != OK:
				ok = false
	books = next
	active = selected
	if _write_selection() != OK:
		ok = false
	_update_title()
	palette_changed.emit()
	if not ok:
		push_warning("色設定のパレットを保存できませんでした。")
	return ok


# 台詞の <#名前> を遊ぶ画面でも読めるよう、付けた名前と色をゲームの色の名前の表へ書き写す。
# 名前を外しても表からは消さない（使っている台詞が文字のまま出てしまうため）。
func _share_name(label: String, code: String) -> void:
	if label.is_empty() or names_path.is_empty() or not ColorNames.valid_name(label):
		return
	if ColorNames.path != names_path:
		ColorNames.use_file(names_path)
	if ColorNames.store(label, Color.html("#" + code)) != OK:
		push_warning("色の名前の表に「%s」を保存できませんでした。" % label)


# 同じ名前の色が別のパレットにある場合も選択元を識別できるようにする。
func fill_presets(menu: PopupMenu) -> void:
	menu.clear()
	for book: Dictionary in books:
		for cell: Array in book.cells:
			if cell[1] == "":
				continue
			var label: String = cell[1] if books.size() == 1 else book.name + " ／ " + cell[1]
			var swatch := GradientTexture2D.new()
			swatch.width = 16
			swatch.height = 16
			swatch.gradient = Gradient.new()
			swatch.gradient.colors = PackedColorArray([Color(cell[0]), Color(cell[0])])
			menu.add_icon_item(swatch, label)
			menu.set_item_metadata(menu.item_count - 1, Color(cell[0]))
	MenuOrder.arrange(menu, "color")
	if menu.item_count == 0:
		menu.add_item("プリセット色なし")
		menu.set_item_disabled(0, true)


# プリセット色メニューの階層の中も含め、番号から色を返す。
func preset_color(menu: PopupMenu, id: int) -> Variant:
	return MenuOrder.metadata(menu, id)
