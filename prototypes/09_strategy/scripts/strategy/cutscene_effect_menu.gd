# 帯の右クリックと設定欄の＋・右クリックで同じ分類と表示設定を使う。
extends RefCounted

const PopupStyle := preload("cutscene_popup_style.gd")
const Alias := preload("cutscene_effect_alias.gd")
const Attached := preload("cutscene_attached_effects.gd")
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


static func build(board: Control, track: Dictionary, visual := [], anchor: Variant = null) -> PopupMenu:
	var snapshots := {}
	return _menu(_items(track, visual, snapshots), board, track, visual.is_empty(), anchor, snapshots)


static func available(track: Dictionary) -> bool:
	return not track.is_empty() and (not FileAccess.file_exists(Order.file("object")) or not _items(track, []).is_empty())


static func _items(track: Dictionary, visual: Array, snapshots := {}) -> Array:
	var tree: Array = visual
	if track.get("kind") in Attached.Filters.AUDIO_KINDS or track.get("kind") == "audio_group_control":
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
				# 手ぶれなどと同じ場所に、カメラの動きを自分で書けるスクリプト制御を並べる（#2673 段階6g）。
				tree.append([entry[0], entry[1] + ["スクリプト制御"]])
	elif tree.is_empty():
		tree = _branch(BAND_MENU, FILTER)
	if _video_with_audio(track):
		# 音声付きの動画ファイルは映像と音声の両方の物なので、音声フィルタ効果も付けられる（AviUtl2 と同じ）。
		tree = tree + _branch(Order.BLANK_MENU, BRANCH).filter(func(item): return item is Array and item[0] == "音声効果")
	var extended := Alias.extend(tree, snapshots)
	return Order.object_tree(BRANCH, extended, snapshots)


static func _video_with_audio(track: Dictionary) -> bool:
	var video: Variant = track.get("video")
	return video is Dictionary and video.get("audio") == true and not String(video.get("sound", "")).is_empty()


# ユーザーが指定した階層名を「整列」などの編集コマンドとして解釈しない。
static func _menu(tree: Array, board: Control, track: Dictionary, from_settings: bool, anchor: Variant = null, snapshots := {}) -> PopupMenu:
	var menu := PopupMenu.new()
	for entry: Variant in tree:
		if entry is Array:
			menu.add_submenu_node_item(entry[0], _menu(entry[1], board, track, from_settings, anchor, snapshots))
		else:
			menu.add_item(entry)
			if not board._can_edit_target(track) or (not snapshots.has(entry) and Attached.Filters.kind_for(entry, true).is_empty()):
				menu.set_item_disabled(menu.item_count - 1, true)
	menu.index_pressed.connect(_choose.bind(menu, board, track, from_settings, anchor, snapshots))
	return menu


static func _choose(index: int, menu: PopupMenu, board: Control, track: Dictionary, from_settings: bool, anchor: Variant = null, snapshots := {}) -> void:
	if from_settings and not is_same(board._current(), track):
		return
	if not menu.is_item_disabled(index) and menu.get_item_submenu(index).is_empty():
		var label := menu.get_item_text(index)
		var saved: Dictionary = snapshots.get(label, {})
		Attached.append(board, track, saved.get("filter_name", label), anchor, saved)


# 設定欄を閉じたままでも、操作元のウィンドウで既存帯に追加できる。
static func can_open(board: Control) -> bool:
	var track: Dictionary = board._current()
	return board._can_edit_target(track) and available(track)


static func shortcut(board: Control, event: InputEventKey, window: Window) -> bool:
	if event.get_keycode_with_modifiers() != KEY_E or event.echo or not event.pressed:
		return false
	# マウス操作中にポップアップを開くと、解放が元の編集部品に届かなくなる。
	var guide_drag: Dictionary = board._object_guide._drag
	if not board._timeline._band_id.is_empty() \
			or (not guide_drag.is_empty() and guide_drag.get("mode") != "marquee"):
		return true
	return open(board, window)


static func open(board: Control, window: Window) -> bool:
	if not can_open(board) or window.has_node("StoryEffectKeyMenu"):
		return false
	var menu := build(board, board._current())
	menu.name = &"StoryEffectKeyMenu"
	PopupStyle.apply(menu)
	_space(menu)
	menu.force_native = not window.gui_embed_subwindows
	window.add_child(menu)
	menu.popup_hide.connect(menu.queue_free)
	board.tree_exiting.connect(menu.queue_free, CONNECT_ONE_SHOT)
	show_at(menu, window)
	return true


# キーと右クリックの双方で、分離先の表示領域と画面座標を使い分ける。
static func show_at(menu: PopupMenu, window: Window, local := Vector2.INF) -> void:
	menu.reset_size()
	var point := Vector2i(local if local.is_finite() else window.get_mouse_position())
	var area := Rect2i(window.get_visible_rect())
	if not window.gui_embed_subwindows:
		point = Vector2i(window.get_screen_transform() * local) if local.is_finite() else DisplayServer.mouse_get_position()
		area = DisplayServer.screen_get_usable_rect(window.current_screen)
		for i in DisplayServer.get_screen_count():
			var screen := DisplayServer.screen_get_usable_rect(i)
			if screen.has_point(point):
				area = screen
				break
	menu.popup(Rect2i(_position(point, menu.size, area), menu.size))


# 実機では下に入り切らないとき、ポインターがメニューの下端になる。
static func _position(point: Vector2i, extent: Vector2i, area: Rect2i) -> Vector2i:
	if point.y + extent.y > area.end.y and point.y - extent.y >= area.position.y:
		point.y -= extent.y
	return point.clamp(area.position, (area.end - extent).max(area.position))


# 144dpi実測。親の15分類と色調整の7項目は列の右余白が異なる。
static func _space(menu: PopupMenu) -> void:
	PopupStyle._space_column(menu, 22 if menu.get_children().any(func(n): return n is PopupMenu) else 36, true)
	for child: Node in menu.get_children():
		if child is PopupMenu:
			_space(child)
			child.visibility_changed.connect(PopupStyle._overlap_right.bind(menu, child, 6))
