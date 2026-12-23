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
	# 読めない（壊れた）設定に上書きすると、ほかの保存が消えるので書かない。ファイルが無いだけなら新しく作る。
	if FileAccess.file_exists(PATH) and file.load(PATH) != OK:
		return false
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


# 保存から、戻す並びを組み立てる。合わない・型の違う所があれば空を返す（今の並びには触れない）。
static func plan(layout: Control, data: Dictionary) -> Dictionary:
	if not valid(layout, data):
		return {}
	var areas: Array = (data.areas as Array).duplicate(true)
	var closed := {}
	var saved_closed: Variant = data.get("closed", [])
	if not saved_closed is Array:
		return {}
	for id: Variant in saved_closed:
		if id is String and layout._panels.has(id):
			closed[id] = true
	var area_of := {}
	for i in areas.size():
		for id: String in areas[i]:
			area_of[id] = i
	# タブのまとまり：同じエリアの開いたパネルだけ、重ねて数えない。
	var groups: Array[Dictionary] = []
	var grouped := {}
	var saved_groups: Variant = data.get("groups", [])
	if not saved_groups is Array:
		return {}
	for group: Variant in saved_groups:
		if not group is Dictionary or not group.get("tabs") is Array:
			continue
		var tabs: Array = []
		for id: Variant in group.tabs:
			if id is String and layout._panels.has(id) and not closed.has(id) and not grouped.has(id) \
					and (tabs.is_empty() or area_of[id] == area_of[tabs[0]]):
				tabs.append(id)
				grouped[id] = true
		if tabs.is_empty():
			continue
		var active: Variant = group.get("active")
		groups.append({"tabs": tabs, "active": active if active is String and tabs.has(active) else String(tabs[0])})
	var offsets := {}
	var saved_offsets: Variant = data.get("offsets", {})
	if saved_offsets is Dictionary:
		for key: Variant in saved_offsets:
			var value: Variant = saved_offsets[key]
			if (key is String or key is StringName) and (value is int or value is float):
				offsets[key] = int(value)
	var detached := {}
	var saved_detached: Variant = data.get("detached", {})
	if saved_detached is Dictionary:
		for id: Variant in saved_detached:
			if not id is String or not layout._panels.has(id) or grouped.has(id):
				continue
			var item: Variant = saved_detached[id]
			var entry := {"maximized": false}
			if item is Dictionary:
				if item.get("rect") is Rect2i:
					entry.rect = item.rect
				entry.maximized = item.get("maximized") is bool and item.maximized
			detached[id] = entry
	return {"areas": areas, "closed": closed, "groups": groups, "offsets": offsets, "detached": detached}


# 並びを戻す。合わない保存なら何もしないで false。
static func apply(layout: Control, data: Dictionary) -> bool:
	var target := plan(layout, data)
	if target.is_empty():
		return false
	# 今の別窓は全部エリアへ戻す。消える途中の窓と、新しく作る同じ名前の窓がぶつからないよう、古い窓は改名しておく。
	for id: String in layout._windows.keys():
		var window: Window = layout._windows[id]
		layout._integrate(id)
		window.name = "StoryWindowClosing_" + id
	var was_open: bool = not layout._closed.has("player")
	layout._areas = target.areas
	layout._closed = target.closed
	layout._groups = target.groups
	# _arrange は今の境界の位置を先に覚え直すので、今の枠の境界にも保存した位置を入れておく。
	layout._offsets.merge(target.offsets, true)
	if layout._frame != null:
		_set_offsets(layout._frame, target.offsets)
	layout._arrange()
	if was_open and layout._closed.has("player"):
		layout.player_closed.emit(layout._panels.get("player"))
	# 別窓は閉じたものも別窓のまま戻す（閉じていれば窓は隠れたまま。次に開くと同じ場所に出る）。
	for id: String in target.detached:
		var entry: Dictionary = target.detached[id]
		if entry.has("rect"):
			layout._last_rect[id] = entry.rect
		if entry.maximized:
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
	# 「レイアウトを作成」は上のメニューの共通の操作（actions）が受けるので、ここでは扱わない。
	if menu.get_item_text(index) == CREATE:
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
		board._show_track_status("レイアウトを保存できませんでした。設定ファイルが読めない場合は、消すか名前を変えてください：" \
			+ ProjectSettings.globalize_path(PATH))
		return false
	board._show_track_status("今のパネルの並びをレイアウト「%s」として保存しました。" % layout_name)
	return true
