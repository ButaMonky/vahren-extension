extends SceneTree

var passed := 0
var failed := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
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
