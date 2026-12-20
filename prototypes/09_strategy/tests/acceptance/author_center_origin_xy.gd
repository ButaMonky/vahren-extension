# Private #228 acceptance: the same absolute PNG scene and input gestures in old/new.
extends "res://tests/editor_issue_1643_interval_values.gd"

const ORIGIN_ASSET := "res://data/strategy/assets/harbor_lantern_keeper.png"
const ORIGIN_ASSET_SHA := "5a7316506728cb89d4e5d8b65c0c5836b48377d8cb25c7a8e557feb3f9f8bc36"
const RAW_CENTER := Vector2(960, 540)
const LEFT := Vector2(839.25, 615.50)
const RIGHT := Vector2(1140.50, 450.25)
var _origin_stage := "preflight"
var _origin_checks := {}
var _origin_red := []
var _origin_holds := []
var _origin_old: bool
var _origin_offset: Vector2


func _origin_check(name_: String, ok: bool) -> void:
	_origin_checks[name_] = ok
	if not ok:
		_origin_holds.append(name_)


func _origin_display(name_: String, actual: Vector2, raw: Vector2) -> void:
	var candidate := actual.is_equal_approx(raw - RAW_CENTER)
	if not candidate:
		_origin_red.append(name_)
	_origin_check(name_ + "-precise", actual.is_equal_approx(raw - _origin_offset)
		and candidate != _origin_old)


func _origin_step(phase: String) -> void:
	_origin_stage = phase
	print("ORIGIN_STAGE ", phase)


func _origin_numbers(prop: String) -> SpinBox:
	return _handoff_board._property_rows.get(prop, {}).get("input") as SpinBox


func _origin_pair(side: int) -> Vector2:
	var x := _origin_numbers("x")
	var y := _origin_numbers("y")
	return Vector2(x.get("pair").get_child(side).value, y.get("pair").get_child(side).value)


func _origin_canvas() -> Dictionary:
	var image_pose: Dictionary = _handoff_board._canvas.get("_pose")
	var matches: Array = image_pose.get("portraits", []).filter(func(a: Dictionary) -> bool:
		return a.get("id") == "origin_png" and a.get("source") == ORIGIN_ASSET)
	return matches[0].pose if matches.size() == 1 else {}


func _origin_raw() -> Vector2:
	var p := _origin_canvas()
	return Vector2(p.get("x", -1e9), p.get("y", -1e9))


func _origin_seed() -> Dictionary:
	return {"duration": 8.0, "layer_order": "free", "tracks": [
		{"id": "origin_png", "kind": "portrait", "source": ORIGIN_ASSET, "layer": 1, "start": 0.0, "end": 8.0,
			"properties": {"x": 960.0, "y": 540.0, "z": 17.0, "center_x": 12.25, "center_y": -7.5, "scale": 1.0}}]}


func _origin_open_input(field: SpinBox) -> LineEdit:
	if field == null:
		return null
	var band := field.get("bar") as Control
	if band == null or not band.is_visible_in_tree() or not field.editable:
		return null
	_handoff_press(band.get_global_rect().get_center())
	await _handoff_settle()
	if not is_instance_valid(field):
		return null
	var line := field.get_line_edit()
	return line if line.has_focus() else null


func _origin_enter(field: SpinBox, v: float, line_insert := false) -> bool:
	var line := await _origin_open_input(field)
	if line == null:
		return false
	var literal := "%.2f" % v
	if line_insert:
		line.delete_text(0, line.text.length())
		line.caret_column = 0
		line.insert_text_at_caret(literal)
	else:
		_handoff_type(literal)
	if line.text != literal:
		return false
	_handoff_send_key(KEY_ENTER)
	await _handoff_settle()
	return true


func _origin_drag(field: SpinBox) -> void:
	var bar := field.get("bar") as Control
	var r := bar.get_global_rect()
	var point := r.position + Vector2(r.size.x * 0.25, r.size.y * 0.5)
	var down := InputEventMouseButton.new()
	down.position = point
	down.global_position = point
	down.button_index = MOUSE_BUTTON_LEFT
	down.pressed = true
	root.push_input(down, true)
	var motion := InputEventMouseMotion.new()
	motion.position = point + Vector2(12, 0)
	motion.global_position = motion.position
	motion.relative = Vector2(12, 0)
	motion.button_mask = MOUSE_BUTTON_MASK_LEFT
	root.push_input(motion, true)
	var up := InputEventMouseButton.new()
	up.position = motion.position
	up.global_position = motion.position
	up.button_index = MOUSE_BUTTON_LEFT
	root.push_input(up, true)
	await _handoff_settle()


func _origin_detail(title: String) -> SpinBox:
	var after := false
	var want := false
	for c: Node in _handoff_board._fields.get_children():
		if c is Label and c.text == "キーの詳しい設定":
			after = true
		elif after and c is Label:
			want = c.text == title
		elif after and want and c is SpinBox:
			return c
	return null


func _origin_guard_types() -> void:
	var other := [
		[{"kind": Board.Cuts.GROUP_CONTROL}, Vector2(13, -9)],
		[{"kind": Board.Cuts.CAMERA_CONTROL}, Vector2(13, -9)],
		[{"kind": Board.Cuts.IMAGE_COMPOSITE}, Vector2.ZERO],
		[{"kind": "background"}, Vector2(75, 20)],
		[{"kind": "message_window"}, Vector2(75, 20)],
		[{"kind": Board.Cuts.FRAME_CLIP, "frame_source": {"type": "frame_buffer"}}, RAW_CENTER]]
	for i in other.size():
		var track: Dictionary = other[i][0]
		var v: Vector2 = other[i][1]
		_origin_check("other-%d" % i, _handoff_board._panel_value(track, "x", v.x) == v.x
			and _handoff_board._panel_value(track, "y", v.y) == v.y
			and _handoff_board._panel_input(track, "x", v.x) == v.x
			and _handoff_board._panel_input(track, "y", v.y) == v.y)
	for track: Dictionary in [{"kind": "text"}, {"kind": Board.Cuts.FRAME_CLIP, "figure": {"type": "円"}}]:
		var p := Vector2(_handoff_board._panel_value(track, "x", 960.0), _handoff_board._panel_value(track, "y", 540.0))
		_origin_display("mapping-" + String(track.kind), p, RAW_CENTER)
		_origin_check("mapping-restore-" + String(track.kind),
			_handoff_board._panel_input(track, "x", p.x) == 960.0
			and _handoff_board._panel_input(track, "y", p.y) == 540.0)


func _run() -> void:
	var a := OS.get_cmdline_user_args()
	if a.size() != 1 or a[0] not in ["--origin-old", "--origin-candidate"] \
			or DisplayServer.get_name() != "headless" or AudioServer.get_driver_name() != "Dummy" \
			or FileAccess.get_sha256(ORIGIN_ASSET) != ORIGIN_ASSET_SHA:
		_origin_fail()
		return
	_origin_old = a[0] == "--origin-old"
	_origin_offset = Vector2.ZERO if _origin_old else RAW_CENTER
	_origin_step("fixed: open same physical PNG with fixed stage origin")
	root.mode = Window.MODE_WINDOWED
	root.gui_embed_subwindows = true
	root.size = Vector2i(1920, 1080)
	await _handoff_settle()
	_handoff_board = Board.new()
	root.add_child(_handoff_board)
	_handoff_board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_handoff_board.edit_shot(_origin_seed())
	_handoff_board.select_track(0)
	_handoff_board.seek(0.0)
	_handoff_board._open_property_details("x", false)
	await _handoff_settle()
	var baseline := _handoff_board.shot.duplicate(true)
	var x := _origin_numbers("x")
	var y := _origin_numbers("y")
	if x == null or y == null or not _origin_holds.is_empty():
		_origin_fail()
		return
	_origin_check("stage", Board.Cuts.STAGE_SIZE == RAW_CENTER * 2.0
		and Board.Cuts.validate(_handoff_board.shot).is_empty())
	_origin_check("initial-canvas", _origin_raw().is_equal_approx(RAW_CENTER)
		and FileAccess.get_sha256(ORIGIN_ASSET) == ORIGIN_ASSET_SHA)
	var full_display := Vector2(x.value, y.value)
	_origin_display("fixed-display", full_display, RAW_CENTER)
	var base := _origin_detail("X")
	_origin_check("base-detail", base != null and is_equal_approx(base.value, 960.0 - _origin_offset.x))
	_origin_check("local-pivot", _origin_numbers("center_x") != null and _origin_numbers("center_y") != null
		and _origin_numbers("z") != null and _origin_numbers("center_x").value == 12.25
		and _origin_numbers("center_y").value == -7.50 and _origin_numbers("z").value == 17.0)
	_origin_check("fixed-range", is_equal_approx(x.min_value, -960.0 - _origin_offset.x)
		and is_equal_approx(x.max_value, 2880.0 - _origin_offset.x)
		and is_equal_approx(y.min_value, -540.0 - _origin_offset.y)
		and is_equal_approx(y.max_value, 1620.0 - _origin_offset.y))
	root.size = Vector2i(1366, 900)
	_handoff_board._canvas.set("editor_percent", 150)
	await _handoff_settle()
	x = _origin_numbers("x")
	y = _origin_numbers("y")
	var trans: Transform2D = _handoff_board._canvas.call("_stage_view")
	_origin_check("different-window-and-zoom", root.size == Vector2i(1366, 900)
		and Vector2(x.value, y.value).is_equal_approx(full_display)
		and (trans * RAW_CENTER).is_equal_approx(_handoff_board._canvas.size * 0.5)
		and is_equal_approx(trans.x.length() * root.get_stretch_transform().x.length(), 1.5)
		and _origin_raw().is_equal_approx(RAW_CENTER) and _handoff_board.shot == baseline)
	_origin_guard_types()
	_origin_step("fixed: numeric text insertion + typed signed fractional values")
	var goal := Vector2(859.75, 600.50)
	if not await _origin_enter(x, goal.x - _origin_offset.x, true) \
			or not await _origin_enter(_origin_numbers("y"), goal.y - _origin_offset.y):
		_origin_fail()
		return
	var want := baseline.duplicate(true)
	want.tracks[0].properties.x = goal.x
	want.tracks[0].properties.y = goal.y
	_origin_check("fixed-input-raw-same", _handoff_board.shot == want and _origin_raw().is_equal_approx(goal)
		and _handoff_board.get_edit_history().position == 2)
	_origin_step("fixed: signed value drag preserves physical delta and full undo")
	x = _origin_numbers("x")
	var unit: float = x.call("drag_per_pixel", false)
	var quantum: float = x.call("drag_quantum", unit)
	var delta := snappedf(12.0 * unit, quantum)
	await _origin_drag(x)
	var drag_goal := goal + Vector2(delta, 0)
	var drag_pose := _origin_raw()
	_origin_check("drag-delta", delta > 0 and drag_pose.is_equal_approx(drag_goal)
		and _handoff_board.get_edit_history().position == 3)
	_origin_check("drag-undo", _handoff_board.undo_edit() and _handoff_board.shot == want and _origin_raw().is_equal_approx(goal))
	if not _origin_holds.is_empty():
		_origin_fail()
		return
	_origin_step("linear: same raw endpoints + detail list + actual middle")
	var keyed := _origin_seed()
	keyed.tracks[0].keys = {"x": [[0.0, LEFT.x, "linear"], [2.0, RIGHT.x, "linear"]],
		"y": [[0.0, LEFT.y, "linear"], [2.0, RIGHT.y, "linear"]]}
	_handoff_board.edit_shot(keyed)
	_handoff_board.select_track(0)
	_handoff_board.seek(1.0)
	_handoff_board._open_property_details("x", false)
	await _handoff_settle()
	var initial_left := _origin_pair(0)
	var initial_right := _origin_pair(1)
	_origin_display("linear-left-display", initial_left, LEFT)
	_origin_display("linear-right-display", initial_right, RIGHT)
	var middle := _origin_raw()
	_origin_check("linear-canvas-middle", middle.is_equal_approx((LEFT + RIGHT) * 0.5))
	var goal_left := LEFT.x - 2.50
	var goal_right := RIGHT.y + 3.25
	x = _origin_numbers("x")
	if not await _origin_enter(x.get("pair").get_child(0) as SpinBox, goal_left - _origin_offset.x) \
			or not await _origin_enter(_origin_numbers("y").get("pair").get_child(1) as SpinBox,
			goal_right - _origin_offset.y):
		_origin_fail()
		return
	var edited := Vector2((goal_left + RIGHT.x) * 0.5, (LEFT.y + goal_right) * 0.5)
	_origin_check("linear-key-edit", _origin_raw().is_equal_approx(edited)
		and _handoff_board._current().keys.x[0][1] == goal_left and _handoff_board._current().keys.x[1][1] == RIGHT.x
		and _handoff_board._current().keys.y[0][1] == LEFT.y and _handoff_board._current().keys.y[1][1] == goal_right
		and _handoff_board.get_edit_history().position == 2)
	_origin_step("detail: popup/frame list/absolute key clipboard and original stage")
	_handoff_board._select_key_ref(["origin_png", "x", 0.0], false)
	await _handoff_settle()
	var detail := _origin_detail("キーの値")
	var picker := _handoff_board.find_child("StoryKeyList", true, false) as OptionButton
	var expected_detail := goal_left - _origin_offset.x
	_origin_check("detail-key-list", detail != null and picker != null and is_equal_approx(detail.value, expected_detail)
		and picker.get_item_text(picker.selected).get_slice("　", 1).is_valid_float()
		and is_equal_approx(picker.get_item_text(picker.selected).get_slice("　", 1).to_float(), expected_detail))
	_handoff_board._rebuild_frame_table()
	var item := _handoff_board._frame_table.get_root().get_first_child()
	var table_ok := false
	while item != null:
		var entry: Array = item.get_metadata(0)
		if entry[1] == "x" and entry[2] == 0:
			table_ok = item.get_text(2).is_valid_float() and is_equal_approx(item.get_text(2).to_float(), expected_detail)
		item = item.get_next()
	_origin_check("frame-table", table_ok)
	_handoff_board._copy_keys()
	_handoff_board.seek(3.0)
	_handoff_board._paste_keys(false)
	await _handoff_settle()
	var absolute: Dictionary = _handoff_board.shot.duplicate(true)
	var restored: Variant = JSON.parse_string(JSON.stringify(absolute))
	var keys: Array = absolute.tracks[0].keys.x
	_origin_check("raw-clipboard-json", keys.size() == 3 and keys[2][0] == 3.0 and keys[2][1] == goal_left
		and restored is Dictionary and restored.tracks[0].keys.x[2][1] == goal_left
		and restored.tracks[0].properties.x == RAW_CENTER.x
		and restored.tracks[0].properties.y == RAW_CENTER.y
		and restored.tracks[0].properties.center_x == 12.25 and restored.tracks[0].properties.center_y == -7.50
		and _origin_raw().is_equal_approx(Vector2(goal_left, goal_right)))
	_origin_step("owned editor retirement")
	var owner := _handoff_board.get_instance_id()
	_handoff_board.free()
	await _handoff_settle()
	_origin_check("retired", not is_instance_id_valid(owner))
	_origin_check("stable-assets", FileAccess.get_sha256(ORIGIN_ASSET) == ORIGIN_ASSET_SHA)
	var wanted_red := ["fixed-display", "mapping-text", "mapping-frame_clip", "linear-left-display", "linear-right-display"]
	if not _origin_holds.is_empty() or _origin_red != (wanted_red if _origin_old else []):
		_origin_fail()
		return
	print("ORIGIN_RESULT ", JSON.stringify({"phase": "old" if _origin_old else "candidate",
		"red": _origin_red, "checks": _origin_checks, "center": [full_display.x, full_display.y],
		"left": [initial_left.x, initial_left.y], "right": [initial_right.x, initial_right.y],
		"middle_raw": [middle.x, middle.y], "edited_mid_raw": [edited.x, edited.y],
		"drag_delta": delta, "drag_raw": [drag_pose.x, drag_pose.y],
		"active_serialized_raw": goal_left, "fixture_asset": ORIGIN_ASSET_SHA,
		"physical_windows": false, "native_clipboard": false, "screen_pixels": false}))
	quit(1 if _origin_old else 0)


func _origin_fail() -> void:
	if is_instance_valid(_handoff_board):
		_handoff_board.free()
		print("ORIGIN_RETIRED_AFTER_HOLD")
	print("ORIGIN_HOLD ", _origin_stage, " ", JSON.stringify(_origin_holds))
	quit(3)
