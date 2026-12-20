extends SceneTree
const Chart := preload("res://scripts/editor/curve_editor.gd")
var _checks := 0
var _failures := 0

func _initialize() -> void:
	go.call_deferred()
func go() -> void:
	var ed = load("res://scenes/editor.tscn").instantiate()
	root.add_child(ed)
	await settle()
	ed.replace_map(ed.DataLoader.load_json("res://data/maps/valley.json"), false)
	ed.set_mode("terrain")
	ed._height_ui.select_tool("gradient")
	await settle()
	var choice := ed.find_child("TerrainGradientCurveMode",true,false) as OptionButton
	if choice==null:
		print("CURSOR493NOCHOICE")
		quit(3)
		return
	choice.select(1)
	choice.item_selected.emit(1)
	var chart := ed.find_child("TerrainGradientCurve",true,false) as Chart
	var sc: Node=chart.get_parent()
	while sc != null and not sc is ScrollContainer:
		sc=sc.get_parent()
	await settle()
	var original: Dictionary = ed.map.to_dict().duplicate(true)
	var history: int = ed.history.undo_count()
	for extent in [Vector2i(1920,1080),Vector2i(1366,768)]:
		root.size=extent
		await settle()
		if sc!=null:sc.ensure_control_visible(chart.canvas)
		chart.curve.configure(PackedVector2Array([Vector2(0,0.2),Vector2(0.4,0.55),Vector2(1,0.72)]),PackedByteArray([0,0,0]))
		chart.update_curve()
		await settle()
		var center := chart.canvas.get_global_transform_with_canvas() * chart._pos(chart.curve.nodes[1])
		var blank := chart.canvas.get_global_transform_with_canvas() * (chart.plot_rect().position+chart.plot_rect().size*Vector2(0.8,0.14))
		move(blank)
		var empty := chart.canvas.mouse_default_cursor_shape
		move(center)
		var hover := chart.canvas.mouse_default_cursor_shape
		var receiver := root.gui_get_hovered_control()
		var before: Vector2 = chart.curve.nodes[1]
		button(center,true)
		var held := chart.canvas.mouse_default_cursor_shape
		var target := center+Vector2(0,-18)
		move(target,true)
		button(target,false)
		# Sample the receiver and cursor before an independent host pointer update.
		var release_hit := root.gui_get_hovered_control() == chart.canvas
		var release_shape := chart.canvas.mouse_default_cursor_shape
		await settle()
		var after: Vector2 = chart.curve.nodes[1]
		move(blank)
		var back := chart.canvas.mouse_default_cursor_shape
		print("CURSOR493 ",extent," receiver=",receiver==chart.canvas," blank/hover/held/release=",[empty,hover,held,release_shape]," curve=",before,"->",after," cursor_optin=",chart.show_point_cursor)
		check(receiver == chart.canvas, "point hits actual chart")
		check(empty == Control.CURSOR_ARROW, "empty arrow")
		check(hover == Control.CURSOR_MOVE, "point move cursor")
		check(held == Control.CURSOR_DRAG, "held drag cursor")
		check(release_hit and release_shape == Control.CURSOR_MOVE, "release over the moved point")
		check(back == Control.CURSOR_ARROW, "move off point restores arrow")
		check(after.distance_to(Vector2(0.4, 0.675)) < 0.001, "same curve move")
		check(ed.map.to_dict() == original and ed.history.undo_count() == history, "map and history unchanged")
	ed.queue_free()
	await process_frame
	print("terrain gradient cursor: %d/%d" % [_checks - _failures, _checks])
	quit(int(_failures > 0))
func move(point:Vector2,held:=false)->void:
	var e:=InputEventMouseMotion.new()
	e.position=point
	e.global_position=point
	e.button_mask=MOUSE_BUTTON_MASK_LEFT if held else 0
	root.push_input(e,true)
func button(point:Vector2,down:bool)->void:
	var e:=InputEventMouseButton.new()
	e.position=point
	e.global_position=point
	e.button_index=MOUSE_BUTTON_LEFT
	e.button_mask=MOUSE_BUTTON_MASK_LEFT if down else 0
	e.pressed=down
	root.push_input(e,true)
func settle()->void:
	for i in 5:await process_frame
	await RenderingServer.frame_post_draw

func check(ok: bool, label: String) -> void:
	_checks += 1
	if not ok:
		_failures += 1
		print("FAIL ", root.size, " ", label)
