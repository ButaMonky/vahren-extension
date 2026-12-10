# 戦略地図のメニューを使う試験向けに、画面の項目から同じ信号を送る。
extends RefCounted


static func press_item(editor: Node, caption: String, prefix := false) -> bool:
	if editor == null:
		return false
	var bar := editor.find_child("StrategyMenuBar", true, false) as Control
	if bar == null or not bar.is_visible_in_tree():
		return false
	for child in bar.get_children():
		var menu := child as MenuButton
		if menu == null or menu.disabled or not menu.is_visible_in_tree():
			continue
		var popup := menu.get_popup()
		for index in popup.item_count:
			if popup.is_item_disabled(index) or popup.is_item_separator(index):
				continue
			var label := popup.get_item_text(index)
			if label == caption or (prefix and label.begins_with(caption)):
				popup.id_pressed.emit(popup.get_item_id(index))
				return true
	return false


# 「新規」の背景選択を押す。作品が切り替わる前の排他窓を残さない。
static func start_blank_world(editor: Node) -> bool:
	var dialog := editor.find_child("StrategyNewMapBackground", true, false) as AcceptDialog
	if dialog == null or not dialog.visible:
		return false
	for button: Button in dialog.find_children("*", "Button", true, false):
		if button.text == "白紙で始める" and not button.disabled and button.is_visible_in_tree():
			button.pressed.emit()
			return true
	return false
