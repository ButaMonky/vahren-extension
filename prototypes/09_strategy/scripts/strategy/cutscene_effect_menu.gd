# 帯の右クリックと設定欄の＋・右クリックで同じ分類と表示設定を使う。
extends RefCounted

const Order := preload("cutscene_menu_order.gd")
const BAND_MENU := "res://scripts/strategy/cutscene_band_menu.json"
const FILTER := "オブジェクトにフィルタ効果を追加"
const BRANCH := "フィルタ効果を追加"


static func _branch(path: String, name: String) -> Array:
	var entries: Array = JSON.parse_string(FileAccess.get_file_as_string(path))
	return _category(entries, name)


static func _category(entries: Array, name: String) -> Array:
	for entry: Variant in entries:
		if entry is Array and entry[0] == name:
			return entry[1]
	return []


static func build(track: Dictionary, visual := []) -> PopupMenu:
	return _menu(_items(track, visual))


static func available(track: Dictionary) -> bool:
	return not track.is_empty() and (not FileAccess.file_exists(Order.file("object")) or not _items(track, []).is_empty())


static func _items(track: Dictionary, visual: Array) -> Array:
	var tree: Array = visual
	if track.get("kind") == "audio":
		tree = _branch(Order.BLANK_MENU, BRANCH).filter(func(item): return item is Array and item[0] == "音声効果")
	elif track.get("kind") == "camera_control":
		tree = []
		# 画像側にも「カメラ制御」があるが、材質設定とオプションは制御帯には出さない。
		var image_items := _branch(BAND_MENU, FILTER) if visual.is_empty() else visual
		var image_only := _category(image_items, "カメラ制御")
		for entry: Variant in _branch(Order.BLANK_MENU, BRANCH):
			if entry is Array and entry[0] == "カメラ制御":
				var lights: Array = entry[1].filter(func(label): return label not in image_only)
				tree.append([entry[0], lights])
			elif entry is Array and entry[0] == "カメラ効果":
				tree.append(entry)
	elif tree.is_empty():
		tree = _branch(BAND_MENU, FILTER)
	return Order.object_tree(BRANCH, tree)


# ユーザーが指定した階層名を「整列」などの編集コマンドとして解釈しない。
static func _menu(tree: Array) -> PopupMenu:
	var menu := PopupMenu.new()
	for entry: Variant in tree:
		if entry is Array:
			menu.add_submenu_node_item(entry[0], _menu(entry[1]))
		else:
			menu.add_item(entry)
			menu.set_item_disabled(menu.item_count - 1, true)
	return menu
