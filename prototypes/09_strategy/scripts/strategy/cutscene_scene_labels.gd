# シーンリストの見出しから、表示するラベルを切り替える。
# 区切りはメニューの階層だけに使い、一覧はラベル全体の一致で絞る。
extends RefCounted

var selected: Variant = null
var options := {}
var _document := {}


func begin(model: Dictionary) -> void:
	if not is_same(model, _document):
		_document = model
		selected = null
	options.clear()


func include(model: Dictionary) -> bool:
	var settings: Variant = model.get("scene_settings")
	var label := ""
	if settings is Dictionary and settings.get("label") is String:
		label = settings.label
	if not label.is_empty():
		options[label] = true
	return selected == null or selected == label


func caption() -> String:
	if selected == null:
		return "シーンリスト"
	var text := "ラベルなし" if selected == "" else str(selected).replace("\\", ">")
	return "シーンリスト [%s]" % text


func _item(menu: PopupMenu, title: String, value: Variant, choose: Callable) -> void:
	var index := menu.item_count
	menu.add_check_item(title)
	menu.set_item_metadata(index, value)
	menu.set_item_checked(index, selected == value)
	if not menu.index_pressed.is_connected(_select.bind(menu,choose)):
		menu.index_pressed.connect(_select.bind(menu,choose))


func _select(index: int, menu: PopupMenu, choose: Callable) -> void:
	choose.call(menu.get_item_metadata(index))


func popup(choose: Callable) -> PopupMenu:
	var menu := PopupMenu.new()
	menu.name = &"StorySceneLabels"
	_item(menu, "全て表示", null, choose)
	menu.add_separator()
	_item(menu, "ラベルなし", "", choose)
	var paths := {"": menu}
	var branches := {}
	for label: String in options:
		var parts := label.split("\\", false)
		if parts.is_empty():
			continue
		var parent := menu
		var path := ""
		for i in parts.size() - 1:
			path += parts[i] + "\\"
			if not paths.has(path):
				var child := PopupMenu.new()
				branches[path] = parent.item_count
				parent.add_submenu_node_item(parts[i], child)
				paths[path] = child
			if selected == label:
				parent.set_item_checked(branches[path], true)
			parent = paths[path]
		_item(parent, parts[-1], label, choose)
	preload("cutscene_popup_style.gd").apply(menu)
	return menu
