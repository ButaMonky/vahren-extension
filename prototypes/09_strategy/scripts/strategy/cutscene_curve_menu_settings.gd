# 一覧の表示設定。項目名で順序と階層を記録し、新規登録分は末尾に加える。
extends ConfirmationDialog

var rows := VBoxContainer.new()
var warning := Label.new()
var path := ""
var dragging: Control
var scroll := ScrollContainer.new()
var search: LineEdit
var highlight: Theme
var hits: Array[Control] = []
var current := -1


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


func _init(object_menu := false) -> void:
	title = "時間制御メニューの設定"
	ok_button_text = "決定"
	cancel_button_text = "キャンセル"
	dialog_hide_on_ok = false
	confirmed.connect(_save)
	var box := VBoxContainer.new()
	add_child(box)
	if object_menu:
		_object_layout(box)
	var header := HBoxContainer.new()
	box.add_child(header)
	for caption in (["項目(表示順)", "ラベル"] if object_menu else ["表示", "項目", "ラベル"]):
		var label := Label.new()
		label.text = caption
		label.custom_minimum_size.x = 54 if caption == "表示" else 212
		if object_menu:
			header.add_theme_constant_override("separation", 0)
			label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			label.custom_minimum_size = Vector2(342 if caption != "ラベル" else 205, 23)
		header.add_child(label)
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(scroll)
	rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(rows)
	var note := Label.new()
	note.text = "項目をドラッグして並べ替えます。階層は「移動\\速い」のように区切ります。"
	note.add_theme_font_size_override("font_size", 13)
	box.add_child(note)
	note.visible = not object_menu
	warning.visible = not object_menu
	warning.add_theme_color_override("font_color", Color("ffad91"))
	box.add_child(warning)


func _object_layout(box: VBoxContainer) -> void:
	theme = Theme.new()
	theme.default_font = preload("cutscene_ui_font.gd").regular()
	theme.default_font_size = 13
	var panel := StyleBoxFlat.new()
	panel.bg_color = Color("f0f0f0")
	for side in [SIDE_TOP, SIDE_BOTTOM, SIDE_LEFT, SIDE_RIGHT]:
		panel.set_content_margin(side, 12)
	add_theme_stylebox_override("panel", panel)
	get_cancel_button().hide()
	ok_button_text = "OK"
	# 既存の余白がすべて左側に来るよう、確定ボタンを末尾へ送る。
	var buttons := get_ok_button().get_parent() as HBoxContainer
	buttons.move_child(get_ok_button(), -1)
	box.add_theme_constant_override("separation", 2)
	rows.add_theme_constant_override("separation", 0)
	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 0)
	box.add_child(bar)
	search = LineEdit.new()
	search.placeholder_text = "検索"
	search.add_theme_color_override("font_placeholder_color", Color("646464"))
	search.accessibility_name = "項目・ラベルを検索"
	search.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.add_child(search)
	search.text_changed.connect(_find_rows)
	for direction in [-1, 1]:
		var arrow := Button.new()
		arrow.text = "▲" if direction < 0 else "▼"
		arrow.custom_minimum_size = Vector2(23, 23)
		arrow.disabled = true
		arrow.pressed.connect(_jump.bind(direction))
		bar.add_child(arrow)
	var white := StyleBoxFlat.new()
	white.bg_color = Color.WHITE
	white.border_color = Color("efefef")
	white.border_width_bottom = 1
	white.content_margin_left = 4
	var table := white.duplicate() as StyleBoxFlat
	table.border_color = Color("666666")
	table.border_width_left = 1
	table.border_width_right = 1
	table.content_margin_left = 5
	table.content_margin_bottom = 3
	scroll.add_theme_stylebox_override("panel", table)
	var track := StyleBoxFlat.new()
	track.bg_color = Color("f0f0f0")
	track.content_margin_top = 10
	track.content_margin_bottom = 10
	track.content_margin_left = 13
	track.content_margin_right = 13
	var thumb := StyleBoxFlat.new()
	thumb.bg_color = Color("888888")
	thumb.set_corner_radius_all(3)
	thumb.expand_margin_left = -10
	thumb.expand_margin_right = -10
	var bar_style := scroll.get_v_scroll_bar()
	bar_style.add_theme_stylebox_override("scroll", track)
	for state in ["grabber", "grabber_highlight", "grabber_pressed"]:
		bar_style.add_theme_stylebox_override(state, thumb)
	white.border_width_right = 1
	white.content_margin_left = 6
	var heading := white.duplicate() as StyleBoxFlat
	heading.content_margin_left = 7
	heading.border_width_top = 1
	heading.border_color = Color("dddddd")
	white.content_margin_top = 1
	white.content_margin_bottom = 0
	var item_style := white.duplicate() as StyleBoxFlat
	item_style.content_margin_left = 5
	for kind in ["Button", "Label", "LineEdit", "MenuButton"]:
		for key in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "caret_color"]:
			theme.set_color(key, kind, Color.BLACK)
		for state in ["normal", "hover", "pressed"]:
			theme.set_stylebox(state, kind, item_style if kind == "Button" else white)
	theme.set_stylebox("normal", "Label", heading)
	var border := white.duplicate() as StyleBoxFlat
	border.content_margin_left = 3
	border.set_border_width_all(1)
	border.border_color = Color("777777")
	var ok_style := border.duplicate() as StyleBoxFlat
	ok_style.content_margin_top = 0
	ok_style.content_margin_bottom = 0
	ok_style.content_margin_left = 32
	ok_style.content_margin_right = 32
	ok_style.border_color = Color("cccccc")
	ok_style.set_corner_radius_all(4)
	get_ok_button().add_theme_stylebox_override("normal", ok_style)
	get_ok_button().add_theme_stylebox_override("hover", ok_style)
	search.add_theme_stylebox_override("normal", border)
	for arrow in bar.get_children().slice(1):
		arrow.add_theme_stylebox_override("normal", border)
		arrow.add_theme_stylebox_override("disabled", border)
		arrow.add_theme_color_override("font_disabled_color", Color("888888"))
	var outline := border.duplicate() as StyleBoxFlat
	outline.draw_center = false
	theme.set_stylebox("focus", "LineEdit", outline)
	theme.set_stylebox("focus", "Button", outline)
	theme.set_constant("minimum_character_width", "LineEdit", 1)
	theme.set_stylebox("read_only", "LineEdit", white)
	for state in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
		theme.set_stylebox(state, "CheckBox", StyleBoxEmpty.new())
	for checked in [false, true]:
		var icon := Image.new()
		var mark := '<path d="M5 10l3 3 7-7" fill="none" stroke="white"/>' if checked else ""
		var fill := "#0067c0" if checked else "white"
		icon.load_svg_from_string('<svg width="20" height="20" xmlns="http://www.w3.org/2000/svg"><rect x=".5" y=".5" width="19" height="19" rx="4" fill="%s" stroke="#0067c0"/>%s</svg>' % [fill, mark])
		theme.set_icon("checked" if checked else "unchecked", "CheckBox", ImageTexture.create_from_image(icon))
	for state in ["icon_normal_color", "icon_pressed_color", "icon_hover_color", "icon_hover_pressed_color"]:
		theme.set_color(state, "CheckBox", Color.WHITE)
	highlight = theme.duplicate() as Theme
	var blue := white.duplicate() as StyleBoxFlat
	blue.bg_color = Color("0078d7")
	var blue_item := blue.duplicate() as StyleBoxFlat
	blue_item.content_margin_left = item_style.content_margin_left
	for kind in ["Button", "LineEdit"]:
		for state in ["normal", "hover", "pressed"]:
			highlight.set_stylebox(state, kind, blue_item if kind == "Button" else blue)
		for key in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
			highlight.set_color(key, kind, Color.WHITE)


# 全角英数にも対応し、項目とラベルのどちらの一致も一覧上に残す。
static func _fold(value: String) -> String:
	var result := ""
	for ch in value:
		var code := ch.unicode_at(0)
		result += String.chr(code - 0xfee0) if code >= 0xff01 and code <= 0xff5e else ch
	return result.to_lower()


func _refresh_hits() -> void:
	if search and not search.text.is_empty():
		_find_rows(search.text, false)


func _find_rows(value: String, jump := true) -> void:
	var active: Control = hits[current] if current >= 0 and current < hits.size() else null
	var needle := _fold(value)
	hits.clear()
	for row in rows.get_children():
		var found := not needle.is_empty() and (_fold(row.get_child(1).text).contains(needle) or _fold(row.get_child(2).text).contains(needle))
		if found != (row.theme == highlight):
			row.theme = highlight if found else null
		if found:
			hits.append(row)
	_update_arrows()
	current = -1 if jump else hits.find(active)
	if jump:
		_jump(1)


func _update_arrows() -> void:
	for arrow in search.get_parent().get_children().slice(1):
		arrow.disabled = hits.is_empty()


func _jump(direction: int) -> void:
	if hits.is_empty():
		return
	current = posmod(current + direction, hits.size()) if current >= 0 else (0 if direction > 0 else hits.size() - 1)
	scroll.scroll_vertical = int(hits[current].position.y)


func edit(file: String, labels: Array) -> void:
	path = file
	dragging = null
	warning.text = ""
	if search:
		search.clear()
		hits.clear()
		_update_arrows()
		current = -1
		warning.hide()
		scroll.scroll_vertical = 0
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
		if search:
			row.add_theme_constant_override("separation", 0)
			shown.custom_minimum_size = Vector2(20, 21)
			name_button.custom_minimum_size.x = 317
			folder.placeholder_text = ""
			select.hide()
			select.focus_mode = Control.FOCUS_NONE
			folder.focus_entered.connect(select.show)
			folder.focus_exited.connect(_end_label.bind(folder, select), CONNECT_DEFERRED)
			select.get_popup().popup_hide.connect(_end_label.bind(folder, select), CONNECT_DEFERRED)
			folder.text_changed.connect(func(_text: String): _refresh_hits())
	popup_centered(Vector2i(600, 697) if search else Vector2i(590, 388))
	if search:
		search.grab_focus()


func _end_label(field: LineEdit, select: MenuButton) -> void:
	if is_instance_valid(field) and is_instance_valid(select) and not field.has_focus() and not select.get_popup().visible:
		select.hide()


func _move(event: InputEvent, row: Control) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		dragging = row if event.pressed else null
	elif event is InputEventMouseMotion and dragging == row and event.button_mask & MOUSE_BUTTON_MASK_LEFT:
		var y: float = event.global_position.y
		for other in rows.get_children():
			if other != row and other.get_global_rect().has_point(Vector2(other.global_position.x + 1, y)):
				rows.move_child(row, other.get_index())
				_refresh_hits()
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
		_refresh_hits()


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
	_refresh_hits()


func _save() -> void:
	var items := []
	for row in rows.get_children():
		var parts := PackedStringArray()
		for part in row.get_child(2).text.split("\\", false):
			if not part.strip_edges().is_empty():
				parts.append(part.strip_edges())
		items.append({"name": row.get_meta(&"menu_key", row.get_child(1).text), "folder": "\\".join(parts), "shown": row.get_child(0).button_pressed})
	var config := ConfigFile.new()
	config.set_value("menu", "items", items)
	if config.save(path + ".tmp") != OK or DirAccess.rename_absolute(ProjectSettings.globalize_path(path + ".tmp"), ProjectSettings.globalize_path(path)) != OK:
		warning.show()
		warning.text = "表示設定を保存できませんでした。"
		return
	hide()
