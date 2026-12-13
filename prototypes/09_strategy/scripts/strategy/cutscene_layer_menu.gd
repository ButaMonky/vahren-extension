extends RefCounted

const ViewMenu := preload("cutscene_blank_menu.gd")
const Layers := preload("cutscene_layers.gd")
const Terms := preload("res://scripts/editor/editor_terms.gd")
const ViewDrag := preload("cutscene_layer_view_drag.gd")
const RENAME := 100
const AUX := 110


static func build(board: Control, index: int, layer: int) -> PopupMenu:
	var menu := PopupMenu.new()
	menu.name = &"StoryLayerMenu"
	var tracks: Array = board.shot.tracks
	var lock_index := index
	var shown := index < 0
	var visual := -1
	var numbers := Layers.layers_in_track_order(board.shot)
	for i in tracks.size():
		if numbers[i] != layer:
			continue
		if tracks[i].get("locked", false):
			lock_index = i
		var audio: bool = tracks[i].kind == "audio"
		if not audio:
			visual = i
		var hidden: Dictionary = board._preview_muted_ids if audio else board._preview_hidden_ids
		shown = shown or not hidden.has(tracks[i].id)
	var locked: bool = lock_index >= 0 and tracks[lock_index].get("locked", false)
	menu.add_check_item("レイヤーのロック")
	menu.set_item_checked(0, locked)
	menu.set_item_disabled(0, index < 0)
	menu.set_item_metadata(0, board._layer_action.bind(lock_index, 3, layer))
	menu.add_check_item("レイヤーの表示")
	menu.set_item_checked(1, shown)
	menu.set_item_disabled(1, index < 0)
	menu.set_item_metadata(1, board._toggle_layer_preview.bind(layer, false))
	menu.add_item("レイヤーを設定")
	menu.set_item_metadata(2, board._layer_panel.show_layer.bind(layer))
	menu.add_item("レイヤー名を変更", RENAME)
	menu.set_item_disabled(3, locked)
	menu.add_item("他のレイヤーを表示/非表示")
	menu.set_item_metadata(4, board._toggle_layer_preview.bind(layer, true))
	menu.add_separator()
	for action in [4, 5]:
		var pos := menu.item_count
		menu.add_item("レイヤーを挿入" if action == 4 else "レイヤーを削除")
		menu.set_item_disabled(pos, locked and action == 5)
		menu.set_item_metadata(pos, _shift.bind(board, index, layer, action, locked))
	menu.add_separator()
	_heights(menu, board._timeline)
	if board._timeline_actions.visible:
		_auxiliary(menu, board, index, layer, visual, locked)
	menu.id_pressed.connect(func(id: int):
		if id == RENAME and not locked:
			board._rename_layer(layer))
	# 共通メニューが index_pressed で各項目の Callable を実行する。
	ViewMenu.append_view(menu, board)
	# 段名ではオプションとウィンドウ配置が同じ区画に並ぶ。
	if menu.is_item_separator(menu.item_count - 2):
		menu.remove_item(menu.item_count - 2)
	return menu


static func _shift(board: Control, index: int, layer: int, action: int, locked: bool) -> void:
	if index >= 0 and not locked:
		board.select_track(index)
	board._layer_menu_action(action, layer)


static func _heights(menu: PopupMenu, line: Control) -> void:
	var child := PopupMenu.new()
	for i in 3:
		child.add_radio_check_item(["大", "中", "小"][i])
		child.set_item_checked(i, line.row_height == ViewDrag.HEIGHTS[2 - i])
	child.index_pressed.connect(func(i: int):
		line._view_drag._set_height(line, ViewDrag.HEIGHTS[2 - i], line._scroll_y() / line.row_height))
	menu.add_submenu_node_item("レイヤーの表示", child)


static func _auxiliary(menu: PopupMenu, board: Control, index: int, layer: int, visual: int, locked: bool) -> void:
	menu.add_separator()
	var labels := ["段を1つ上へ", "段を1つ下へ", Terms.text("layer.to_back"), Terms.text("layer.to_front")]
	for i in labels.size():
		menu.add_item(labels[i])
		menu.set_item_disabled(menu.item_count - 1, locked)
		menu.set_item_metadata(menu.item_count - 1, _shift.bind(board, index, layer, i, locked))
	if index < 0:
		return
	var track: Dictionary = board.shot.tracks[index]
	var line: Control = board._timeline
	var checked := [line._expanded.has(track.id),
		visual >= 0 and not board._preview_hidden_ids.has(board.shot.tracks[visual].id),
		not board._preview_muted_ids.has(track.id), locked, board._preview_solo_id == track.id]
	for button in [0, 1, 2, 4]:
		if (button == 1 and visual < 0) or (button in [2, 4] and track.kind != "audio"):
			continue
		menu.add_check_item(Terms.text(line.ROW_BUTTONS[button]), AUX + button)
		menu.set_item_checked(menu.item_count - 1, checked[button])
	menu.id_pressed.connect(func(id: int):
		var button := id - AUX
		if button in [0, 1, 2, 4]:
			board._layer_action(visual if button == 1 else index, button, layer if button == 1 else -1))
