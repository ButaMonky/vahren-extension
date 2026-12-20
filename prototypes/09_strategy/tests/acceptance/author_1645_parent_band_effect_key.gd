extends "res://tests/editor_issue_1645_effect_menus.gd"

const Keys := preload("res://scripts/strategy/cutscene_shortcuts.gd")
const POPUP := ^"StoryEffectKeyMenu"
var host: Board


func _run() -> void:
	var loaded: bool = Keys._loaded
	var bindings: Dictionary = Keys._bindings
	var prefix: String = Order.prefix
	Order.prefix = "user://parent_band_effect_%d_" % Time.get_ticks_usec()
	Keys._bindings = Keys.defaults()
	Keys._loaded = true
	root.mode = Window.MODE_WINDOWED
	root.gui_embed_subwindows = true
	var fit := root.get_node("ScreenFit")
	if root.size_changed.is_connected(fit.fit):
		root.size_changed.disconnect(fit.fit)
	root.size = Vector2i(1366, 768) if OS.get_cmdline_user_args().has("--narrow") else Vector2i(1920, 1080)
	root.content_scale_size = root.size
	# A deliberately interrupted negative control must not leave pointer capture in the next case.
	for gesture: String in ["body", "cancel", "right", "held_only"]:
		for code: Key in [KEY_E, KEY_F8]:
			host = Board.new()
			root.add_child(host)
			host.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			await _exercise(gesture, code)
			host.free()
			await _settle()
	Keys._bindings = bindings
	Keys._loaded = loaded
	Order.prefix = prefix
	print("PARENT_EFFECT_KEY %d passed %d failed" % [passed, failed])
	quit(int(failed != 0))


func _mouse(at: Vector2, down: bool, motion: bool) -> void:
	var event: InputEventMouse
	if motion:
		event = InputEventMouseMotion.new()
	else:
		var button := InputEventMouseButton.new()
		button.button_index = MOUSE_BUTTON_LEFT
		button.pressed = down
		event = button
	event.position = at
	event.global_position = at
	event.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
	root.push_input(event, true)


func _key(code: Key) -> void:
	for down: bool in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.pressed = down
		root.push_input(event, true)


func _menu_is_open() -> bool:
	var popup := root.get_node_or_null(POPUP) as PopupMenu
	return popup != null and popup.visible


func _exercise(gesture: String, code: Key) -> void:
	var key_name := OS.get_keycode_string(code)
	Keys._bindings[FILTER] = [key_name, ""]
	var wipe := {"kind": "effect_band", "enabled": true}
	Board.Cuts.FilterObjects.initialize(wipe, "ワイプ")
	host.edit_shot({"duration": 8.0, "layer_order": "free", "tracks": [
		{"id": "plain", "kind": "text", "layer": 1, "start": 0.0, "end": 4.0,
			"properties": {"text": "Main"}, "attached_effects": [wipe]},
		{"id": "peer", "kind": "text", "layer": 2, "start": 0.0, "end": 4.0, "properties": {"text": "Peer"}},
	]})
	host.select_track(0)
	host.seek(1.0)
	await _settle()
	var line: Control = host._timeline
	line.set_scale_level(18)
	line.scroll_to_time(0.0)
	var rect: Rect2 = line._band_rect(host._current(), line.HEADER)
	var center := rect.get_center()
	var local := Vector2(rect.end.x - 1.0, center.y) if gesture == "right" else center
	var start: Vector2 = line.get_global_transform_with_canvas() * local
	var finish := start if gesture == "held_only" else start + Vector2(25, 0)
	var label := gesture + " " + key_name
	_mouse(start, false, true)
	_mouse(start, true, false)
	if gesture != "held_only":
		_mouse(finish, true, true)
		await _settle()
	var expected_kind: int = line.BandHit.RIGHT_EDGE if gesture == "right" else line.BandHit.BODY
	var held: bool = root.gui_get_focus_owner() == line and line.get_window() == root \
		and host._current().get("id") == "plain" and line._band_id == "plain" \
		and line._band_action == expected_kind and (line._band_moved == (gesture != "held_only"))
	if not held:
		print("HOLD ",label," selected=",host._current().get("id")," band=",line._band_id,
			" hit=",line._band_action," moved=",line._band_moved," focus=",root.gui_get_focus_owner())
	_check(held, label + " enters selected band's ordinary parent gesture")
	var before: Dictionary = host.shot.duplicate(true)
	var history: int = host.get_edit_history().position
	var clock: float = host.time
	_key(code)
	await _settle()
	var allowed := gesture in ["right", "held_only"]
	var opened_before_release := _menu_is_open()
	_check(opened_before_release == allowed and host.shot == before and host.get_edit_history().position == history,
		label + " keeps the shortcut behavior specific to active body movement")
	if gesture == "cancel" and not opened_before_release:
		_key(KEY_ESCAPE)
		await _settle()
	_mouse(finish, false, false)
	await _settle()
	var after: Dictionary = host.shot
	if gesture == "body":
		var track: Dictionary = after.tracks[0].duplicate(true)
		var delta := float(track.start) - float(before.tracks[0].start)
		var duration_kept := is_equal_approx(float(track.end) - float(track.start), 4.0)
		track.start = before.tracks[0].start
		track.end = before.tracks[0].end
		_check(line._band_id.is_empty() and delta > 0.0 and duration_kept and track == before.tracks[0] \
			and after.tracks[1] == before.tracks[1] and host.get_edit_history().position == history + 1,
			label + " releases with one edit; effects, text and peer preserved")
		_check(host.undo_edit() and host.shot == before and host.get_edit_history().position == history,
			label + " undoes in one step")
	elif gesture == "cancel":
		_check(line._band_id.is_empty() and after == before and host.get_edit_history().position == history,
			label + " cancels with Escape; release cannot commit")
	else:
		_check(after == before and host.get_edit_history().position == history,
			label + " leaves out-of-scope behavior unchanged")
	if _menu_is_open():
		_key(KEY_ESCAPE)
		await _settle()
	_check(not _menu_is_open(), label + " closes any existing menu")
	line.grab_focus()
	_key(code)
	await _settle()
	_check(_menu_is_open(), label + " ordinary shortcut still opens after release")
	_key(KEY_ESCAPE)
	await _settle()
	_check(not _menu_is_open() and host.shot == before and host.get_edit_history().position == history \
		and is_equal_approx(host.time, clock), label + " ordinary menu closes without editing")
