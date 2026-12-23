# 表示＞レイアウト（#1563、AviUtl2 の「レイアウトを作成」）。今のパネルの並び（エリア・タブ・閉じた物・境界の位置・別窓）を
# 名前を付けて覚え、同じメニューから選ぶと元に戻す。覚えた物は編集者の設定（user://cutscene_layouts.cfg）で、作品には入れない。
#   レイアウト ＞ レイアウトを作成 … 名前を聞いて今の並びを保存（同じ名前なら上書き）
#              ＞ （保存した名前）… その並びにする
#              ＞ レイアウトを削除 ＞ （名前）
extends RefCounted

const PATH := "user://cutscene_layouts.cfg"
const SECTION := "layouts"
const CREATE := "レイアウトを作成"
const DELETE := "レイアウトを削除"
const DIALOG_NAME := &"StoryLayoutName"
# 試験用：空でなければ名前を聞く窓を出さずにこの名前で保存する。
static var test_name := ""


# ---- 保存と読み込み ----

static func names() -> PackedStringArray:
	var file := ConfigFile.new()
	if file.load(PATH) != OK or not file.has_section(SECTION):
		return PackedStringArray()
	return file.get_section_keys(SECTION)


static func load_layout(layout_name: String) -> Dictionary:
	var file := ConfigFile.new()
	if file.load(PATH) != OK:
		return {}
	var value: Variant = file.get_value(SECTION, layout_name, {})
	return value if value is Dictionary else {}


static func save_layout(layout_name: String, data: Dictionary) -> bool:
	var file := ConfigFile.new()
	file.load(PATH)
	file.set_value(SECTION, layout_name, data)
	return file.save(PATH) == OK


static func delete_layout(layout_name: String) -> void:
	var file := ConfigFile.new()
	if file.load(PATH) != OK or not file.has_section_key(SECTION, layout_name):
		return
	file.erase_section_key(SECTION, layout_name)
	file.save(PATH)


# ---- 今の並びを写す・戻す ----

# パネルの配置（cutscene_panel_layout.gd）の今の並びを、保存できる辞書にする。
static func snapshot(layout: Control) -> Dictionary:
	if layout._frame != null:
		layout._remember(layout._frame)
	var detached := {}
	for id: String in layout._windows:
		var window: Window = layout._windows[id]
		window.remember()
		detached[id] = {"rect": window.normal_rect, "maximized": window.maximized}
	var groups: Array = []
	for group: Dictionary in layout._groups:
		groups.append({"tabs": group.tabs.duplicate(), "active": group.active})
	return {"areas": layout._areas.duplicate(true), "closed": layout._closed.keys(), "groups": groups,
		"offsets": layout._offsets.duplicate(), "detached": detached}


# 保存した並びが今のパネルの一覧と合うか（パネルが増減した古い保存は使わない）。
static func valid(layout: Control, data: Dictionary) -> bool:
	var areas: Variant = data.get("areas")
	if not areas is Array or areas.size() != layout.AREAS.size():
		return false
	var seen := {}
	for area: Variant in areas:
		if not area is Array:
			return false
		for id: Variant in area:
			if not id is String or not layout._panels.has(id) or seen.has(id):
				return false
			seen[id] = true
	return seen.size() == layout._panels.size()


# 並びを戻す。合わない保存なら何もしないで false。
static func apply(layout: Control, data: Dictionary) -> bool:
	if not valid(layout, data):
		return false
	for id: String in layout._windows.keys():
		layout._integrate(id)
	var was_open: bool = not layout._closed.has("player")
	layout._areas = (data.areas as Array).duplicate(true)
	var closed := {}
	for id: Variant in data.get("closed", []):
		if id is String and layout._panels.has(id):
			closed[id] = true
	layout._closed = closed
	var groups: Array[Dictionary] = []
	for group: Variant in data.get("groups", []):
		if not group is Dictionary or not group.get("tabs") is Array:
			continue
		var tabs: Array = (group.tabs as Array).filter(func(id: Variant) -> bool: return id is String and layout._panels.has(id))
		if tabs.is_empty():
			continue
		var active: String = String(group.get("active", tabs[0]))
		groups.append({"tabs": tabs, "active": active if tabs.has(active) else String(tabs[0])})
	layout._groups = groups
	# _arrange は今の境界の位置を先に覚え直すので、今の枠の境界にも保存した位置を入れておく。
	var offsets: Variant = data.get("offsets", {})
	if offsets is Dictionary:
		layout._offsets.merge(offsets, true)
		if layout._frame != null:
			_set_offsets(layout._frame, offsets)
	layout._arrange()
	if was_open and layout._closed.has("player"):
		layout.player_closed.emit(layout._panels.get("player"))
	var detached: Variant = data.get("detached", {})
	if detached is Dictionary:
		for id: Variant in detached:
			if not id is String or not layout._panels.has(id) or layout._closed.has(id):
				continue
			var item: Variant = detached[id]
			if item is Dictionary and item.get("rect") is Rect2i:
				layout._last_rect[id] = item.rect
			if item is Dictionary and item.get("maximized", false) == true:
				layout._maximized[id] = true
			else:
				layout._maximized.erase(id)
			layout._detach(id)
	return true


static func _set_offsets(node: Node, offsets: Dictionary) -> void:
	if node is SplitContainer and node.has_meta("layout_key") and offsets.has(node.get_meta("layout_key")):
		node.split_offset = int(offsets[node.get_meta("layout_key")])
	for child: Node in node.get_children():
		_set_offsets(child, offsets)


# ---- メニュー ----

# 上のメニューの「レイアウト」の子メニューに、保存した名前と削除を足す（開くたびに作り直す）。
static func install(menu: PopupMenu, board: Control, reserved: Dictionary) -> void:
	menu.about_to_popup.connect(_rebuild.bind(menu))
	menu.index_pressed.connect(_pressed.bind(menu, board, reserved))


static func _rebuild(menu: PopupMenu) -> void:
	for i in range(menu.item_count - 1, -1, -1):
		if menu.get_item_text(i) != CREATE:
			menu.remove_item(i)
	for child: Node in menu.get_children():
		if child is PopupMenu:
			child.queue_free()
	var saved := names()
	if saved.is_empty():
		return
	menu.add_separator()
	for layout_name: String in saved:
		menu.add_item(layout_name)
		menu.set_item_metadata(menu.item_count - 1, layout_name)
	var remove := PopupMenu.new()
	for layout_name: String in saved:
		remove.add_item(layout_name)
	remove.index_pressed.connect(func(i: int) -> void: delete_layout(remove.get_item_text(i)))
	menu.add_submenu_node_item(DELETE, remove)


static func _pressed(index: int, menu: PopupMenu, board: Control, reserved: Dictionary) -> void:
	var text := menu.get_item_text(index)
	if text == CREATE:
		ask_name(board, reserved)
		return
	var layout_name: Variant = menu.get_item_metadata(index)
	if not layout_name is String:
		return
	if apply(board._panel_layout, load_layout(layout_name)):
		board._show_track_status("レイアウト「%s」にしました。" % layout_name)
	else:
		board._show_track_status("レイアウト「%s」は今のパネルの一覧と合わないので使えません。" % layout_name)


# 名前を聞いて保存する。メニューの項目名と同じ名前は、押し間違いを防ぐため断る。
static func ask_name(board: Control, reserved: Dictionary) -> void:
	if not test_name.is_empty():
		_save_named(test_name, board, reserved)
		return
	var old := board.get_node_or_null(NodePath(DIALOG_NAME))
	if old != null:
		old.free()
	var dialog := ConfirmationDialog.new()
	dialog.name = DIALOG_NAME
	dialog.title = CREATE
	dialog.ok_button_text = "OK"
	dialog.cancel_button_text = "キャンセル"
	var field := LineEdit.new()
	field.name = &"LayoutName"
	field.placeholder_text = "レイアウトの名前"
	field.custom_minimum_size.x = 320
	field.text = "レイアウト%d" % (names().size() + 1)
	dialog.add_child(field)
	dialog.register_text_enter(field)
	dialog.confirmed.connect(func() -> void: _save_named(field.text, board, reserved))
	dialog.confirmed.connect(dialog.queue_free)
	dialog.canceled.connect(dialog.queue_free)
	board.add_child(dialog)
	dialog.popup_centered()
	field.select_all()
	field.grab_focus()


static func _save_named(text: String, board: Control, reserved: Dictionary) -> bool:
	var layout_name := text.strip_edges()
	if layout_name.is_empty() or layout_name in [CREATE, DELETE] or reserved.has(layout_name):
		board._show_track_status("その名前は使えません。別の名前にしてください。")
		return false
	if not save_layout(layout_name, snapshot(board._panel_layout)):
		board._show_track_status("レイアウトを保存できませんでした。")
		return false
	board._show_track_status("今のパネルの並びをレイアウト「%s」として保存しました。" % layout_name)
	return true
