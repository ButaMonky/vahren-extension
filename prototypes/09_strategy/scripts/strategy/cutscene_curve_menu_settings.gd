# 一覧の表示設定。項目名で順序と階層を記録し、新規登録分は末尾に加える。
extends ConfirmationDialog

var rows := VBoxContainer.new()
var warning := Label.new()
var path := ""
var dragging: Control


static func entries(file: String, labels: Array) -> Array[Dictionary]:
	var config := ConfigFile.new()
	var available := labels.duplicate()
	var result: Array[Dictionary] = []
	if FileAccess.file_exists(file) and config.load(file) == OK:
		var items: Variant = config.get_value("menu", "items", [])
		for item in (items if items is Array else []):
			if item is Dictionary and available.has(item.get("name")) and item.get("shown") is bool and item.get("folder") is String:
				result.append(item)
				available.erase(item.name)
	for label in available:
		result.append({"name": label, "folder": "", "shown": true})
	return result


func _init() -> void:
	title = "時間制御メニューの設定"
	ok_button_text = "決定"
	cancel_button_text = "キャンセル"
	dialog_hide_on_ok = false
	confirmed.connect(_save)
	var box := VBoxContainer.new()
	add_child(box)
	var header := HBoxContainer.new()
	box.add_child(header)
	for caption in ["表示", "項目", "ラベル"]:
		var label := Label.new()
		label.text = caption
		label.custom_minimum_size.x = 54 if caption == "表示" else 212
		header.add_child(label)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(scroll)
	rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(rows)
	var note := Label.new()
	note.text = "項目をドラッグして並べ替えます。階層は「移動\\速い」のように区切ります。"
	note.add_theme_font_size_override("font_size", 13)
	box.add_child(note)
	warning.add_theme_color_override("font_color", Color("ffad91"))
	box.add_child(warning)


func edit(file: String, labels: Array) -> void:
	path = file
	dragging = null
	warning.text = ""
	for old in rows.get_children():
		rows.remove_child(old)
		old.queue_free()
	for item in entries(file, labels):
		var row := HBoxContainer.new()
		rows.add_child(row)
		var shown := CheckBox.new()
		shown.custom_minimum_size.x = 54
		shown.button_pressed = item.shown
		shown.accessibility_name = item.name + "を表示"
		row.add_child(shown)
		var name_button := Button.new()
		name_button.custom_minimum_size.x = 212
		name_button.clip_text = true
		name_button.text = item.name
		name_button.tooltip_text = item.name
		name_button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		name_button.mouse_default_cursor_shape = Control.CURSOR_DRAG
		name_button.gui_input.connect(_move.bind(row))
		row.add_child(name_button)
		var folder := LineEdit.new()
		folder.text = item.folder
		folder.placeholder_text = "階層なし"
		folder.accessibility_name = item.name + "のラベル"
		folder.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(folder)
		var select := MenuButton.new()
		select.text = "▾"
		select.tooltip_text = "ラベルを選択"
		select.about_to_popup.connect(_folders.bind(select.get_popup()))
		select.get_popup().index_pressed.connect(_select.bind(select.get_popup(), folder))
		row.add_child(select)
	popup_centered(Vector2i(590, 388))


func _move(event: InputEvent, row: Control) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		dragging = row if event.pressed else null
	elif event is InputEventMouseMotion and dragging == row and event.button_mask & MOUSE_BUTTON_MASK_LEFT:
		var y: float = event.global_position.y
		for other in rows.get_children():
			if other != row and other.get_global_rect().has_point(Vector2(other.global_position.x + 1, y)):
				rows.move_child(row, other.get_index())
				break
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT and event.pressed:
		var menu := PopupMenu.new()
		add_child(menu)
		menu.add_item("上に移動")
		menu.add_item("下に移動")
		menu.add_item("非表示" if row.get_child(0).button_pressed else "表示")
		menu.set_item_disabled(0, row.get_index() == 0)
		menu.set_item_disabled(1, row.get_index() == rows.get_child_count() - 1)
		menu.index_pressed.connect(_action.bind(row))
		menu.popup_hide.connect(menu.queue_free)
		menu.position = Vector2i(event.global_position if gui_embed_subwindows else get_screen_transform() * event.global_position)
		menu.popup()


func _action(index: int, row: Control) -> void:
	if index == 2:
		var box := row.get_child(0) as CheckBox
		box.button_pressed = not box.button_pressed
	else:
		rows.move_child(row, row.get_index() + (-1 if index == 0 else 1))


func _folders(menu: PopupMenu) -> void:
	menu.clear()
	menu.add_item("階層なし")
	var seen := {}
	for row in rows.get_children():
		var label: String = row.get_child(2).text.strip_edges()
		if not label.is_empty() and not seen.has(label):
			menu.add_item(label)
			seen[label] = true


func _select(index: int, menu: PopupMenu, field: LineEdit) -> void:
	field.text = "" if index == 0 else menu.get_item_text(index)


func _save() -> void:
	var items := []
	for row in rows.get_children():
		var parts := PackedStringArray()
		for part in row.get_child(2).text.split("\\", false):
			if not part.strip_edges().is_empty():
				parts.append(part.strip_edges())
		items.append({"name": row.get_child(1).text, "folder": "\\".join(parts), "shown": row.get_child(0).button_pressed})
	var config := ConfigFile.new()
	config.set_value("menu", "items", items)
	if config.save(path + ".tmp") != OK or DirAccess.rename_absolute(ProjectSettings.globalize_path(path + ".tmp"), ProjectSettings.globalize_path(path)) != OK:
		warning.text = "表示設定を保存できませんでした。"
		return
	hide()
