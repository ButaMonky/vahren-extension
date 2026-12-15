# 設定メニューの「〜メニューの設定」4種の共通部品。
# 時間制御メニューと同じ設定画面と保存形式（項目名・ラベル・表示）を使い、
# メニューごとに別の user:// ファイルへ保存する。ファイルが無い間は元の並びのまま。
extends RefCounted

# ファイル名に使えない区切りで、同名の帯とは別に順序・表示を保存する。
const EFFECT_PREFIX := "effect:"
const OUTPUT_PREFIX := "output:"
const OBJECT_CATALOG := "res://scripts/strategy/cutscene_object_catalog.json"
const Settings := preload("cutscene_curve_menu_settings.gd")
# 保存名 → 設定画面の題名（AviUtl2 の設定メニューの項目名）。
const MENUS := {
	"object": "オブジェクト追加メニューの設定",
	"movement": "トラックバー移動メニューの設定",
	"color": "プリセット色メニューの設定",
	"font": "フォントメニューの設定",
}
# 余白メニューのうち、オブジェクト追加メニューの設定が効く枝。
const OBJECT_BRANCHES := ["メディアオブジェクトを追加", "フィルタオブジェクトを追加", "フィルタ効果を追加"]
const BLANK_MENU := "res://scripts/strategy/cutscene_blank_menu.json"
const MOVEMENT_MENU := "res://scripts/strategy/cutscene_movement_menu.gd"
# 階層（子メニュー）の項目番号。元の項目の番号と重ならない大きな値から振る。
const FOLDER_ID := 1 << 30
# 試験で一時的な場所へ切り替えられるよう、保存先の頭だけを変数にする。
static var prefix := "user://cutscene_menu_"


static func file(key: String) -> String:
	return prefix + key + ".cfg"


# 保存済みの項目は保存した階層、まだ保存していない項目は既定の階層を使う。
static func entries(key: String, labels: Array, defaults := {}) -> Array[Dictionary]:
	var saved := {}
	var config := ConfigFile.new()
	if FileAccess.file_exists(file(key)) and config.load(file(key)) == OK:
		var items: Variant = config.get_value("menu", "items", [])
		for item in (items if items is Array else []):
			if item is Dictionary and item.get("shown") is bool and item.get("folder") is String:
				saved[item.get("name")] = true
	var result := Settings.entries(file(key), labels)
	for item in result:
		if not saved.has(item.name):
			item.folder = defaults.get(item.name, "")
	return result


# 設定画面を開く。画面は時間制御メニューのものを題名だけ変えて使う。
static func open(board: Control, key: String) -> ConfirmationDialog:
	var found := _labels(board, key)
	var node_name := "StoryMenuSettings_" + key
	var dialog := board.get_node_or_null(NodePath(node_name)) as ConfirmationDialog
	if dialog == null:
		dialog = Settings.new(key == "object")
		dialog.name = node_name
		dialog.title = MENUS[key]
		board.add_child(dialog)
	dialog.edit(file(key), found.labels)
	# 未保存の項目には、元のメニューでの階層をラベル欄に入れておく。
	var items := entries(key, found.labels, found.defaults)
	for i in mini(items.size(), dialog.rows.get_child_count()):
		var row: Node = dialog.rows.get_child(i)
		row.get_child(2).text = items[i].folder
		var id: String = items[i].name
		if key == "object" and (id.begins_with(EFFECT_PREFIX) or id.begins_with(OUTPUT_PREFIX)):
			var label := id.get_slice(":", 1)
			row.set_meta(&"menu_key", id)
			row.get_child(1).text = label
			row.get_child(1).tooltip_text = label + ("（出力）" if id.begins_with(OUTPUT_PREFIX) else "（フィルタ効果）")
			row.get_child(0).accessibility_name = label + "を表示"
			row.get_child(2).accessibility_name = label + "のラベル"
	return dialog


# 余白メニューの JSON の枝（["名前", [子...]] か "名前" の並び）を設定どおりに組み直す。
static func object_tree(branch: String, tree: Array, effects := {}) -> Array:
	if branch not in OBJECT_BRANCHES or not FileAccess.file_exists(file("object")):
		return tree
	var labels := []
	var defaults := {}
	_leaves(tree, "", labels, defaults)
	for i in labels.size():
		var name: String = labels[i]
		if effects.has(name):
			labels[i] = EFFECT_PREFIX + name
			defaults[labels[i]] = defaults[name]
	return ordered_objects(labels, defaults, EFFECT_PREFIX if not effects.is_empty() else "")


# 見出しの入出力候補も、候補を絞った後で共通の順序・階層・表示を適用する。
static func ordered_objects(labels: Array, defaults: Dictionary, prefix_to_hide: String) -> Array:
	var result := []
	var folders := {}
	for item in entries("object", labels, defaults):
		if not item.shown:
			continue
		var list: Array = result
		var path := ""
		for part: String in item.folder.split("\\", false):
			path += "\\" + part
			if not folders.has(path):
				var children := []
				list.append([part, children])
				folders[path] = children
			list = folders[path]
		list.append(item.name.trim_prefix(prefix_to_hide) if not prefix_to_hide.is_empty() else item.name)
	return result


# 組み立て済みの PopupMenu を設定どおりに並べ替える。項目の番号・チェック・無効・付加情報は保つ。
# 子メニューで選んだ項目は、元のメニューの id_pressed として届ける。
static func arrange(menu: PopupMenu, key: String) -> void:
	for old: Node in menu.get_children(true):
		if old.has_meta("menu_order"):
			old.queue_free()
	if not FileAccess.file_exists(file(key)):
		return
	var items := {}
	var labels := []
	var after_rule := {}
	var rule := false
	for i in menu.item_count:
		if menu.is_item_separator(i):
			rule = true
			continue
		var text := menu.get_item_text(i)
		if items.has(text) or menu.get_item_submenu_node(i) != null:
			return
		items[text] = {
			"id": menu.get_item_id(i), "icon": menu.get_item_icon(i), "tooltip": menu.get_item_tooltip(i),
			"check": menu.is_item_checkable(i), "radio": menu.is_item_radio_checkable(i),
			"checked": menu.is_item_checked(i), "disabled": menu.is_item_disabled(i),
			"metadata": menu.get_item_metadata(i),
		}
		labels.append(text)
		after_rule[text] = rule
		rule = false
	menu.clear(true)
	var folders := {}
	for item in entries(key, labels):
		if not item.shown:
			continue
		var parent := menu
		var path := ""
		for part: String in item.folder.split("\\", false):
			path += "\\" + part
			if not folders.has(path):
				var child := PopupMenu.new()
				child.set_meta("menu_order", true)
				_copy_look(menu, child)
				child.id_pressed.connect(func(id: int) -> void: menu.id_pressed.emit(id))
				parent.add_submenu_node_item(part, child, FOLDER_ID + folders.size())
				folders[path] = child
			parent = folders[path]
		var data: Dictionary = items[item.name]
		if after_rule[item.name] and parent.item_count > 0:
			parent.add_separator()
		if data.radio:
			parent.add_radio_check_item(item.name, data.id)
		elif data.check:
			parent.add_check_item(item.name, data.id)
		else:
			parent.add_item(item.name, data.id)
		var at := parent.item_count - 1
		parent.set_item_icon(at, data.icon)
		parent.set_item_tooltip(at, data.tooltip)
		parent.set_item_checked(at, data.checked)
		parent.set_item_disabled(at, data.disabled)
		parent.set_item_metadata(at, data.metadata)


# 子メニューも含めて番号から項目を探す。見つかれば [メニュー, 位置]、無ければ空。
static func find(menu: PopupMenu, id: int) -> Array:
	for i in menu.item_count:
		var child := menu.get_item_submenu_node(i)
		if child == null and not menu.is_item_separator(i) and menu.get_item_id(i) == id:
			return [menu, i]
		if child != null:
			var found := find(child, id)
			if not found.is_empty():
				return found
	return []


static func metadata(menu: PopupMenu, id: int) -> Variant:
	var found := find(menu, id)
	return null if found.is_empty() else (found[0] as PopupMenu).get_item_metadata(found[1])


# プリセット色メニューの項目名。パレットが1つなら色名だけ、複数なら「パレット名 ／ 色名」。
static func color_labels(books: Array) -> Array:
	var labels := []
	for book: Dictionary in books:
		for cell: Array in book.cells:
			if cell[1] != "":
				var label: String = cell[1] if books.size() == 1 else book.name + " ／ " + cell[1]
				if not labels.has(label):
					labels.append(label)
	return labels


static func _labels(board: Control, key: String) -> Dictionary:
	var labels := []
	var defaults := {}
	match key:
		"object":
			var tree: Array = JSON.parse_string(FileAccess.get_file_as_string(BLANK_MENU))
			# メディア → フィルタ効果 → フィルタオブジェクトだけの物の順。同じ名前は最初の階層を既定にする。
			for branch: String in [OBJECT_BRANCHES[0], OBJECT_BRANCHES[2], OBJECT_BRANCHES[1]]:
				for entry: Variant in tree:
					if entry is Array and entry[0] == branch:
						_leaves(preload("cutscene_alias.gd").extend_tree(branch, entry[1]), "", labels, defaults)
			# 実機の設定一覧はメニューの枝を展開した順とは異なる。
			# 出力専用の設定はここだけに追加し、空白側の候補には入れない。
			var catalog: Array = JSON.parse_string(FileAccess.get_file_as_string(OBJECT_CATALOG))
			for label in labels:
				if not catalog.has(label):
					catalog.append(label)
			labels = catalog
			# 実機の新規効果は既定項目の後ろ。空白から追加する独立帯には混ぜない。
			for alias: Dictionary in preload("cutscene_effect_alias.gd").registered():
				var id: String = EFFECT_PREFIX + alias.name
				labels.append(id)
				defaults[id] = alias.label
		"movement":
			for item: Array in load(MOVEMENT_MENU).ITEMS:
				labels.append(item[0])
		"color":
			labels = color_labels(board._color_panel.palettes.books)
		"font":
			var fonts := Array(OS.get_system_fonts())
			fonts.sort()
			labels = fonts
	return {"labels": labels, "defaults": defaults}


static func _leaves(tree: Array, folder: String, labels: Array, defaults: Dictionary) -> void:
	for entry: Variant in tree:
		if entry is Array:
			_leaves(entry[1], entry[0] if folder.is_empty() else folder + "\\" + entry[0], labels, defaults)
		elif not labels.has(entry):
			labels.append(entry)
			defaults[entry] = folder


# 呼び出し元が個別に付けた見た目（配色・書体・チェック印）を子メニューにも写す。
static func _copy_look(from: PopupMenu, to: PopupMenu) -> void:
	to.theme = from.theme
	for item: String in ["panel", "hover", "separator"]:
		if from.has_theme_stylebox_override(item):
			to.add_theme_stylebox_override(item, from.get_theme_stylebox(item))
	for item: String in ["checked", "unchecked", "radio_checked", "radio_unchecked", "submenu"]:
		if from.has_theme_icon_override(item):
			to.add_theme_icon_override(item, from.get_theme_icon(item))
	for item: String in ["font_color", "font_hover_color", "font_disabled_color"]:
		if from.has_theme_color_override(item):
			to.add_theme_color_override(item, from.get_theme_color(item))
	for item: String in ["v_separation", "h_separation"]:
		if from.has_theme_constant_override(item):
			to.add_theme_constant_override(item, from.get_theme_constant(item))
	if from.has_theme_font_override("font"):
		to.add_theme_font_override("font", from.get_theme_font("font"))
	if from.has_theme_font_size_override("font_size"):
		to.add_theme_font_size_override("font_size", from.get_theme_font_size("font_size"))
