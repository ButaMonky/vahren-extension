# 色設定の見出し。パレットは作品から独立した編集者の設定。
extends MenuButton

signal palette_changed
const FILE := "user://cutscene_color_palettes.cfg"
const NAMES := ["white", "red", "yellow", "green", "aqua", "blue", "magenta", "black"]
const CREATE := 1
const RENAME := 2
const FIRST := 10
const ColorNames := preload("cutscene_color_names.gd")
# パレットのマスの右クリックの項目。
const CELL_STORE := 1
const CELL_COPY := 2
const CELL_PASTE := 3
const CELL_NAME := 4
const CELL_UNNAME := 5
const MenuOrder := preload("cutscene_menu_order.gd")

# コピーしたマスの色（6桁）。パレットを切り替えても残す。
static var copied := ""
var path := FILE
# プリセット名を書き写すゲームの色の名前の表。編集者の本来のパレット以外（試験など）では書かない。
var names_path := ""
var books: Array = []
var active := 0
var dialog: ConfirmationDialog
var label_field: LineEdit
# 「ラベル」の欄。名前とは別に短い説明を書いておける（パレットの作成とプリセット名の設定）。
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
	load_palettes(FILE)


func load_palettes(file: String) -> void:
	path = file
	names_path = ColorNames.FILE if file == FILE else ""
	books = []
	active = 0
	var config := ConfigFile.new()
	if FileAccess.file_exists(path) and config.load(path) == OK:
		var saved: Variant = config.get_value("colors", "palettes", [])
		var index: Variant = config.get_value("colors", "selected", 0)
		if saved is Array:
			for i in saved.size():
				if _valid_book(saved[i]):
					if index is int and i == index:
						active = books.size()
					books.append(saved[i])
	if books.is_empty():
		var cells := []
		for i in 64:
			var y := floori(i / 8.0)
			var level := (8 - i % 8) / 8.0
			var shade := Color.BLACK if y == 7 else Color.from_hsv((y - 1) / 6.0 if y else 0.0, 1.0 if y else 0.0, level)
			cells.append([shade.to_html(false), NAMES[y] if i % 8 == 0 else ""])
		books.append({"name": "default", "cells": cells})
	active = clampi(active, 0, books.size() - 1)
	_update_title()


# マスは [色, プリセット名] か [色, プリセット名, ラベル]。ラベルの無い前の保存も読む。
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
	tooltip_text = "パレット切り替え　" + str(books[active].name)


func _list() -> void:
	var menu := get_popup()
	menu.clear()
	for i in books.size():
		menu.add_radio_check_item(books[i].name, FIRST + i)
		menu.set_item_checked(i, i == active)
		menu.set_item_tooltip(i, books[i].get("label", ""))
	menu.add_separator()
	menu.add_item("新しいパレットを作成", CREATE)
	menu.add_item("パレット名を変更", RENAME)


func _select(id: int) -> void:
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
	cell_menu.id_pressed.connect(_cell_action.bind(index, current), CONNECT_DEFERRED)
	add_child(cell_menu)
	var window := get_window()
	var point := window.get_mouse_position()
	cell_menu.position = Vector2i(point if window.gui_embed_subwindows else window.get_screen_transform() * point)
	cell_menu.popup()


func _cell_action(id: int, index: int, current: Color) -> void:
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
	var next := books.duplicate(true)
	var selected := active
	var taken := -1
	if slot < 0:
		for i in next.size():
			if next[i].name == label and (slot == -1 or i != active):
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


func _save(next: Array, selected: int) -> bool:
	var config := ConfigFile.new()
	config.set_value("colors", "palettes", next)
	config.set_value("colors", "selected", selected)
	var temp := path + ".tmp"
	if config.save(temp) != OK or DirAccess.rename_absolute(ProjectSettings.globalize_path(temp), ProjectSettings.globalize_path(path)) != OK:
		push_warning("色設定のパレットを保存できませんでした。")
		return false
	books = next
	active = selected
	_update_title()
	palette_changed.emit()
	return true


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
