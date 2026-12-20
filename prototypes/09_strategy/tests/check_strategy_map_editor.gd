extends SceneTree

var passed := 0
var failed := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	if "site-cursor" in OS.get_cmdline_user_args():
		await _cursor_probe()
		return
	var script: Script = load("res://scripts/strategy/strategy_map_editor.gd")
	if script == null:
		print("NG: no strategy map editor")
		quit(1)
		return
	var editor = script.new()
	root.add_child(editor)
	await process_frame
	_check(editor.doc.get_base("b01").name == "アルデン城", "opens existing scenario")
	var canvas: Control = editor.map_canvas
	var p: Vector2 = canvas.map_to_local(Vector2(300, 230))
	_click(canvas, p, true)
	_check(editor.selected == "b01", "map click selects base")
	var dest: Vector2 = canvas.map_to_local(Vector2(340, 270))
	var moving := InputEventMouseMotion.new()
	moving.position = dest
	moving.button_mask = MOUSE_BUTTON_MASK_LEFT
	canvas._gui_input(moving)
	_click(canvas, dest, false)
	_check(Vector2(editor.doc.get_base("b01").x, editor.doc.get_base("b01").y).distance_to(Vector2(340, 270)) < 1.0,
		"drag preserves the map coordinate under the pointer")
	editor.set_action("add")
	var new_pos: Vector2 = canvas.map_to_local(Vector2(450, 275))
	_click(canvas, new_pos, true)
	_click(canvas, new_pos, false)
	var new_id: String = editor.selected
	_check(new_id != "b01" and not editor.doc.get_base(new_id).is_empty(), "add mode creates a base on the map")
	editor.set_action("road")
	_click(canvas, dest, true)
	_click(canvas, dest, false)
	_check([new_id, "b01"] in editor.doc.data.roads, "road connects the selected and clicked bases")
	editor.set_action("retreat")
	var new_base: Vector2 = canvas.map_to_local(Vector2(450, 275))
	_click(canvas, new_base, true)
	_click(canvas, new_base, false)
	_check(["b01", new_id] in editor.doc.data.retreat_routes, "retreat arrow follows the click order")
	editor.free()
	print("戦略地図の画面　成功 %d、失敗 %d" % [passed, failed])
	quit(0 if failed == 0 else 1)


func _click(canvas: Control, pos: Vector2, pressed: bool) -> void:
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = pressed
	click.position = pos
	canvas._gui_input(click)


func _check(ok: bool, label: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		print("NG: " + label)


func _cursor_probe() -> void:
	root.size = Vector2i(1366, 768)
	var maker := preload("res://scripts/strategy/strategy_map_editor.gd").new()
	root.add_child(maker)
	maker.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	await process_frame
	await process_frame
	var canvas: Control = maker.map_canvas
	var xform := canvas.get_global_transform_with_canvas()
	var site: Dictionary = maker.doc.get_base("b01")
	var old := Vector2(site.x, site.y)
	var pt: Vector2 = xform * canvas.map_to_local(old)
	var end: Vector2 = xform * canvas.map_to_local(old + Vector2(40, 40))
	var empty: Vector2 = xform * canvas.map_to_local(old + Vector2(-32, -32))
	_motion(pt)
	_check(root.gui_get_hovered_control() == canvas, "real hover reaches MapCanvas")
	_expect(Input.CURSOR_MOVE, "site")
	_button(pt, true)
	_motion(end, MOUSE_BUTTON_MASK_LEFT)
	_expect(Input.CURSOR_DRAG, "held site")
	_button(end, false)
	_motion(end)
	_expect(Input.CURSOR_MOVE, "released")
	var changed: Dictionary = maker.doc.get_base("b01")
	_check(Vector2(changed.x, changed.y).distance_to(old + Vector2(40, 40)) < 1.0, "normal drag actually moves")
	_motion(empty)
	_expect(Input.CURSOR_ARROW, "empty map")
	for mode in ["road", "retreat", "add"]:
		maker.set_action(mode)
		_motion(end)
		var seen := Input.get_current_cursor_shape()
		_check(seen != Input.CURSOR_MOVE and seen != Input.CURSOR_DRAG, mode + " does not advertise move")
	maker.set_action("select")
	_key(KEY_Z)
	var undone: Dictionary = maker.doc.get_base("b01")
	_check(Vector2(undone.x, undone.y).distance_to(old) < 1.0, "Ctrl+Z restores the original position")
	_key(KEY_Y)
	var redone: Dictionary = maker.doc.get_base("b01")
	_check(Vector2(redone.x, redone.y).distance_to(old + Vector2(40, 40)) < 1.0, "Ctrl+Y restores the moved position")
	maker.queue_free()
	await process_frame
	print("PROBE493MAP %s/%s" % [passed, failed])
	quit(int(failed != 0))

func _motion(at: Vector2, mask := 0) -> void:
	var event := InputEventMouseMotion.new()
	event.position = at
	event.global_position = at
	event.button_mask = mask
	root.push_input(event, true)

func _button(at: Vector2, down: bool) -> void:
	var event := InputEventMouseButton.new()
	event.position = at
	event.global_position = at
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = down
	root.push_input(event, true)

func _expect(expected: Input.CursorShape, label: String) -> void:
	var seen := Input.get_current_cursor_shape()
	_check(seen == expected, "%s current=%s expected=%s" % [label, seen, expected])

func _key(code: Key) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.pressed = true
	event.ctrl_pressed = true
	root.push_input(event, true)
	event = event.duplicate()
	event.pressed = false
	root.push_input(event, true)
