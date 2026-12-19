# #1638: input-level acceptance for the integrated author media address.
extends "res://tests/editor_issue_1638_media_browser.gd"

const ADDRESS_REASON := "指定のフォルダーを開けません"
const HISTORY_REASON := "履歴先を開けません"
var _media_board: Control
var _notice_checks := []
var _history_navigation_count: Array[int] = []
var _received_enters: Array[String] = []


func _end_address1638(code: int, details: Dictionary) -> void:
	if is_instance_valid(_media_board):
		_media_board.free()
	await process_frame
	print(("ADDRESS1638_RESULT " if code == 0 else ("ADDRESS1638_EXPECTED_RED " if code == 1 else "ADDRESS1638_HOLD ")) \
		+ JSON.stringify(details))
	quit(code)


# The borrowed helper sets only the field contents. This fixture observes the
# real LineEdit confirmation in the owning integrated viewport.
func _address_enter1638(panel: Control, value: String) -> bool:
	var field := panel.get("path") as LineEdit
	if field == null or not field.is_visible_in_tree() or not field.editable or field.get_window() != root:
		return false
	var before := _received_enters.size()
	await _submit_address(panel, value)
	return _received_enters.size() == before + 1 and _received_enters[before] == value


func _snapshot1638(panel: Control) -> Dictionary:
	var files := panel.get("files") as ItemList
	var field := panel.get("path") as LineEdit
	var rows := []
	for i in files.item_count:
		rows.append([files.get_item_text(i), files.get_item_metadata(i).duplicate(true)])
	var c: int = panel.get("cursor")
	var hist: Array = panel.get("history")
	var back_btn := panel.get("back") as Button
	var forward_btn := panel.get("forward") as Button
	return {"cursor": c, "history": hist.duplicate(), "display_path": field.text, "path_tooltip": field.tooltip_text,
		"items": rows, "selection": files.get_selected_items(), "back_disabled": back_btn.disabled,
		"forward_disabled": forward_btn.disabled}


func _notice1638(panel: Control) -> Control:
	var files := panel.get("files") as ItemList
	return files.get_node_or_null("HistoryUnavailable") as Control


func _show_text1638(panel: Control) -> String:
	var notice := _notice1638(panel)
	if notice == null or not notice.is_visible_in_tree():
		return ""
	var label := notice.get_node_or_null("HistoryMessage") as Label
	if label == null or notice.get_window() != panel.get_window() or not label.is_visible_in_tree() \
			or notice.mouse_filter != Control.MOUSE_FILTER_IGNORE or label.mouse_filter != Control.MOUSE_FILTER_IGNORE \
			or notice.focus_mode != Control.FOCUS_NONE:
		return "<invalid notice>"
	return label.text


func _press_back1638(panel: Control) -> bool:
	var button := panel.get("back") as Button
	if button == null or button.disabled or not button.is_visible_in_tree() or button.get_window() != root:
		return false
	var accepted: Array[int] = []
	var observe := func() -> void: accepted.append(1)
	button.pressed.connect(observe)
	var at := button.get_global_transform_with_canvas() * (button.size * 0.5)
	if not root.get_visible_rect().has_point(at):
		return false
	await _history_gap_click(button, at)
	await _case_settle()
	button.pressed.disconnect(observe)
	return accepted == [1]


func _scene_state1638() -> Dictionary:
	var model: Dictionary = _media_board.get("shot")
	var history: Dictionary = _media_board.call("get_edit_history")
	return {"model": model.duplicate(true), "history": history.duplicate(true), "time": _media_board.get("time"),
		"selected": _media_board.get("selected"), "dirty": _media_board.call("is_edit_dirty")}


func _make_address_dirs1638(base: String) -> bool:
	for part: String in ["A", "B", "Other"]:
		var dir := base.path_join(part)
		if DirAccess.make_dir_recursive_absolute(dir) != OK:
			return false
		var file := FileAccess.open(dir.path_join(part + ".txt"), FileAccess.WRITE)
		if file == null:
			return false
		file.store_string(part)
		file.close()
	return true


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 2 or args[0] != "--owned-address1638" or args[1] not in ["stock", "candidate"] \
			or AudioServer.get_driver_name() != "Dummy":
		await _end_address1638(3, {"hold": "owned address-only lane and Dummy are required"})
		return
	var old := args[1] == "stock"
	root.size = Vector2i(1920, 1080)
	root.content_scale_size = root.size
	root.gui_embed_subwindows = true
	var fit: Node = root.get_node_or_null(^"ScreenFit")
	if fit != null and root.size_changed.is_connected(fit.fit):
		root.size_changed.disconnect(fit.fit)
	var base := ProjectSettings.globalize_path("user://media-address-1638-%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()])
	if DirAccess.dir_exists_absolute(base) or not _make_address_dirs1638(base):
		await _end_address1638(3, {"hold": "fresh, owned A/B/Other folders are required"})
		return
	var a := base.path_join("A")
	var b := base.path_join("B")
	var other := base.path_join("Other")
	var missing := base.path_join("A-typo")
	var moved := base.path_join("A-in-test-hold")
	_media_board = Board.new()
	root.add_child(_media_board)
	_media_board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var original := {"duration": 6.0, "layer_order": "free", "tracks": [
		{"id": "keep", "kind": "text", "layer": 1, "start": 0.0, "end": 4.0, "properties": {"text": "以前からある帯"}}]}
	_media_board.call("edit_shot", original)
	_media_board.call("seek", 1.25)
	var layout: Control = _media_board.get("_panel_layout")
	layout.call("_set_open", "media1", true)
	layout.call("_set_open", "media3", true)
	await _case_settle()
	var panels: Dictionary = layout.get("_panels")
	var target: Control = panels.media3
	var peer: Control = panels.media1
	if target.get_window() != root or peer.get_window() != root or not target.is_visible_in_tree():
		await _end_address1638(3, {"hold": "ordinary integrated media pane is not available"})
		return
	peer.call("navigate", other)
	var field := target.get("path") as LineEdit
	field.text_submitted.connect(func(sent: String) -> void: _received_enters.append(sent))
	target.connect(&"folder_changed", func() -> void: _history_navigation_count.append(1))
	if not await _address_enter1638(target, a):
		await _end_address1638(3, {"hold": "real Enter did not reach the first valid address"})
		return
	var file_list := target.get("files") as ItemList
	var peer_list := peer.get("files") as ItemList
	if file_list.item_count != 1 or file_list.get_item_text(0) != "A.txt" or peer_list.item_count != 1 \
			or peer_list.get_item_text(0) != "Other.txt" or _history_navigation_count != [1] or not _show_text1638(target).is_empty():
		await _end_address1638(3, {"hold": "the valid address and independent pane did not settle"})
		return
	file_list.select(0)
	peer_list.select(0)
	var before := _snapshot1638(target)
	var other_before := _snapshot1638(peer)
	var author_before := _scene_state1638()
	# Failure twice checks the panel-local shared Widget is reused and remains non-modal.
	var first_notice: Control
	for attempt in 2:
		if not await _address_enter1638(target, missing) or _snapshot1638(target) != before \
				or _snapshot1638(peer) != other_before or _scene_state1638() != author_before \
				or _history_navigation_count != [1] or not _show_text1638(peer).is_empty():
			await _end_address1638(3, {"hold": "failed Enter must keep current selection, other pane, author, and history"})
			return
		var caption := _show_text1638(target)
		_notice_checks.append(caption)
		if attempt == 0:
			first_notice = _notice1638(target)
		elif _notice1638(target) != first_notice:
			await _end_address1638(3, {"hold": "the notice widget was duplicated by a second failure"})
			return
		if not caption.is_empty():
			var timer := first_notice.get_node_or_null("HistoryTimer") as Timer if first_notice != null else null
			if timer == null or not timer.one_shot or not is_equal_approx(timer.wait_time, 2.5) or timer.time_left <= 0.0:
				await _end_address1638(3, {"hold": "existing one-shot pane-local notice was not used"})
				return
	if not await _address_enter1638(target, b) or file_list.item_count != 1 or file_list.get_item_text(0) != "B.txt" \
			or not _show_text1638(target).is_empty() or _history_navigation_count != [1, 1]:
		await _end_address1638(3, {"hold": "valid corrected Enter must move once and dismiss the notice"})
		return
	var on_b := _snapshot1638(target)
	if DirAccess.rename_absolute(a, moved) != OK:
		await _end_address1638(3, {"hold": "could not arrange the pre-existing history rejection control"})
		return
	var pressed := await _press_back1638(target)
	var back_caption := _show_text1638(target)
	var restored_dir := DirAccess.rename_absolute(moved, a) == OK
	if not restored_dir or not pressed or back_caption != HISTORY_REASON or _snapshot1638(target) != on_b \
			or _history_navigation_count != [1, 1] or (not old and _notice1638(target) != first_notice):
		await _end_address1638(3, {"hold": "pre-existing Back wording/reject or notice reuse changed", "got": back_caption})
		return
	if not await _press_back1638(target) or file_list.get_item_text(0) != "A.txt" or not _show_text1638(target).is_empty() \
			or _history_navigation_count != [1, 1, 1] or _snapshot1638(peer) != other_before or _scene_state1638() != author_before:
		await _end_address1638(3, {"hold": "ordinary Back recovery, other pane, and author must remain unchanged"})
		return
	var summary := {"submitted": _received_enters.size(), "failed_address_notices": _notice_checks,
		"existing_back_notice": back_caption, "regular_movement_and_back_recovery": true,
		"author_model_history_peer_and_time_intact": true, "os_mouse": false}
	if old and _notice_checks == ["", ""]:
		await _end_address1638(1, summary)
	elif not old and _notice_checks == [ADDRESS_REASON, ADDRESS_REASON]:
		await _end_address1638(0, summary)
	else:
		summary["hold"] = "unexpected notice result for declared arm"
		await _end_address1638(3, summary)
