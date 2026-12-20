# #1225: the ordinary author can paste only the window's look into another shot.
extends "res://tests/check_battle_cutscene.gd"

const Cuts1225 := preload("res://scripts/strategy/cutscene_sample.gd")
const COPY1225 := &"StoryWindowStyleCopy"
const PASTE1225 := &"StoryWindowStylePaste"
const STYLE1225 := ["x", "y", "width", "height", "radius", "opacity", "color", "border_color", "image", "slice"]
var _map1225: Control


func _settle1225() -> void:
	for _frame in range(6):
		await process_frame


func _mouse1225(point: Vector2) -> void:
	var motion := InputEventMouseMotion.new()
	motion.position = point
	motion.global_position = point
	root.push_input(motion, true)
	for down: bool in [true, false]:
		var mouse := InputEventMouseButton.new()
		mouse.position = point
		mouse.global_position = point
		mouse.button_index = MOUSE_BUTTON_LEFT
		mouse.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
		mouse.pressed = down
		root.push_input(mouse, true)


func _read_click1225(button: BaseButton, scroller: ScrollContainer = null) -> bool:
	if button == null or not button.is_visible_in_tree() or button.disabled or button.get_viewport() != root:
		return false
	if scroller != null:
		scroller.ensure_control_visible(button)
		await _settle1225()
	var area: Rect2 = button.get_global_transform_with_canvas() * Rect2(Vector2.ZERO, button.size)
	area = area.intersection(root.get_visible_rect())
	if scroller != null:
		area = area.intersection(scroller.get_global_transform_with_canvas() * Rect2(Vector2.ZERO, scroller.size))
	if not area.has_area():
		return false
	var input: Array[bool] = []
	var presses: Array[int] = []
	var see := func(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
			input.append(event.pressed)
	var pressed := func() -> void: presses.append(1)
	button.gui_input.connect(see)
	button.pressed.connect(pressed)
	_mouse1225(area.get_center())
	await _settle1225()
	if is_instance_valid(button) and not button.is_queued_for_deletion():
		button.gui_input.disconnect(see)
		button.pressed.disconnect(pressed)
	return input == [true, false] and presses == [1]


func _pick_scene1225(author: Control, index: int, expected: String) -> bool:
	var list: ItemList = author.get("_nodes")
	if list == null or not list.is_visible_in_tree() or index < 0 or index >= list.item_count:
		return false
	# All three rows fit; get_item_rect is not scroll-adjusted.
	var scroll: VScrollBar = list.get_v_scroll_bar()
	if scroll != null and not is_zero_approx(scroll.value):
		return false
	var local: Vector2 = list.get_item_rect(index).get_center()
	if list.get_item_at_position(local, true) != index:
		return false
	var point: Vector2 = list.get_global_transform_with_canvas() * local
	if not root.get_visible_rect().has_point(point):
		return false
	var routed: Array[int] = []
	var observe := func(chosen: int) -> void: routed.append(chosen)
	list.item_selected.connect(observe)
	_mouse1225(point)
	await _settle1225()
	list.item_selected.disconnect(observe)
	var opened: Dictionary = author.call("_node")
	return routed == [index] and list.is_selected(index) and opened.get("id") == expected


func _click_band1225(board: Control) -> bool:
	var timeline: Control = board.get("_timeline")
	if timeline == null or not timeline.is_visible_in_tree() or timeline.get_viewport() != root:
		return false
	var row: int = timeline.call("layer_slot", 1)
	if row < 0:
		return false
	var timeline_script: Script = timeline.get_script()
	var header: float = timeline_script.get_script_constant_map()["HEADER"]
	var row_height: float = timeline.get("row_height")
	var middle := Vector2(float(timeline.call("pixel", 2.0)), header + (float(row) + 0.5) * row_height)
	var click := timeline.get_global_transform_with_canvas() * middle
	var area: Rect2 = timeline.get_global_transform_with_canvas() * Rect2(Vector2.ZERO, timeline.size)
	if not area.has_point(click) or not root.get_visible_rect().has_point(click):
		return false
	var input: Array[bool] = []
	var see := func(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
			input.append(event.pressed)
	timeline.gui_input.connect(see)
	_mouse1225(click)
	await _settle1225()
	timeline.gui_input.disconnect(see)
	return input == [true, false]


func _ctrl1225(key: Key) -> void:
	for down: bool in [true, false]:
		var event := InputEventKey.new()
		event.keycode = key
		event.physical_keycode = key
		event.ctrl_pressed = true
		event.pressed = down
		root.push_input(event, true)
	await _settle1225()


func _window1225(id: String, values: Dictionary, last: float, layer: int = 1) -> Dictionary:
	return {"id": id, "kind": "message_window", "start": 0.0, "end": last, "layer": layer, "properties": values}


func _line1225(id: String, voice: String, last: float, who: String, words: String, speed: float) -> Dictionary:
	return {"id": id, "kind": "text", "start": 0.0, "end": last, "layer": 3,
		"speaker": who, "voice": voice, "properties": {"text": words + "<p>", "align": "left", "reveal_speed": speed}}


func _by_id1225(shot: Dictionary, id: String) -> Dictionary:
	for track: Dictionary in shot.tracks:
		if track.get("id") == id:
			return track
	return {}


func _view1225(board: Control, window_id: String) -> Dictionary:
	var canvas: Control = board.get("_canvas")
	var pose: Dictionary = canvas.get("_pose")
	for observed: Dictionary in pose.get("message_windows", []):
		if observed.get("id") == window_id:
			return observed.get("pose", {}).duplicate(true)
	return {}


func _voice1225(board: Control) -> Dictionary:
	var canvas: Control = board.get("_canvas")
	var pose: Dictionary = canvas.get("_pose")
	for sampled: Dictionary in pose.get("audio", []):
		if sampled.get("id") == "line_b" and sampled.get("message_voice", false):
			return sampled.duplicate(true)
	return {}


func _target1225(board: Control, id: String) -> bool:
	var target: Dictionary = board.call("_current")
	if target.get("id") == id and target.get("kind") == "message_window":
		var inspector: Control = board.get("_inspector")
		var groups: Dictionary = inspector.get("groups")
		var scroller: ScrollContainer = inspector.get("contents")
		var fields: Control = board.get("_fields")
		var color := fields.find_child("WindowColor", true, false) as Control
		if color != null and not color.is_visible_in_tree() and groups.has("object"):
			if not await _read_click1225(groups.object.button as BaseButton, scroller):
				return false
		return color != null and color.is_visible_in_tree()
	return false


func _history1225(board: Control) -> int:
	var entry: Dictionary = board.call("get_edit_history")
	return int(entry.get("position", -1))


func _run() -> void:
	if AudioServer.get_driver_name() != "Dummy":
		await _finish1225(3, {"hold": "isolated Dummy audio is required"})
		return
	root.mode = Window.MODE_WINDOWED
	root.gui_embed_subwindows = true
	root.size = Vector2i(1920, 1080)
	root.content_scale_size = root.size
	var fit: Node = root.get_node_or_null(^"ScreenFit")
	if fit != null and root.size_changed.is_connected(fit.fit):
		root.size_changed.disconnect(fit.fit)
	var folder := ProjectSettings.globalize_path("user://dot1-window-style-%d" % Time.get_ticks_usec())
	if DirAccess.make_dir_recursive_absolute(folder) != OK:
		await _finish1225(3, {"hold": "private synthetic assets folder"})
		return
	var skin := folder.path_join("window.png")
	var voice := folder.path_join("voice.wav")
	var png := Image.create_empty(28, 28, false, Image.FORMAT_RGBA8)
	png.fill(Color.CORNFLOWER_BLUE)
	var wav := AudioStreamWAV.new()
	wav.mix_rate = 8000
	wav.format = AudioStreamWAV.FORMAT_8_BITS
	var pcm := PackedByteArray()
	pcm.resize(4000)
	pcm.fill(128)
	wav.data = pcm
	if png.save_png(skin) != OK or wav.save_to_wav(voice) != OK:
		await _finish1225(3, {"hold": "synthetic image or WAV setup"})
		return
	var source_style := {"x": 222.0, "y": 690.0, "width": 1470.0, "height": 290.0, "radius": 18.0,
		"opacity": 0.8, "color": "#2c4164d0", "border_color": "#e8c842ff", "image": skin, "slice": 7.0}
	var target_style := {"x": 190.0, "width": 1250.0, "color": "#221155ff", "slice": 4.0}
	var src_shot := {"duration": 4.0, "layer_order": "free", "tracks": [
		_window1225("window_a", source_style, 4.0), _line1225("line_a", "", 4.0, "門番", "こちらがA。", 12.0)]}
	var dst_shot := {"duration": 8.0, "layer_order": "free", "tracks": [
		_window1225("window_b", target_style, 7.0), _window1225("neighbor_window", {"y": 45.0, "height": 68.0}, 2.0, 2),
		_line1225("line_b", voice, 7.0, "渡し守", "別の声と待ち。", 17.0)]}
	var scenario: Dictionary = Loader.load_json("res://data/strategy/city_workshop.json")
	scenario.intro_events = {}
	scenario.events = [{"id": "style_history", "name": "水門の二場面", "start": "window_source", "nodes": [
		{"id": "window_source", "kind": "shot", "title": "窓A", "next": "window_target", "shot": src_shot},
		{"id": "window_target", "kind": "shot", "title": "窓B", "next": "done", "shot": dst_shot},
		{"id": "done", "kind": "end"}]}]
	if not Cuts1225.validate(src_shot).is_empty() or not Cuts1225.validate(dst_shot).is_empty():
		await _finish1225(3, {"hold": "two valid independent shot dictionaries"})
		return
	var workshop := Editor.new()
	_map1225 = workshop
	workshop.initial_data = scenario
	root.add_child(workshop)
	var author: Control = workshop._open_events("style_history", "window_source")
	await _settle1225()
	if author == null:
		await _finish1225(3, {"hold": "the ordinary author workspace did not open"})
		return
	var board: Control = author.get("_shot")
	var owned: Dictionary = author.get("scenario")
	var nodes: Array = owned.events[0].nodes
	if not await _target1225(board, "window_a") or _view1225(board, "window_a").is_empty():
		await _finish1225(3, {"hold": "the first actual author window and settings did not show"})
		return
	var inspector: Control = board.get("_inspector")
	var scroller: ScrollContainer = inspector.get("contents")
	var first_fields: Control = board.get("_fields")
	var copy := first_fields.find_child(String(COPY1225), true, false) as Button
	var has_copy: bool = copy != null
	var a_before: Dictionary = nodes[0].shot.duplicate(true)
	var a_history: int = _history1225(board)
	if copy != null and not await _read_click1225(copy, scroller):
		await _finish1225(3, {"hold": "the apparent Copy button did not receive ordinary input"})
		return
	if nodes[0].shot != a_before or _history1225(board) != a_history:
		await _finish1225(3, {"hold": "copy modified source or recorded history"})
		return
	if not await _pick_scene1225(author, 1, "window_target") or author.get("_shot") != board \
			or not is_same(board.get("shot"), nodes[1].shot) or not is_same(board.get("_project"), owned) \
			or not await _target1225(board, "window_b"):
		await _finish1225(3, {"hold": "true scene-list input did not enter the right same-project window"})
		return
	var fields: Control = board.get("_fields")
	var paste := fields.find_child(String(PASTE1225), true, false) as Button
	var before: Dictionary = nodes[1].shot.duplicate(true)
	var window_before: Dictionary = _view1225(board, "window_b")
	var history_before: int = _history1225(board)
	var line_before: Dictionary = _by_id1225(before, "line_b")
	var waits: Array = Cuts1225.Message.text_stops(line_before)
	var sampled_voice: Dictionary = _voice1225(board)
	var clean_voice: String = FileAccess.get_sha256(voice)
	var clean_skin: String = FileAccess.get_sha256(skin)
	if window_before.is_empty() or waits.size() != 1 or line_before.get("voice") != voice \
			or sampled_voice.get("source") != voice or clean_voice.is_empty() or clean_skin.is_empty():
		await _finish1225(3, {"hold": "ordinary unchanged window, one sound and one authored wait are required"})
		return
	if not has_copy and paste == null:
		await _finish1225(1, {"missing_copy_and_paste": true, "actual_scene_input": true, "preserved_window_and_dialogue": true})
		return
	if not has_copy or paste == null or not await _read_click1225(paste, scroller):
		await _finish1225(3, {"hold": "paste could not be invoked by the normal author button"})
		return
	var expected: Dictionary = before.duplicate(true)
	var expected_window: Dictionary = _by_id1225(expected, "window_b")
	expected_window.properties.merge(source_style, true)
	var actual: Dictionary = _view1225(board, "window_b")
	for prop: String in STYLE1225:
		var value: Variant = actual.get(prop)
		if prop in ["color", "border_color"] and value is Color:
			value = "#" + value.to_html()
		if value != source_style[prop]:
			await _finish1225(3, {"hold": "live author window appearance mismatch", "field": prop, "actual": value})
			return
	var live_line: Dictionary = _by_id1225(nodes[1].shot, "line_b")
	if nodes[1].shot != expected or nodes[0].shot != a_before or live_line != line_before \
			or Cuts1225.Message.text_stops(live_line) != waits or _voice1225(board) != sampled_voice \
			or _history1225(board) != history_before + 1 \
			or clean_voice != FileAccess.get_sha256(voice) or clean_skin != FileAccess.get_sha256(skin) \
			or not await _target1225(board, "window_b"):
		await _finish1225(3, {"hold": "window-only edit, one Undo step and preservation"})
		return
	var no_op := fields.find_child(String(PASTE1225), true, false) as Button
	if no_op == null or (not no_op.disabled and not await _read_click1225(no_op, scroller)) \
			or _history1225(board) != history_before + 1 or nodes[1].shot != expected:
		await _finish1225(3, {"hold": "identical effective style created a new edit"})
		return
	if not await _click_band1225(board) or root.gui_get_focus_owner() != board.get("_timeline") \
			or _history1225(board) != history_before + 1 or nodes[1].shot != expected:
		await _finish1225(3, {"hold": "normal timeline focus before Undo could not be established"})
		return
	await _ctrl1225(KEY_Z)
	if nodes[1].shot != before or _history1225(board) != history_before or _view1225(board, "window_b") != window_before:
		await _finish1225(3, {"hold": "ordinary Ctrl+Z did not undo just the paste"})
		return
	await _ctrl1225(KEY_Y)
	if nodes[1].shot != expected or _history1225(board) != history_before + 1 or _view1225(board, "window_b") != actual:
		await _finish1225(3, {"hold": "ordinary Ctrl+Y did not bring the single edit back"})
		return
	var layer: Control = board.get("_layer_panel")
	layer.call("show_layer", 1)
	await _settle1225()
	var lock: Button = layer.get("_lock")
	if not await _read_click1225(lock) or not _by_id1225(nodes[1].shot, "window_b").get("locked", false):
		await _finish1225(3, {"hold": "the existing lock button did not lock the actual window"})
		return
	var locked_scene: Dictionary = nodes[1].shot.duplicate(true)
	var locked_history: int = _history1225(board)
	if not await _click_band1225(board):
		await _finish1225(3, {"hold": "ordinary locked-band input did not reach the timeline"})
		return
	var locked_paste := fields.find_child(String(PASTE1225), true, false) as Button
	if (locked_paste != null and locked_paste.is_visible_in_tree() and not locked_paste.disabled) \
			or not board.call("_current").is_empty() or _history1225(board) != locked_history or nodes[1].shot != locked_scene:
		await _finish1225(3, {"hold": "the locked target left a usable paste or modified state"})
		return
	await _finish1225(0, {"actual_scene_input": true, "copy_source_unchanged": true, "target_window_only": true,
		"actual_preview_style": true, "ordinary_undo_redo": true, "same_style_no_op": true, "locked_unavailable": true,
		"dialogue_voice_and_wait_preserved": true, "scenario_saved": false, "physical_pixels": false, "physical_audio": false})


func _finish1225(code: int, result: Dictionary) -> void:
	var instance: int = _map1225.get_instance_id() if is_instance_valid(_map1225) else 0
	if is_instance_valid(_map1225):
		_map1225.free()
	await process_frame
	result["retired"] = instance == 0 or not is_instance_id_valid(instance)
	var accepted: bool = bool(result.retired) and code in [0, 1]
	print(("WINDOW1225_RESULT " if accepted else "WINDOW1225_HOLD ") + JSON.stringify(result))
	quit(code if accepted else 3)
