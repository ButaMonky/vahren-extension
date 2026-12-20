extends "res://tests/editor_issue_1643_curve_point_cap.gd"
func _run() -> void:
	root.size = Vector2i(1600,1000)
	root.gui_embed_subwindows = true
	_board = Editor.new()
	root.add_child(_board)
	_board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var shot := _fixture()
	var track: Dictionary = shot.tracks[0]
	track.midpoints = []
	for j in range(1,254):
		track.midpoints.append(j * 0.0235)
	TimeCurve.set_link(track, "x", true)
	TimeCurve.set_link(track, "y", true)
	TimeCurve.store(track, "z", [[0.0,0.0,0.0,0.0],[1.0,1.0,0.0,0.0]], false)
	_board.edit_shot(shot)
	_board.selected = 0
	_board.channel = "x"
	_board.selected_key = 0
	_board.seek(1.25)
	_board._panel_layout._set_open("curve", true)
	_board._curve_panel.bind_curve("x", "X")
	for j in 4:
		await process_frame
	var graph: Control = _board._curve_panel.graph._graph
	var initial := _state()
	var sizes := _sizes()
	_check(sizes == [253,255,255,2] and Cuts.validate(_board.shot).is_empty() and graph.is_visible_in_tree(), "linked fixture initially valid")
	var add := Vector2(0.74,0.20)
	var last := Vector2(0.91,0.20)
	var stale := _capture_menu(last)
	_check(not stale.is_item_disabled(0), "below-cap old menu is active")
	_click(add,MOUSE_BUTTON_LEFT,true)
	await process_frame
	_check(_sizes() == [254,256,256,2] and Cuts.validate(_board.shot).is_empty(), "normal linked 255→256")
	_check(_board.shot.tracks[0].time_curves.z == initial.shot.tracks[0].time_curves.z and _board.shot.tracks[1] == initial.shot.tracks[1], "independent Z and sibling untouched")
	var valid := _state()
	_click(last,MOUSE_BUTTON_RIGHT)
	await process_frame
	var menu := _visible_curve_menu()
	_check(menu != null and menu.is_item_disabled(0), "actual context menu disables add at linked cap")
	if menu != null:
		menu.hide()
		await process_frame
	stale.index_pressed.emit(0)
	stale.free()
	await process_frame
	print("LINKED_CAP_AFTER_STALE ",_sizes()," ",Cuts.validate(_board.shot))
	_check(_state() == valid, "outdated menu cannot invalidate linked curve")
	if _state() != valid:
		_board.undo_edit()
		await process_frame
	_click(last,MOUSE_BUTTON_LEFT,true)
	await process_frame
	print("LINKED_CAP_AFTER_INPUT ",_sizes()," ",Cuts.validate(_board.shot))
	_check(_state() == valid and Cuts.validate(_board.shot).is_empty(), "double click cannot invalidate linked curve or history")
	if _state() != valid:
		_board.undo_edit()
		await process_frame
	_board._curve_panel._remove_curve_point(254)
	await process_frame
	_check(_sizes() == [253,255,255,2] and Cuts.validate(_board.shot).is_empty(), "remove remains possible")
	_click(last,MOUSE_BUTTON_LEFT,true)
	await process_frame
	_check(_sizes() == [254,256,256,2] and Cuts.validate(_board.shot).is_empty(), "add after valid remove")
	_check(_board.undo_edit(), "ordinary undo after successful add")
	await process_frame
	_check(_sizes() == [253,255,255,2], "undo restores linked axes below the cap")
	_check(_board.can_redo_edit(), "redo is still available")
	await _imported_axis_grid(last)
	_board.free()
	print("LINKED_CAP_RESULT ",_passed," ",_failed)
	quit(int(_failed>0))
func _sizes() -> Array:
	var t: Dictionary = _board.shot.tracks[0]
	return [t.midpoints.size(),t.time_curves.x.points.size(),t.time_curves.y.points.size(),t.time_curves.z.points.size()]


# リンク中の保存点の時刻・本数が軸ごとに異なっても、表示と追加は同じ中間点の格子を使う。
func _imported_axis_grid(last: Vector2) -> void:
	_check(_board.redo_edit(), "redo reconstructs a valid 256-point starting case")
	await process_frame
	var loaded := _board.shot.duplicate(true)
	# 通常の store は共通格子に揃えるので、検査に通る読込データの生の形を作る。
	loaded.tracks[0].time_curves["y"] = {"link": true,
		"points": [[0.0,0.0,0.0,0.0],[0.913,0.37,0.09,0.19],[1.0,1.0,0.0,0.0]]}
	_board.edit_shot(loaded)
	_board.selected = 0
	_board.channel = "x"
	_board.selected_key = 0
	_board.seek(1.25)
	_board._curve_panel.bind_curve("x", "X")
	for j in 4:
		await process_frame
	var active: Dictionary = _board.shot.tracks[0]
	var x := TimeCurve.resolve(active, "x")
	var y := TimeCurve.resolve(active, "y")
	var same_grid := x.map(func(point: Array): return point[0]) == y.map(func(point: Array): return point[0])
	_check(_sizes() == [254,256,3,2] and Cuts.validate(_board.shot).is_empty(),
		"valid loaded data can have different stored linked times and counts")
	_check(x.size() == 256 and y.size() == 256 and same_grid, "both axes resolve to the shared 256-point grid")
	var before := _state()
	_click(last,MOUSE_BUTTON_LEFT,true)
	await process_frame
	_check(_state() == before and _sizes() == [254,256,3,2],
		"addition is refused at the shared limit without rewriting different stored grids")
