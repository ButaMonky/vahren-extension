# #1188: find and open an exact scene through the normal author UI without editing it.
extends "res://tests/check_battle_cutscene.gd"

var _workshop1188: Control


func _quiet1188() -> void:
	for _frame in range(6):
		await process_frame


# Embedded windows receive native hover from their parent viewport, not from a
# direct child push_input. Only this fixture's root may own the dialog.
func _embedded_finder1188(view: Viewport) -> Window:
	var window := view as Window
	if window == null or window == root or not window.visible or not window.is_embedded():
		return null
	var parent := window.get_parent()
	if parent == null or parent.get_viewport() != root or not root.gui_embed_subwindows \
			or Window.get_focused_window() != window:
		return null
	return window


func _mouse1188(view: Viewport, point: Vector2, button: BaseButton = null) -> bool:
	var at := point
	if view != root:
		var window := _embedded_finder1188(view)
		if window == null or not view.get_visible_rect().has_point(point):
			return false
		# Parent forwarding subtracts position and inverts the child final transform.
		at = Vector2(window.position) + window.get_final_transform() * point
		if not Rect2(Vector2(window.position), Vector2(window.size)).has_point(at) \
				or not root.get_visible_rect().has_point(at):
			return false
	var motion := InputEventMouseMotion.new()
	motion.position = at
	motion.global_position = at
	root.push_input(motion, true)
	if view != root and button != null and (view.gui_get_hovered_control() != button or not button.is_hovered()):
		return false
	for down: bool in [true, false]:
		var event := InputEventMouseButton.new()
		event.position = at
		event.global_position = at
		event.pressed = down
		event.button_index = MOUSE_BUTTON_LEFT
		event.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
		root.push_input(event, true)
	return true

func _press1188(button: BaseButton) -> bool:
	if button == null or not button.is_visible_in_tree() or button.disabled:
		return false
	var view: Viewport = button.get_viewport()
	var at: Vector2 = button.get_global_transform_with_canvas() * (button.size * 0.5)
	if not view.get_visible_rect().has_point(at):
		return false
	var events: Array[bool] = []
	var presses: Array[int] = []
	var record := func(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
			events.append(event.pressed)
	var pressed := func() -> void: presses.append(1)
	button.gui_input.connect(record)
	button.pressed.connect(pressed)
	var sent: bool = _mouse1188(view, at, button)
	await _quiet1188()
	if is_instance_valid(button) and not button.is_queued_for_deletion():
		button.gui_input.disconnect(record)
		button.pressed.disconnect(pressed)
	return sent and events == [true, false] and presses == [1]


func _choose_existing1188(author: Control) -> bool:
	var list: ItemList = author.get("_nodes")
	if list == null or not list.is_visible_in_tree() or list.item_count < 2:
		return false
	var at: Vector2 = list.get_item_rect(1).get_center()
	if list.get_item_at_position(at, true) != 1:
		return false
	var actual: Array[int] = []
	var record := func(index: int) -> void: actual.append(index)
	list.item_selected.connect(record)
	_mouse1188(list.get_viewport(), list.get_global_transform_with_canvas() * at)
	await _quiet1188()
	list.item_selected.disconnect(record)
	return actual == [1] and author.call("_node").id == "editing"


func _row1188(list: ItemList, index: int) -> bool:
	var scroll: VScrollBar = list.get_v_scroll_bar()
	if index < 0 or index >= list.item_count or (scroll != null and not is_zero_approx(scroll.value)):
		return false
	var local: Vector2 = list.get_item_rect(index).get_center()
	var at: Vector2 = list.get_global_transform_with_canvas() * local
	var view: Viewport = list.get_viewport()
	if list.get_item_at_position(local, true) != index or not view.get_visible_rect().has_point(at):
		return false
	var received: Array[bool] = []
	var observe := func(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
			received.append(event.pressed)
	list.gui_input.connect(observe)
	var sent: bool = _mouse1188(view, at)
	await _quiet1188()
	list.gui_input.disconnect(observe)
	return sent and not received.is_empty() and received[0] and list.is_selected(index)


func _key1188(view: Viewport, code: Key, unicode: int = 0) -> void:
	for down: bool in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.unicode = unicode
		event.pressed = down
		view.push_input(event, true)


func _query1188(field: LineEdit, value: String) -> bool:
	if not is_instance_valid(field) or not field.is_visible_in_tree():
		return false
	var view: Viewport = field.get_viewport()
	var at: Vector2 = field.get_global_transform_with_canvas() * (field.size * 0.5)
	if not _mouse1188(view, at) or view.gui_get_focus_owner() != field:
		return false
	field.select_all()
	if value.is_empty():
		_key1188(view, KEY_BACKSPACE)
	else:
		for letter: String in value:
			_key1188(view, KEY_NONE, letter.unicode_at(0))
	await _quiet1188()
	return field.text == value


func _shot1188(id: String, title: String, marker: String) -> Dictionary:
	return {"id": id, "kind": "shot", "title": title, "next": "end_scene",
		"shot": {"duration": 8.0, "layer_order": "free", "tracks": [
			{"id": "author_caption", "kind": "text", "start": 0.0, "end": 8.0, "layer": 1,
				"properties": {"text": marker}}]}}


func _scenario1188() -> Dictionary:
	var data: Dictionary = Loader.load_json("res://data/strategy/city_workshop.json")
	data.intro_events = {}
	var events: Array[Dictionary] = []
	for index in range(32):
		var name := "章%02d" % index
		var nodes: Array[Dictionary] = [_shot1188("start_scene", "導入", "本文%02d" % index)]
		if index == 0:
			nodes.append(_shot1188("editing", "編集中の場面", "残す編集"))
		if index in [6, 26]:
			name = "港の門"
			nodes.append(_shot1188("scene_east", "守衛の窓", "東の本文%d" % index))
			if index == 6:
				nodes.append(_shot1188("scene_north", "守衛の窓", "北の本文"))
		nodes.append({"id": "end_scene", "kind": "end"})
		events.append({"id": "event_%02d" % index, "name": name, "start": "start_scene", "nodes": nodes})
	data.events = events
	return data


func _snapshot1188(author: Control, board: Control) -> Dictionary:
	var owned: Dictionary = author.get("scenario")
	var node: Dictionary = author.call("_node")
	var event: Dictionary = author.call("_event")
	var local: Dictionary = board.call("_current")
	return {"scenario": owned.duplicate(true), "history": board.call("get_edit_history"),
		"dirty": board.call("is_edit_dirty"), "event": event.id, "scene": node.id, "time": board.get("time"),
		"selection": local.get("id", ""), "event_index": author.get("event_index"), "node_index": author.get("node_index")}


func _find_row1188(results: ItemList, event: String, scene: String) -> int:
	for index in results.item_count:
		var tag: Variant = results.get_item_metadata(index)
		if tag is Dictionary and tag.get("event") == event and tag.get("scene") == scene:
			return index
	return -1


func _chosen1188(author: Control, event: String, scene: String, words: String) -> bool:
	var e: Dictionary = author.call("_event")
	var n: Dictionary = author.call("_node")
	var board: Control = author.get("_shot")
	var current: Dictionary = board.get("shot")
	var origin: Dictionary = board.get("_origin")
	var canvas: Control = board.get("_canvas")
	var frame: Dictionary = canvas.get("_pose")
	var authored_sample := false
	for drawn: Dictionary in frame.get("texts", []):
		if drawn.get("id") == "author_caption" and drawn.get("pose", {}).get("text") == words:
			authored_sample = true
			break
	return e.get("id") == event and n.get("id") == scene and origin == {"event": event, "node": scene} \
		and is_same(current, n.get("shot", {})) and current.tracks[0].properties.text == words and authored_sample


func _run() -> void:
	if AudioServer.get_driver_name() != "Dummy":
		await _finish1188(3, {"hold": "isolated no-device author verification required"})
		return
	root.mode = Window.MODE_WINDOWED
	root.gui_embed_subwindows = true
	root.size = Vector2i(1920, 1080)
	root.content_scale_size = root.size
	var fit: Node = root.get_node_or_null(^"ScreenFit")
	if fit != null and root.size_changed.is_connected(fit.fit):
		root.size_changed.disconnect(fit.fit)
	var map := Editor.new()
	_workshop1188 = map
	map.initial_data = _scenario1188()
	root.add_child(map)
	var author: Control = map._open_events("event_00", "start_scene")
	await _quiet1188()
	if author == null or not await _choose_existing1188(author):
		await _finish1188(3, {"hold": "the existing actual author scene list did not open the comparison scene"})
		return
	var board: Control = author.get("_shot")
	board.call("seek", 1.25)
	board.call("add_short_text") # Setup: a real unsaved edit to protect; the search itself is driven by input.
	await _quiet1188()
	var before := _snapshot1188(author, board)
	var owned: Dictionary = author.get("scenario")
	if not bool(before.dirty) or int(before.history.position) != 1 or float(before.time) <= 0.0 \
			or owned.events.size() != 32 or owned.events[6].name != owned.events[26].name:
		await _finish1188(3, {"hold": "ordinary author setup needs 32 events, duplicate names, and an actual dirty/history state"})
		return
	var launch := author.find_child("StoryFindSceneOpen", true, false) as Button
	if launch == null:
		await _finish1188(1, {"only_finder_missing": true, "existing_scene_list_actual": true, "unsaved_state_preserved": true})
		return
	if not await _press1188(launch):
		await _finish1188(3, {"hold": "finder did not open via the actual main author control"})
		return
	var dialog := author.get_node_or_null(^"StoryFindSceneDialog") as ConfirmationDialog
	if dialog == null or not dialog.visible or not dialog.is_embedded() or Window.get_focused_window() != dialog:
		await _finish1188(3, {"hold": "author finder does not own the embedded dialog"})
		return
	var field := dialog.find_child("StoryFindSceneQuery", true, false) as LineEdit
	var results := dialog.find_child("StoryFindSceneResults", true, false) as ItemList
	var hint := dialog.find_child("StoryFindSceneHint", true, false) as Label
	if field == null or results == null or hint == null or results.item_count != 68 \
			or not await _query1188(field, "の門") or results.item_count != 7 \
			or _snapshot1188(author, board) != before:
		await _finish1188(3, {"hold": "live substring filters or protected author state"})
		return
	var a := _find_row1188(results, "event_06", "scene_east")
	var b := _find_row1188(results, "event_06", "scene_north")
	var c := _find_row1188(results, "event_26", "scene_east")
	if a < 0 or b < 0 or c < 0 or results.get_item_text(a) == results.get_item_text(b) \
			or results.get_item_text(a) == results.get_item_text(c) or not results.get_item_text(c).contains("event_26") \
			or not results.get_item_text(c).contains("scene_east"):
		await _finish1188(3, {"hold": "both containing event and local scene IDs must distinguish identical names"})
		return
	if not await _query1188(field, "nothing_matches_1188") or results.item_count != 0 \
			or not dialog.get_ok_button().disabled or not hint.text.contains("該当") or _snapshot1188(author, board) != before:
		await _finish1188(3, {"hold": "no-match state must neither allow confirmation nor eat an edit"})
		return
	_key1188(root, KEY_ENTER)
	await _quiet1188()
	if not is_instance_valid(dialog) or not dialog.visible or results.item_count != 0 \
			or _snapshot1188(author, board) != before:
		await _finish1188(3, {"hold": "Enter with no matches must leave the same finder and author edit open"})
		return
	var clear_signals: Array[String] = []
	var record_clear := func(value: String) -> void: clear_signals.append(value)
	field.text_changed.connect(record_clear)
	var clear_arrived: bool = await _query1188(field, "")
	field.text_changed.disconnect(record_clear)
	var after_clear: Dictionary = _snapshot1188(author, board)
	if not clear_arrived or results.item_count != 68 or after_clear != before:
		await _finish1188(3, {"hold": "clear and cancel must return to the same author state",
			"first": "clear", "clear_arrived": clear_arrived, "characters_remaining": field.text.length(),
			"clear_signal_lengths": clear_signals.map(func(value: String) -> int: return value.length()),
			"rows": results.item_count, "ok_disabled": dialog.get_ok_button().disabled,
			"field_focus": dialog.gui_get_focus_owner() == field, "field_editing": field.is_editing(),
			"same_author": after_clear == before})
		return
	var cancel_button: Button = dialog.get_cancel_button()
	var cancel_mouse: Array[bool] = []
	var cancel_pressed: Array[int] = []
	var cancel_signals: Array[bool] = []
	var cancel_layout := {"visible": false, "disabled": true, "point_inside_viewport": false}
	if is_instance_valid(cancel_button):
		var cancel_viewport: Viewport = cancel_button.get_viewport()
		var cancel_center: Vector2 = cancel_button.get_global_transform_with_canvas() * (cancel_button.size * 0.5)
		cancel_layout = {"visible": cancel_button.is_visible_in_tree(), "disabled": cancel_button.disabled,
			"point_inside_viewport": cancel_viewport.get_visible_rect().has_point(cancel_center),
			"viewport_is_finder": cancel_viewport == dialog}
		cancel_button.gui_input.connect(func(event: InputEvent) -> void:
			if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
				cancel_mouse.append(event.pressed))
		cancel_button.pressed.connect(func() -> void: cancel_pressed.append(1))
	dialog.canceled.connect(func() -> void: cancel_signals.append(dialog.is_queued_for_deletion()))
	var cancel_arrived: bool = await _press1188(cancel_button)
	var dialog_retired: bool = not is_instance_valid(dialog)
	var after_cancel: Dictionary = _snapshot1188(author, board) if dialog_retired and cancel_arrived else {}
	if not cancel_arrived or cancel_signals != [true] or not dialog_retired or after_cancel != before:
		await _finish1188(3, {"hold": "clear and cancel must return to the same author state",
			"first": "cancel", "layout": cancel_layout, "mouse": cancel_mouse, "pressed": cancel_pressed,
			"canceled_queue_flags": cancel_signals, "press_helper_passed": cancel_arrived, "dialog_retired": dialog_retired,
			"same_author": after_cancel == before})
		return
	if not await _press1188(launch):
		await _finish1188(3, {"hold": "ordinary finder reopen for Escape"})
		return
	dialog = author.get_node_or_null(^"StoryFindSceneDialog") as ConfirmationDialog
	if dialog == null or not dialog.visible or not dialog.is_embedded() or Window.get_focused_window() != dialog:
		await _finish1188(3, {"hold": "Escape requires an owned and focused finder"})
		return
	var cancellations: Array[int] = []
	dialog.canceled.connect(func() -> void: cancellations.append(1))
	_key1188(root, KEY_ESCAPE)
	await _quiet1188()
	if cancellations != [1] or is_instance_valid(dialog) or _snapshot1188(author, board) != before:
		await _finish1188(3, {"hold": "ordinary Escape must cancel once and retire only the finder"})
		return
	if not await _press1188(launch):
		await _finish1188(3, {"hold": "ordinary finder reopen"})
		return
	dialog = author.get_node_or_null(^"StoryFindSceneDialog") as ConfirmationDialog
	if dialog == null or not dialog.is_embedded():
		await _finish1188(3, {"hold": "second finder needs an owned embedded dialog"})
		return
	field = dialog.find_child("StoryFindSceneQuery", true, false) as LineEdit
	results = dialog.find_child("StoryFindSceneResults", true, false) as ItemList
	if field == null or results == null or not await _query1188(field, "NE_NORTH") \
			or results.item_count != 1 or _find_row1188(results, "event_06", "scene_north") != 0 \
			or dialog.gui_get_focus_owner() != field or _snapshot1188(author, board) != before:
		await _finish1188(3, {"hold": "partial ID keyboard path did not select the unique target without moving before Enter"})
		return
	_key1188(dialog, KEY_ENTER)
	await _quiet1188()
	if is_instance_valid(dialog) or not _chosen1188(author, "event_06", "scene_north", "北の本文") \
			or owned.events[0] != before.scenario.events[0]:
		await _finish1188(3, {"hold": "Enter must open precisely the local ID without changing the old scene"})
		return
	if not await _press1188(launch):
		await _finish1188(3, {"hold": "ordinary finder reopen for mouse target"})
		return
	dialog = author.get_node_or_null(^"StoryFindSceneDialog") as ConfirmationDialog
	if dialog == null or not dialog.is_embedded():
		await _finish1188(3, {"hold": "third finder must be this author's embedded dialog"})
		return
	field = dialog.find_child("StoryFindSceneQuery", true, false) as LineEdit
	results = dialog.find_child("StoryFindSceneResults", true, false) as ItemList
	if field == null or results == null or not await _query1188(field, "守衛の窓"):
		await _finish1188(3, {"hold": "real mouse leg search entry"})
		return
	var index := _find_row1188(results, "event_26", "scene_east")
	if not await _row1188(results, index) or not _chosen1188(author, "event_06", "scene_north", "北の本文"):
		await _finish1188(3, {"hold": "single mouse click selects the displayed result without opening it"})
		return
	# Deliberately reorder the synthetic project after the result was listed.
	# No product path changes the ordering by this operation.
	var moved: Dictionary = owned.events[26]
	owned.events[26] = owned.events[25]
	owned.events[25] = moved
	var moved_scene: Dictionary = moved.nodes[1]
	moved.nodes[1] = moved.nodes[0]
	moved.nodes[0] = moved_scene
	if not await _press1188(dialog.get_ok_button()) or is_instance_valid(dialog) \
			or not _chosen1188(author, "event_26", "scene_east", "東の本文26") or owned.events[0] != before.scenario.events[0]:
		await _finish1188(3, {"hold": "mouse confirmation must resolve fresh event and scene IDs, not stale row numbers"})
		return
	await _finish1188(0, {"existing_scene_list_actual": true, "events": 32, "partial_names_and_ids": true,
		"local_and_parent_id_labels": true, "no_match_and_clear": true, "cancel_preserves_edit": true, "actual_author_preview_sample": true,
		"keyboard_existing_selection": true, "mouse_open_after_order_change": true, "scenario_saved": false,
		"no_match_enter_keeps_dialog": true, "escape_cancels_and_retires": true,
		"embedded_finder_buttons_via_root": true,
		"physical_pixels": false, "windows_ime": false})


func _finish1188(code: int, result: Dictionary) -> void:
	var instance := _workshop1188.get_instance_id() if is_instance_valid(_workshop1188) else 0
	if is_instance_valid(_workshop1188):
		_workshop1188.free()
	await process_frame
	result["retired"] = instance == 0 or not is_instance_id_valid(instance)
	var accepted: bool = bool(result.retired) and code in [0, 1]
	print(("FINDER1188_RESULT " if accepted else "FINDER1188_HOLD ") + JSON.stringify(result))
	quit(code if accepted else 3)
