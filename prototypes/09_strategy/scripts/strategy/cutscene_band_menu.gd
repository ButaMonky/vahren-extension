# AviUtl2 2.1.21a の「レイヤー円」から取得した帯メニュー。
extends RefCounted

const Groups := preload("cutscene_band_groups.gd")
const Keys := preload("cutscene_key_tools.gd")
const MENU := "res://scripts/strategy/cutscene_band_menu.json"
const FILTER := "オブジェクトにフィルタ効果を追加"


static func build(board: Control, index: int) -> PopupMenu:
	var popup := PopupMenu.new()
	popup.name = &"StoryBandMenu"
	var track: Dictionary = board.shot.tracks[index]
	var ids := Groups.expand(board.shot, board._band_selection if board._band_selection.has(track.id) else {track.id: true})
	var members: Array = board.shot.tracks.filter(func(t: Dictionary) -> bool: return ids.has(t.id))
	var editable := not members.any(func(t: Dictionary) -> bool: return t.get("locked", false))
	var group := Groups.group_of(track)
	var together := not group.is_empty() and members.all(func(t: Dictionary) -> bool: return Groups.group_of(t) == group)
	var enabled := {
		"切り取り": editable, "コピー": editable, "削除": editable, "複製": editable,
		"貼り付け": board._last_copy_was_bands and not board._band_clipboard.is_empty(),
		"分割": ids.size() == 1 and board.time >= track.start + board.TRACK_MIN_LENGTH - 0.000001
				and board.time <= track.end - board.TRACK_MIN_LENGTH + 0.000001,
		"オブジェクト名を変更": true,
		"グループ化": editable and ids.size() > 1 and not together,
		"グループ解除": editable and members.any(func(t: Dictionary) -> bool: return t.has("band_group")),
	}
	var entries: Array = JSON.parse_string(FileAccess.get_file_as_string(MENU))
	_fill(popup, entries, enabled)
	popup.index_pressed.connect(_activate.bind(popup, board, String(track.id)))
	board._panel_layout.append_menu(popup, "timeline")
	preload("cutscene_blank_menu.gd").style_popup(popup)
	return popup


static func _fill(menu: PopupMenu, entries: Array, enabled := {}) -> void:
	for item: Variant in entries:
		var label: String = item[0] if item is Array else item
		if not enabled.is_empty() and label in ["左側に詰める", "長さを変更", FILTER, "中間点を追加", "グループ化", "上のオブジェクトでクリッピング", "エイリアスをファイルに保存"]:
			menu.add_separator()
		var i := menu.item_count
		if item is Array:
			var child := PopupMenu.new()
			_fill(child, item[1])
			menu.add_submenu_node_item(label, child)
			menu.set_item_disabled(i, label == "整列")
		else:
			menu.add_item(label)
			menu.set_item_disabled(i, not enabled.get(label, false))


static func _activate(i: int, menu: PopupMenu, board: Control, id: String) -> void:
	if menu.is_item_disabled(i) or menu.is_item_separator(i) or not menu.get_item_submenu(i).is_empty():
		return
	var index := Keys.track_index(board.shot, id)
	if index < 0 or board.shot.tracks[index].get("locked", false):
		return
	var action := menu.get_item_text(i)
	if action == "貼り付け":
		board._paste_bands()
		return
	if not board._band_selection.has(id):
		board._select_band(index, false)
	elif board.selected != index:
		board.select_track(index)
	match action:
		"切り取り": board._remove_bands(true)
		"コピー": board._copy_bands()
		"削除": board._remove_bands(false)
		"複製": board._duplicate_bands()
		"分割": board._split_current_track()
		"オブジェクト名を変更": board._rename_layer(board.shot.tracks[index], true)
		"グループ化", "グループ解除": board._group_bands(action == "グループ解除")
