# #1217: copy one shot to another existing event without changing its routing or shared child.
extends "res://tests/editor_event_duplicate.gd"

var _copy_map: Control
const COPY_BODY := "X"
const ORIGINAL_BODY := "Original caption"


func _quiet1217() -> void:
	for _frame in range(6):
		await process_frame


func _embedded_finder1217(view: Viewport) -> Window:
	var window := view as Window
	if window == null or window == root or not window.visible or not window.is_embedded():
		return null
	var parent := window.get_parent()
	if parent == null or parent.get_viewport() != root or not root.gui_embed_subwindows \
			or Window.get_focused_window() != window:
		return null
	return window


func _mouse1217(view: Viewport, point: Vector2, button: BaseButton = null) -> bool:
	var at := point
	if view != root:
		var window := _embedded_finder1217(view)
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


func _press1217(button: BaseButton) -> bool:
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
	var sent: bool = _mouse1217(view, at, button)
	await _quiet1217()
	if is_instance_valid(button) and not button.is_queued_for_deletion():
		button.gui_input.disconnect(record)
		button.pressed.disconnect(pressed)
	return sent and events == [true, false] and presses == [1]


func _row1217(list: ItemList, index: int) -> bool:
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
	var sent: bool = _mouse1217(view, at)
	await _quiet1217()
	list.gui_input.disconnect(observe)
	return sent and not received.is_empty() and received[0] and list.is_selected(index)


func _key1217(view: Viewport, code: Key, unicode: int = 0) -> void:
	for down: bool in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.unicode = unicode
		event.pressed = down
		view.push_input(event, true)


func _copy_snapshot1217(author: Control, document: Dictionary) -> Dictionary:
	return {"doc": document.duplicate(true), "event": author.call("_event").get("id"),
		"node": author.call("_node").get("id"), "dirty": author.get("edit_state").is_dirty()}


func _prepare_copy_seed1217() -> Dictionary:
	var data := _scenario(ART)
	var a: Dictionary = data.events[0]
	var b: Dictionary = data.events[1]
	a.name = "同じイベント名"
	b.name = a.name
	a.nodes[0].shot.tracks.append({"id": "own_caption", "kind": "text", "layer": 3,
		"start": 0.0, "end": 1.5, "properties": {"text": ORIGINAL_BODY}})
	# A and B both have local_clip, but only A is the source of the explicit child reference.
	b.nodes.append({"id": "local_clip", "title": "同じ局所IDの別素材", "kind": "shot", "next": "done",
		"shot": {"duration": 1.0, "layer_order": "free",
			"tracks": [{"id": "a_different_child", "kind": "text", "layer": 1, "start": 0.0, "end": 1.0,
				"properties": {"text": "先側で同IDの別の本文"}}]}})
	return data


func _copy_preview_caption1217(board: Control, expected: String) -> bool:
	var canvas: CanvasItem = board.get("_canvas")
	var pose: Dictionary = canvas.get("_pose")
	for frame: Dictionary in pose.get("texts", []):
		if frame.get("id") == "own_caption" and frame.get("pose", {}).get("text") == expected:
			return true
	return false


func _edit_copy_caption1217(author: Control) -> bool:
	var board: Control = author.get("_shot")
	var shots: Dictionary = board.get("shot")
	var index := -1
	for i in shots.tracks.size():
		if shots.tracks[i].get("id") == "own_caption":
			index = i
			break
	if index < 0:
		return false
	# Select the current real band and open the pre-existing Text panel; the text itself is edited by real root key input.
	board.call("select_track", index)
	board.get("_panel_layout").call("_set_open", "text", true)
	await _quiet1217()
	var field: TextEdit = board.get("_text_panel").get("text_box")
	if field == null or not field.is_visible_in_tree() or not field.editable or field.get_viewport() != root \
			or field.text != ORIGINAL_BODY:
		return false
	var point := field.get_global_transform_with_canvas() * (field.size * 0.5)
	if not root.get_visible_rect().has_point(point) or not _mouse1217(root, point):
		return false
	await process_frame
	if root.gui_get_focus_owner() != field:
		return false
	# Prepare a replacement selection; the change itself is one real key on the focused TextEdit.
	field.select_all()
	_key1217(root, KEY_X, 88)
	await _quiet1217()
	return field.text == COPY_BODY and shots.tracks[index].properties.text == COPY_BODY \
		and _copy_preview_caption1217(board, COPY_BODY)


func _copy_finish1217(code: int, row: Dictionary) -> void:
	if is_instance_valid(_copy_map):
		_copy_map.free()
	await process_frame
	print(("COPY1217_RESULT " if code == 0 else ("COPY1217_EXPECTED_RED " if code == 1 else "COPY1217_HOLD ")) + JSON.stringify(row))
	quit(code)


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 2 or args[0] != "--owned-copy-scene-1217" or args[1] not in ["stock", "candidate"] \
			or AudioServer.get_driver_name() != "Dummy":
		await _copy_finish1217(3, {"hold": "private author lane with Dummy required"})
		return
	var old := args[1] == "stock"
	root.size = Vector2i(1920, 1080)
	root.content_scale_size = root.size
	root.gui_embed_subwindows = true
	var fit := root.get_node_or_null(^"ScreenFit")
	if fit != null and root.size_changed.is_connected(fit.fit):
		root.size_changed.disconnect(fit.fit)
	_copy_map = Editor.new()
	_copy_map.set("initial_data", _prepare_copy_seed1217())
	root.add_child(_copy_map)
	await _quiet1217()
	_copy_map.call("_open_events")
	var author := _copy_map.get_child(_copy_map.get_child_count() - 1) as Control
	await _quiet1217()
	if author == null or author.get_viewport() != root or author.call("_event").get("id") != "lantern_story" \
			or author.call("_node").get("id") != "opening" \
			or not _copy_preview_caption1217(author.get("_shot"), ORIGINAL_BODY):
		await _copy_finish1217(3, {"hold": "ordinary source author scene and caption did not become ready"})
		return
	var document: Dictionary = _copy_map.get("doc").data
	var stable := _copy_snapshot1217(author, document)
	var old_button := author.find_child("StoryDuplicateScene", true, false) as Button
	var button := author.find_child("StoryCopySceneToEvent", true, false) as Button
	if old_button == null or not old_button.is_visible_in_tree() or old_button.disabled:
		await _copy_finish1217(3, {"hold": "existing same-event duplication was not available"})
		return
	if old and button == null:
		await _copy_finish1217(1, {"source_author_preview": true, "cross_event_button_absent": true})
		return
	if button == null or old or not await _press1217(button):
		await _copy_finish1217(3, {"hold": "new ordinary scene copy button did not receive input"})
		return
	var edits: Array[int] = []
	author.connect(&"edited", func() -> void: edits.append(1))
	var confirm := author.get_node_or_null(^"StoryCopySceneDialog") as ConfirmationDialog
	if confirm == null or _embedded_finder1217(confirm) != confirm:
		await _copy_finish1217(3, {"hold": "actual owned chooser was not visible"})
		return
	var first_id := confirm.get_instance_id()
	if not await _press1217(confirm.get_cancel_button()) or is_instance_id_valid(first_id) \
			or _copy_snapshot1217(author, document) != stable or not edits.is_empty():
		await _copy_finish1217(3, {"hold": "ordinary Cancel changed source scene, editor state or project"})
		return
	if not await _press1217(button):
		await _copy_finish1217(3, {"hold": "could not reopen normally after Cancel"})
		return
	confirm = author.get_node_or_null(^"StoryCopySceneDialog") as ConfirmationDialog
	var choices := confirm.find_child("StoryCopySceneTargets", true, false) as ItemList if confirm != null else null
	if choices == null or choices.item_count != 1 or String(choices.get_item_metadata(0)) != "outside" \
			or "outside" not in choices.get_item_text(0) or "同じイベント名" not in choices.get_item_text(0) \
			or not confirm.get_ok_button().disabled or not await _row1217(choices, 0) \
			or _copy_snapshot1217(author, document) != stable:
		await _copy_finish1217(3, {"hold": "same-ID-visible destination choice should not write before confirmation"})
		return
	var final_id := confirm.get_instance_id()
	if not await _press1217(confirm.get_ok_button()) or is_instance_id_valid(final_id) or edits != [1]:
		await _copy_finish1217(3, {"hold": "ordinary chooser accept and single author change"})
		return
	var a: Dictionary = document.events[0]
	var b: Dictionary = document.events[1]
	var previous_b: Dictionary = stable.doc.events[1]
	var copy: Dictionary = author.call("_node")
	var rows: Array = b.nodes
	var before_rows: Array = previous_b.nodes
	var expected_doc: Dictionary = stable.doc.duplicate(true)
	expected_doc.events[1].nodes.append(copy.duplicate(true))
	if a != stable.doc.events[0] or document != expected_doc \
			or author.call("_event").get("id") != "outside" or rows.size() != before_rows.size() + 1 \
			or copy.get("shot") != stable.doc.events[0].nodes[0].shot \
			or rows.back() != copy or copy.get("next") != "" \
			or copy.get("kind") != "shot" or copy.get("id") == a.nodes[0].id \
			or before_rows.any(func(previous: Dictionary) -> bool: return previous.id == copy.id):
		await _copy_finish1217(3, {"hold": "copy is not a fresh unattached scene with protected start and branches"})
		return
	var refs: Array = copy.shot.tracks.filter(func(track: Dictionary) -> bool: return track.get("id") == "near")
	var resolved := Compositions.resolve(copy.shot, document, {"event": b.id, "node": copy.id})
	var resolved_near: Array = resolved.get("shot", {}).get("tracks", []).filter(
		func(track: Dictionary) -> bool: return track.get("id") == "near")
	if refs.size() != 1 or refs[0].get("shot_ref") != {"event": "lantern_story", "node": "local_clip"} \
			or not resolved.problem.is_empty() or resolved_near.size() != 1 \
			or resolved_near[0].shot.tracks[1].properties.text != "元の灯り":
		await _copy_finish1217(3, {"hold": "explicit same-ID child must resolve to A, never B's other scene"})
		return
	var settings := author.find_child("StoryEventSettingsToggle", true, false) as Button
	if settings == null or not settings.is_visible_in_tree():
		await _copy_finish1217(3, {"hold": "ordinary event-settings toggle was absent"})
		return
	var previous_settings := settings.button_pressed
	if not previous_settings and (not await _press1217(settings) or not settings.button_pressed):
		await _copy_finish1217(3, {"hold": "ordinary event-settings click did not open the route description"})
		return
	var notice := author.find_child("EventSceneRoute", true, false) as Label
	if notice == null or not notice.is_visible_in_tree() or not notice.text.begins_with("⚠ ") \
			or not Compositions.referrer(document, b.id, copy.id).is_empty():
		await _copy_finish1217(3, {"hold": "ordinary event settings did not show the wholly unattached notice"})
		return
	if not previous_settings and (not await _press1217(settings) or settings.button_pressed):
		await _copy_finish1217(3, {"hold": "ordinary event-settings click did not restore the previous layout"})
		return
	if not await _edit_copy_caption1217(author):
		await _copy_finish1217(3, {"hold": "ordinary author text widget/preview did not update"})
		return
	var expected_tracks: Array = expected_doc.events[1].nodes.back().shot.tracks
	for track: Dictionary in expected_tracks:
		if track.id == "own_caption":
			track.properties.text = COPY_BODY
	if document != expected_doc or author.call("_node") != expected_doc.events[1].nodes.back():
		await _copy_finish1217(3, {"hold": "a real cue edit must change only the copied caption"})
		return
	await _copy_finish1217(0, {"cross_event_copy_by_stable_id": true, "normal_author_cancel_and_accept": true,
		"single_new_unattached_scene": true, "same_id_child_remains_from_source": true,
		"independent_caption_and_author_preview": true, "source_and_routes_unchanged": true, "saved": false})
