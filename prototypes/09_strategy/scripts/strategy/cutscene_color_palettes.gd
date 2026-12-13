# 色設定の見出し。パレットは作品から独立した編集者の設定。
extends MenuButton

signal palette_changed
const FILE := "user://cutscene_color_palettes.cfg"
const NAMES := ["white", "red", "yellow", "green", "aqua", "blue", "magenta", "black"]
const CREATE := 1
const RENAME := 2
const FIRST := 10
const ColorNames := preload("cutscene_color_names.gd")
const MenuOrder := preload("cutscene_menu_order.gd")

var path := FILE
# プリセット名を書き写すゲームの色の名前の表。編集者の本来のパレット以外（試験など）では書かない。
var names_path := ""
var books: Array = []
var active := 0
var dialog: ConfirmationDialog
var label_field: LineEdit
var code_field: LineEdit
var warning: Label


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


func _valid_book(book: Variant) -> bool:
	if not book is Dictionary or not book.get("name") is String or not book.get("cells") is Array or book.cells.size() != 64:
		return false
	for cell in book.cells:
		if not cell is Array or cell.size() != 2 or not cell[0] is String or not cell[1] is String:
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
	menu.add_separator()
	menu.add_item("パレットを作成", CREATE)
	menu.add_item("パレット名を変更", RENAME)


func _select(id: int) -> void:
	if id >= FIRST:
		_save(books, id - FIRST)
	else:
		_form("パレットを作成" if id == CREATE else "パレット名を変更", "" if id == CREATE else books[active].name, -1 if id == CREATE else -2)


func edit_cell(index: int, current: Color) -> void:
	var cell: Array = books[active].cells[index]
	_form("パレットの色を設定", cell[1], index, current)


func _form(caption: String, value: String, slot: int, current := Color.WHITE) -> void:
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
	label_field.placeholder_text = "空欄で名前を外す" if slot >= 0 else "名前を入力"
	box.add_child(label_field)
	if slot >= 0:
		var row := HBoxContainer.new()
		box.add_child(row)
		code_field = LineEdit.new()
		code_field.text = "#" + str(books[active].cells[slot][0])
		code_field.size_flags_horizontal = SIZE_EXPAND_FILL
		row.add_child(code_field)
		var use := Button.new()
		use.text = "現在の色　#" + current.to_html(false)
		use.pressed.connect(func(): code_field.text = "#" + current.to_html(false))
		row.add_child(use)
		code_field.text_submitted.connect(func(_s: String): _confirm(slot))
	warning = Label.new()
	warning.add_theme_color_override("font_color", Color("ffad91"))
	box.add_child(warning)
	label_field.text_submitted.connect(func(_s: String): _confirm(slot))
	dialog.confirmed.connect(_confirm.bind(slot))
	dialog.popup_centered(Vector2i(340, 175 if slot >= 0 else 146))
	label_field.grab_focus()
	label_field.select_all()


func _confirm(slot: int) -> void:
	var label := label_field.text.strip_edges()
	var next := books.duplicate(true)
	var selected := active
	if slot < 0:
		if label.is_empty():
			warning.text = "パレット名を入力してください。"
			return
		for i in next.size():
			if next[i].name == label and (slot == -1 or i != active):
				warning.text = "同じ名前のパレットがあります。"
				return
		if slot == -1:
			next.append(next[active].duplicate(true))
			selected = next.size() - 1
		next[selected].name = label
	else:
		var code := code_field.text.strip_edges().trim_prefix("#")
		if code.length() != 6 or not ("#" + code).is_valid_html_color():
			warning.text = "色を6桁の16進数で入力してください。"
			return
		for i in 64:
			if i != slot and not label.is_empty() and next[active].cells[i][1] == label:
				warning.text = "同じ名前の色があります。"
				return
		next[active].cells[slot] = [code.to_lower(), label]
	if _save(next, selected):
		if slot >= 0:
			_share_name(label, books[active].cells[slot][0])
		dialog.hide()
	else:
		warning.text = "パレットを保存できませんでした。"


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
