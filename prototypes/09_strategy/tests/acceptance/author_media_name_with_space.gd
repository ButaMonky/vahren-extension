# #1638: choosing an actual space-bearing PNG with the media list's normal keyboard route.
extends "res://tests/editor_issue_1638_media_browser.gd"

const WITH_SPACE := "Red Fox.png"
const WITHOUT_SPACE := "RedFox.png"
const UNMATCHED_SPACE := "Quiet.png"
var _name_board: Control


func _finish_name1638(code: int, outcome: Dictionary) -> void:
	if is_instance_valid(_name_board):
		_name_board.free()
	await process_frame
	print(("MEDIA_NAME1638_RESULT " if code == 0 else ("MEDIA_NAME1638_EXPECTED_RED " if code == 1 else "MEDIA_NAME1638_HOLD ")) + JSON.stringify(outcome))
	quit(code)


func _name_index1638(list: ItemList, name: String) -> int:
	for index in list.item_count:
		if list.get_item_text(index) == name:
			return index
	return -1


func _picked_name1638(list: ItemList) -> String:
	var selected := list.get_selected_items()
	return list.get_item_text(selected[0]) if selected.size() == 1 else ""


func _push_name_key1638(key: Key, unicode: int = 0) -> void:
	for down: bool in [true, false]:
		var event := InputEventKey.new()
		event.keycode = key
		event.physical_keycode = key
		event.unicode = unicode
		event.pressed = down
		root.push_input(event, true)


func _type_red1638() -> void:
	_push_name_key1638(KEY_R, 114)
	_push_name_key1638(KEY_E, 101)
	_push_name_key1638(KEY_D, 100)


func _focus_name_row1638(list: ItemList, name: String) -> bool:
	var index := _name_index1638(list, name)
	if index < 0 or not list.is_visible_in_tree() or list.get_window() != root or list.get_v_scroll_bar().value != 0.0:
		return false
	var local := list.get_item_rect(index).get_center()
	var viewport_point := list.get_global_transform_with_canvas() * local
	if list.get_item_at_position(local, true) != index or not root.get_visible_rect().has_point(viewport_point):
		return false
	var motion := InputEventMouseMotion.new()
	motion.position = viewport_point
	motion.global_position = viewport_point
	root.push_input(motion, true)
	if root.gui_get_hovered_control() != list:
		return false
	for down: bool in [true, false]:
		var click := InputEventMouseButton.new()
		click.position = viewport_point
		click.global_position = viewport_point
		click.button_index = MOUSE_BUTTON_LEFT
		click.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
		click.pressed = down
		root.push_input(click, true)
	await _case_settle()
	return list == root.gui_get_focus_owner() and _picked_name1638(list) == name


func _pane_state1638(pane: Control) -> Dictionary:
	return {"history": pane.get("history").duplicate(), "cursor": pane.get("cursor"),
		"label": pane.call("folder_label"), "address": (pane.get("path") as LineEdit).text}


func _photo1638(folder: String, name: String, color: Color) -> bool:
	var image := Image.create(12, 8, false, Image.FORMAT_RGBA8)
	image.fill(color)
	return image.save_png(folder.path_join(name)) == OK


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 2 or args[0] != "--owned-name-space1638" or args[1] not in ["stock", "candidate"] \
			or AudioServer.get_driver_name() != "Dummy":
		await _finish_name1638(3, {"hold": "private integrated author lane with Dummy required"})
		return
	var old := args[1] == "stock"
	root.size = Vector2i(1920, 1080)
	root.content_scale_size = root.size
	root.gui_embed_subwindows = true
	var fit := root.get_node_or_null(^"ScreenFit")
	if fit != null and root.size_changed.is_connected(fit.fit):
		root.size_changed.disconnect(fit.fit)
	var base := ProjectSettings.globalize_path("user://media-name-1638-%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()])
	var folder := base.path_join("A")
	var other := base.path_join("B")
	if DirAccess.dir_exists_absolute(base) or DirAccess.make_dir_recursive_absolute(folder) != OK \
			or DirAccess.make_dir_recursive_absolute(other) != OK \
			or not _photo1638(folder, WITH_SPACE, Color.CORAL) or not _photo1638(folder, WITHOUT_SPACE, Color.ROYAL_BLUE) \
			or not _photo1638(folder, "Red　Fox.png", Color.BLACK) or not _photo1638(folder, UNMATCHED_SPACE, Color.WHITE) or not _photo1638(other, WITH_SPACE, Color.GREEN):
		await _finish_name1638(3, {"hold": "isolated PNGs with distinct sources"})
		return
	_name_board = Board.new()
	root.add_child(_name_board)
	_name_board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var shot := {"duration": 8.0, "layer_order": "free", "tracks": [
		{"id": "keep", "kind": "text", "layer": 1, "start": 0.0, "end": 4.0, "properties": {"text": "元の場面"}}]}
	_name_board.call("edit_shot", shot)
	_name_board.call("seek", 1.25)
	var layout: Control = _name_board.get("_panel_layout")
	layout.call("_set_open", "media1", true)
	layout.call("_set_open", "media3", true)
	await _case_settle()
	var panels: Dictionary = layout.get("_panels")
	var target: Control = panels.media3
	var peer: Control = panels.media1
	target.call("navigate", folder)
	peer.call("navigate", other)
	await _case_settle()
	var list := target.get("files") as ItemList
	var peer_list := peer.get("files") as ItemList
	if target.get_window() != root or peer.get_window() != root or not target.is_visible_in_tree() \
			or list.item_count != 4 or peer_list.item_count != 1 \
			or ProjectSettings.globalize_path(target.call("folder_label")) != folder \
			or ProjectSettings.globalize_path(peer.call("folder_label")) != other \
			or not await _focus_name_row1638(list, WITH_SPACE):
		await _finish_name1638(3, {"hold": "real author media row did not obtain input focus"})
		return
	shot = _name_board.get("shot")
	var model := shot.duplicate(true)
	var before_history: Dictionary = _name_board.call("get_edit_history")
	var initial_selection: int = _name_board.get("selected")
	var pane_before := _pane_state1638(target)
	var peer_before := _pane_state1638(peer)
	# Seed another pane with a nonempty existing selection; the key/input proof is only for the visible target.
	peer_list.select(0)
	var peer_selected := peer_list.get_selected_items()
	if peer_selected != PackedInt32Array([0]):
		await _finish_name1638(3, {"hold": "failed to seed independent pane selection"})
		return
	var activated: Array[String] = []
	var changes: Array[int] = []
	list.item_activated.connect(func(index: int) -> void: activated.append(list.get_item_text(index)))
	target.connect(&"folder_changed", func() -> void: changes.append(1))

	# These controls use native multi-selection, not the EX's name search.
	_push_name_key1638(KEY_SPACE, 32)
	var standalone := list.get_selected_items().is_empty()
	_push_name_key1638(KEY_Q, 113)
	var q_selected := _picked_name1638(list) == UNMATCHED_SPACE
	_push_name_key1638(KEY_SPACE, 32)
	var no_candidate := list.get_selected_items().is_empty()
	await create_timer(1.06, true, false, true).timeout
	_type_red1638()
	var red_selected := _picked_name1638(list) in [WITH_SPACE, WITHOUT_SPACE]
	var red_done := Time.get_ticks_msec()
	await create_timer(1.06, true, false, true).timeout
	var expired_input := Time.get_ticks_msec() - red_done >= 1000 and root.gui_get_focus_owner() == list
	_push_name_key1638(KEY_SPACE, 32)
	var expired := list.get_selected_items().is_empty()
	_type_red1638()
	_push_name_key1638(KEY_F, 102)
	var unspaced := _picked_name1638(list) == WITHOUT_SPACE
	if not (standalone and q_selected and no_candidate and red_selected and expired_input and expired and unspaced) \
			or not activated.is_empty() or shot != model or _name_board.call("get_edit_history") != before_history:
		await _finish_name1638(3, {"hold": "native Space or ordinary no-space controls failed", "standalone": standalone,
			"q_selected": q_selected, "space_without_match": no_candidate, "red_selected": red_selected,
			"timed_out": expired_input, "expired_space": expired, "no_space": unspaced, "activated": activated})
		return

	# Set up a fresh list the same way as opening a folder; do not mutate search state directly.
	target.call("navigate", folder)
	await _case_settle()
	if _pane_state1638(target) != pane_before or changes != [1] or not await _focus_name_row1638(list, WITHOUT_SPACE):
		await _finish_name1638(3, {"hold": "same-folder setup changed location or failed real row focus"})
		return
	changes.clear()
	# Explicit selection interrupts the Space shortcut without changing EX's ordinary name buffer.
	var before_click := Time.get_ticks_msec()
	_type_red1638()
	var typed_red := _picked_name1638(list)
	var clicked_quiet := await _focus_name_row1638(list, UNMATCHED_SPACE)
	var click_ms := Time.get_ticks_msec() - before_click
	_push_name_key1638(KEY_SPACE, 32)
	if typed_red not in [WITH_SPACE, WITHOUT_SPACE] or not clicked_quiet or click_ms >= 1000 \
			or not list.get_selected_items().is_empty() or shot != model or not activated.is_empty() \
			or _name_board.call("get_edit_history") != before_history or not changes.is_empty():
		await _finish_name1638(3, {"hold": "real same-pane click must preserve native Space within the typing interval",
			"typed_red": typed_red, "quiet_click": clicked_quiet, "elapsed_ms": click_ms, "selected": _picked_name1638(list)})
		return
	target.call("navigate", folder)
	await _case_settle()
	if _pane_state1638(target) != pane_before or changes != [1] or not await _focus_name_row1638(list, WITHOUT_SPACE):
		await _finish_name1638(3, {"hold": "ordinary same-folder preparation after the mouse/Space contrast"})
		return
	changes.clear()
	# Supplemental existing control: fullwidth is an actual character, not native halfwidth Space.
	_type_red1638()
	_push_name_key1638(KEY_NONE,12288)
	_push_name_key1638(KEY_F,102)
	var fullwidth := _picked_name1638(list)
	_push_name_key1638(KEY_UP)
	if fullwidth != "Red　Fox.png" or shot != model or _name_board.call("get_edit_history") != before_history:
		await _finish_name1638(3, {"hold": "fullwidth existing search or model changed"})
		return
	var after_arrow := _picked_name1638(list)
	print("MEDIA2506_CONTRAST ",JSON.stringify({"fullwidth":fullwidth,"arrow":after_arrow,"no_data_change":shot==model,"no_edit":_name_board.call("get_edit_history")==before_history}))
	await create_timer(1.06, true, false, true).timeout

	var started := Time.get_ticks_msec()
	_type_red1638()
	var after_red := _picked_name1638(list)
	_push_name_key1638(KEY_SPACE, 32)
	var after_space := _picked_name1638(list)
	_push_name_key1638(KEY_F, 102)
	var named_png := _picked_name1638(list)
	var elapsed := Time.get_ticks_msec() - started
	if after_red not in [WITH_SPACE, WITHOUT_SPACE] or elapsed >= 250 \
			or not activated.is_empty() or named_png not in [WITH_SPACE, WITHOUT_SPACE] \
			or _name_board.call("get_edit_history") != before_history or shot != model:
		await _finish_name1638(3, {"hold": "ordinary timed typing did not reach a unique PNG selection", "typed_ms": elapsed,
			"after_red": after_red, "after_space": after_space, "selection": named_png})
		return
	_push_name_key1638(KEY_ENTER)
	await _case_settle()
	var new_history: Dictionary = _name_board.call("get_edit_history")
	var placed: Array[Dictionary] = []
	for track: Dictionary in shot.tracks:
		if track.get("kind") == "portrait":
			placed.append(track)
	var expected_source := folder.path_join(named_png)
	var source := ProjectSettings.globalize_path(String(placed[0].get("source", ""))) if placed.size() == 1 else ""
	if activated != [named_png] or source != expected_source \
			or shot.tracks.size() != 2 or model.tracks[0] not in shot.tracks or shot.duration != model.duration \
			or new_history.position != before_history.position + 1 or new_history.labels.size() != before_history.labels.size() + 1:
		await _finish_name1638(3, {"hold": "normal Enter did not create exactly one verified source band", "activated": activated,
			"selection": named_png, "source_name": source.get_file(), "history": new_history})
		return

	# The normal author Undo restores the original scene; this test does not save it.
	if not _name_board.call("undo_edit"):
		await _finish_name1638(3, {"hold": "ordinary author Undo refused"})
		return
	await _case_settle()
	var history_after_undo: Dictionary = _name_board.call("get_edit_history")
	if _name_board.get("shot") != model or history_after_undo.position != before_history.position \
			or history_after_undo.labels != new_history.labels or _name_board.get("selected") != initial_selection \
			or not is_equal_approx(float(_name_board.get("time")), 1.25) \
			or _pane_state1638(target) != pane_before or _pane_state1638(peer) != peer_before \
			or peer_list.get_selected_items() != peer_selected or not changes.is_empty():
		await _finish_name1638(3, {"hold": "origin scene, time, history, or independent media pane changed"})
		return

	var outcome := {"active_space_selected": after_space, "opened": named_png, "typed_ms": elapsed,
		"native_space_controls_unspaced_and_after_click": true, "ordinary_enter_source_and_undo_once": true,
		"peer_author_time_and_protected_track": true, "windows_physical_input": false, "saved": false}
	if old and named_png == WITHOUT_SPACE and after_space == "":
		await _finish_name1638(1, outcome)
	elif not old and named_png == WITH_SPACE and after_space == WITH_SPACE:
		await _finish_name1638(0, outcome)
	else:
		outcome["hold"] = "declared arm did not produce its expected Space behavior"
		await _finish_name1638(3, outcome)
