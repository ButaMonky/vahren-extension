# #1638: empty bookmark explanation without hiding the ordinary first-add route.
extends "res://tests/editor_issue_1638_media_browser.gd"

const EMPTY_HINT := "追加したフォルダーはここに表示されます"
const ADD_NAME := "ブックマークに追加"
const REMOVE_NAME := "ブックマークから削除"
var _bookmark_board: Control
var _bookmark_layout: Control
var _empty_hints: Array[bool] = []


func _finish_bookmark1638(code: int, result: Dictionary) -> void:
	if is_instance_valid(_bookmark_board):
		_bookmark_board.free()
	await process_frame
	print(("BOOKMARK1638_RESULT " if code == 0 else ("BOOKMARK1638_EXPECTED_RED " if code == 1 else "BOOKMARK1638_HOLD ")) \
		+ JSON.stringify(result))
	quit(code)


func _bookmark_popup1638() -> PopupMenu:
	var found: PopupMenu
	for child in _bookmark_layout.get_children():
		if child is PopupMenu and child.visible:
			if found != null or not child.is_embedded():
				return null
			found = child
	return found


func _push_bookmark_click1638(control: Control, mouse_button: MouseButton) -> bool:
	if control == null or not control.is_visible_in_tree() or control.get_window() != root:
		return false
	var point := control.get_global_transform_with_canvas() * (control.size * 0.5)
	if not root.get_visible_rect().has_point(point):
		return false
	var motion := InputEventMouseMotion.new()
	motion.position = point
	motion.global_position = point
	root.push_input(motion, true)
	var hover := root.gui_get_hovered_control()
	if hover != control and (hover == null or not control.is_ancestor_of(hover)):
		return false
	for down: bool in [true, false]:
		var event := InputEventMouseButton.new()
		event.position = point
		event.global_position = point
		event.button_index = mouse_button
		event.button_mask = (MOUSE_BUTTON_MASK_LEFT if mouse_button == MOUSE_BUTTON_LEFT else MOUSE_BUTTON_MASK_RIGHT) if down else 0
		event.pressed = down
		root.push_input(event, true)
	await _case_settle()
	return true


func _bookmark_button1638(panel: Control) -> Button:
	var back := panel.get("back") as Button
	for child in back.get_parent().get_children():
		if child is Button and child.accessibility_name == "ブックマーク":
			return child
	return null


func _open_bookmark_left1638(button: Button) -> PopupMenu:
	if button == null or button.disabled or button.tooltip_text != "ブックマークを表示":
		return null
	var presses: Array[int] = []
	var observe := func() -> void: presses.append(1)
	button.pressed.connect(observe)
	var delivered := await _push_bookmark_click1638(button, MOUSE_BUTTON_LEFT)
	button.pressed.disconnect(observe)
	return _bookmark_popup1638() if delivered and presses == [1] else null


func _menu_choice1638(popup: PopupMenu, expected_id: int) -> bool:
	var index := popup.get_item_index(expected_id)
	if index < 0 or popup.is_item_disabled(index) or popup.is_item_separator(index):
		return false
	var active_id: int = popup.get_instance_id()
	var picked: Array[int] = []
	popup.id_pressed.connect(func(id: int) -> void: picked.append(id))
	popup.grab_focus()
	popup.set_focused_item(index)
	await process_frame
	if not popup.has_focus() or popup.get_focused_item() != index:
		return false
	var down := InputEventAction.new()
	down.action = &"ui_accept"
	down.pressed = true
	root.push_input(down, true)
	var up_event := InputEventAction.new()
	up_event.action = &"ui_accept"
	up_event.pressed = false
	root.push_input(up_event, true)
	await _case_settle()
	return picked == [expected_id] and not is_instance_id_valid(active_id)


func _empty_bookmark_menu1638(popup: PopupMenu) -> bool:
	if popup == null:
		return false
	var add := popup.get_item_index(0)
	var remove := popup.get_item_index(1)
	if add < 0 or remove < 0 or popup.get_item_text(add) != ADD_NAME or popup.get_item_text(remove) != REMOVE_NAME \
			or popup.is_item_disabled(add) or not popup.is_item_disabled(remove):
		return false
	var captions := 0
	for i in popup.item_count:
		if popup.get_item_text(i) != EMPTY_HINT:
			continue
		if not popup.is_item_separator(i) or i >= add:
			return false
		captions += 1
	if captions > 1:
		return false
	_empty_hints.append(captions == 1)
	return true


func _no_empty_hint1638(popup: PopupMenu) -> bool:
	for i in popup.item_count:
		if popup.get_item_text(i) == EMPTY_HINT:
			return false
	return true


func _protected_bookmark_state1638(peer: Control) -> Dictionary:
	var model: Dictionary = _bookmark_board.get("shot")
	var edit: Dictionary = _bookmark_board.call("get_edit_history")
	var files := peer.get("files") as ItemList
	var peer_box := peer.get("path") as LineEdit
	var locations: Array = peer.get("history")
	var bookmarks: Array = peer.get("bookmarks")
	return {"model": model.duplicate(true), "edit": edit.duplicate(true), "time": _bookmark_board.get("time"),
		"selected": _bookmark_board.get("selected"), "dirty": _bookmark_board.call("is_edit_dirty"),
		"peer_history": locations.duplicate(), "peer_bookmarks": bookmarks.duplicate(),
		"peer_address": peer_box.text, "peer_selection": files.get_selected_items()}


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 2 or args[0] != "--owned-bookmark1638" or args[1] not in ["stock", "candidate"] \
			or AudioServer.get_driver_name() != "Dummy":
		await _finish_bookmark1638(3, {"hold": "private integrated author lane with Dummy required"})
		return
	var old := args[1] == "stock"
	root.size = Vector2i(1920, 1080)
	root.content_scale_size = root.size
	root.gui_embed_subwindows = true
	var fit := root.get_node_or_null(^"ScreenFit")
	if fit != null and root.size_changed.is_connected(fit.fit):
		root.size_changed.disconnect(fit.fit)
	var base := ProjectSettings.globalize_path("user://bookmark-1638-%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()])
	var real_a := base.path_join("A")
	var real_b := base.path_join("B")
	if DirAccess.dir_exists_absolute(base) or DirAccess.make_dir_recursive_absolute(real_a) != OK \
			or DirAccess.make_dir_recursive_absolute(real_b) != OK:
		await _finish_bookmark1638(3, {"hold": "private A and B locations were not created"})
		return
	_bookmark_board = Board.new()
	root.add_child(_bookmark_board)
	_bookmark_board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_bookmark_board.call("edit_shot", {"duration": 8.0, "layer_order": "free", "tracks": [
		{"id": "keep", "kind": "text", "layer": 1, "start": 0.0, "end": 4.0, "properties": {"text": "元の場面"}}]})
	_bookmark_board.call("seek", 1.25)
	_bookmark_layout = _bookmark_board.get("_panel_layout")
	_bookmark_layout.call("_set_open", "media1", true)
	_bookmark_layout.call("_set_open", "media3", true)
	await _case_settle()
	var panels: Dictionary = _bookmark_layout.get("_panels")
	var panel: Control = panels.media3
	var peer: Control = panels.media1
	if panel.get_window() != root or peer.get_window() != root or not panel.is_visible_in_tree():
		await _finish_bookmark1638(3, {"hold": "expected two integrated media panes"})
		return
	peer.call("navigate", real_b)
	panel.call("navigate", real_a)
	var field := panel.get("path") as LineEdit
	var button := _bookmark_button1638(panel)
	var stable := _protected_bookmark_state1638(peer)
	var initial_cursor: int = panel.get("cursor")
	var initial_history: Array = panel.get("history").duplicate()
	var a_directory := DirAccess.open(real_a)
	var changes: Array[int] = []
	panel.connect(&"folder_changed", func() -> void: changes.append(1))
	if field.text != panel.call("folder_label") or initial_cursor < 0 or a_directory == null \
			or initial_history[initial_cursor] != a_directory.get_current_dir() or not panel.get("bookmarks").is_empty():
		await _finish_bookmark1638(3, {"hold": "initial address and empty bookmarks admission"})
		return
	var shown := await _open_bookmark_left1638(button)
	if not _empty_bookmark_menu1638(shown) or not await _menu_choice1638(shown, 0) \
			or panel.get("bookmarks") != [initial_history[initial_cursor]] or panel.get("cursor") != initial_cursor \
			or panel.get("history") != initial_history or not changes.is_empty():
		await _finish_bookmark1638(3, {"hold": "clicking empty-left must leave a working first Add, with no navigation"})
		return
	var saved_path: String = panel.get("bookmarks")[0]
	if not await _address_enter_bookmark1638(panel, real_b) or changes != [1]:
		await _finish_bookmark1638(3, {"hold": "move to B using the unchanged address field"})
		return
	shown = await _open_bookmark_left1638(button)
	if shown == null or shown.item_count != 1 or shown.get_item_text(0) != saved_path or not _no_empty_hint1638(shown) \
			or not await _menu_choice1638(shown, 0) or panel.get("history")[panel.get("cursor")] != saved_path or changes != [1,1]:
		await _finish_bookmark1638(3, {"hold": "populated bookmark left must be only the saved list and reopen A"})
		return
	var after_return: Array = panel.get("history").duplicate()
	var after_return_cursor: int = panel.get("cursor")
	if not await _push_bookmark_click1638(panel.get("files") as Control, MOUSE_BUTTON_RIGHT):
		await _finish_bookmark1638(3, {"hold": "real context click did not reach the media pane"})
		return
	shown = _bookmark_popup1638()
	var remove := shown.get_item_index(1) if shown != null else -1
	if shown == null or remove < 0 or shown.get_item_text(remove) != REMOVE_NAME or not _no_empty_hint1638(shown) \
			or not await _menu_choice1638(shown, 1) or not panel.get("bookmarks").is_empty() or changes != [1,1] \
			or panel.get("history") != after_return or panel.get("cursor") != after_return_cursor:
		await _finish_bookmark1638(3, {"hold": "ordinary right click removal must remain linked and must not navigate"})
		return
	shown = await _open_bookmark_left1638(button)
	if not _empty_bookmark_menu1638(shown) or _protected_bookmark_state1638(peer) != stable or changes != [1,1] \
			or panel.get("history")[panel.get("cursor")] != saved_path:
		await _finish_bookmark1638(3, {"hold": "empty after removal, other pane, author playback position, and author state"})
		return
	# Unselected final popup only: normal ownership still tears it down with Board.
	var out := {"empty_left_visual_hint_present": _empty_hints, "left_add_reopen_and_right_remove": true,
		"peer_author_history_time_unchanged": true, "physical_pointer": false}
	if old and _empty_hints == [false, false]:
		await _finish_bookmark1638(1, out)
	elif not old and _empty_hints == [true, true]:
		await _finish_bookmark1638(0, out)
	else:
		out["hold"] = "unexpected empty-left result for declared arm"
		await _finish_bookmark1638(3, out)


func _address_enter_bookmark1638(panel: Control, address: String) -> bool:
	var field := panel.get("path") as LineEdit
	if field == null or not field.is_visible_in_tree() or field.get_window() != root:
		return false
	var received: Array[String] = []
	var observer := func(value: String) -> void: received.append(value)
	field.text_submitted.connect(observer)
	await _submit_address(panel, address)
	field.text_submitted.disconnect(observer)
	return received == [address]
