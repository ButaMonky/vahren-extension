# #1252：補助バーの移動欄を同じ作者操作で確定。数字の途中の単位・空白を連結しない。
extends SceneTree

const Board := preload("res://scripts/strategy/cutscene_editor.gd")
const RulerMenu := preload("res://scripts/strategy/cutscene_ruler_menu.gd")
const ANCHOR := 3.25
const LEFT := 0.75
const SCALE := 22

func _initialize() -> void:
	_run.call_deferred()


func _settle() -> void:
	for _frame in 3:
		await process_frame


func _submit(field: LineEdit, value: String) -> bool:
	if field == null or not field.is_visible_in_tree() or field.get_viewport() != root:
		return false
	var point := field.get_global_transform_with_canvas() * (field.size * 0.5)
	if not root.get_visible_rect().has_point(point):
		return false
	for down: bool in [true, false]:
		var tap := InputEventMouseButton.new()
		tap.position = point
		tap.global_position = point
		tap.button_index = MOUSE_BUTTON_LEFT
		tap.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
		tap.pressed = down
		root.push_input(tap, true)
	await _settle()
	if root.gui_get_focus_owner() != field or not field.is_editing():
		return false
	# 文字列だけ用意し、確定は実際の作者欄の Enter 経路で行う。
	field.text = value
	for down: bool in [true, false]:
		var key := InputEventKey.new()
		key.keycode = KEY_ENTER
		key.pressed = down
		root.push_input(key, true)
	await _settle()
	return true


func _observe(board: Board, field: LineEdit, input: String, wanted: float, wrong: float) -> Dictionary:
	board.seek(ANCHOR)
	board._timeline.scroll_to_time(LEFT)
	board._show_track_status("")
	await _settle()
	var timeline := board._timeline
	var before := board.shot.duplicate(true)
	var history := board.get_edit_history().duplicate(true)
	var selected: int = board.selected
	if not is_equal_approx(board.time, ANCHOR) or not is_equal_approx(timeline._view_start, LEFT) \
			or not (await _submit(field, input)):
		return {"hold": "ordinary visible text entry or its anchor is unavailable", "input": input}
	if board.shot != before or board.get_edit_history() != history or timeline.scale_level() != SCALE:
		return {"hold": "a navigation changed project, edit history or ruler scale", "input": input}
	var text_kept := field.text == input
	var reported := board._track_status.is_visible_in_tree()
	var status: String = board._track_status.text
	if wanted >= 0.0:
		if not is_equal_approx(board.time, wanted) or not field.text.is_empty() or reported \
				or wanted < timeline._view_start - 0.000001 \
				or wanted > timeline._view_start + timeline._visible_duration() + 0.000001:
			return {"hold": "valid time / ruler origin no longer works", "input": input,
				"expected_seconds": wanted, "actual_seconds": board.time, "entry": field.text, "status": status}
		return {"input": input, "seconds": board.time, "accepted": true, "old_jump": false}
	if is_equal_approx(board.time, ANCHOR) and text_kept and reported and not status.is_empty() \
			and board.selected == selected and is_equal_approx(timeline._view_start, LEFT):
		if wrong >= 0.0 and not status.contains("途中"):
			return {"hold": "the malformed value needs a specific reason", "input": input, "status": status}
		return {"input": input, "seconds": board.time, "accepted": false, "old_jump": false,
			"same_horizontal_position": true, "selection_unchanged": true, "kept": true, "reason": status}
	if wrong >= 0.0 and is_equal_approx(board.time, wrong) and field.text.is_empty() and not reported:
		return {"input": input, "seconds": board.time, "accepted": true, "old_jump": true}
	return {"hold": "invalid value made an unexpected change or failed to explain its rejection",
		"input": input, "expected_old": wrong, "actual_seconds": board.time, "entry": field.text, "status": status}


func _case(board: Board, frames: bool) -> Dictionary:
	# 表示形式のメニューと同じ既存 setter を使う。試験対象はその後の作者欄入力。
	RulerMenu._unit(int(frames), board._timeline)
	var number: String = board._timeline._ruler_label(0.0)
	if number != ("1" if frames else "00:00:00.00"):
		return {"hold": "existing zero-second / one-frame ruler unavailable", "label": number}
	var field := board.find_child("StorySeekField", true, false) as LineEdit
	var origin := 1.0 if frames else 0.0
	var tests: Array[Array] = [
		["1秒2", -1.0, 12.0], ["1　2", -1.0, 12.0], ["1秒2コマ", -1.0, (12.0 - origin) / 60.0],
		["1　2秒", -1.0, 12.0], ["1:0　2", -1.0, 1.0 + 2.0 / 60.0],
		["1 2", -1.0, -1.0], ["1:60", -1.0, -1.0], ["41秒", -1.0, -1.0],
		["1.2秒", 1.2, -1.0], ["1:02", 1.0 + 2.0 / 60.0, -1.0],
		["62f", (62.0 - origin) / 60.0, -1.0], ["62コマ", (62.0 - origin) / 60.0, -1.0],
		["　12.5秒　", 12.5, -1.0], [" 7秒 ", 7.0, -1.0], ["0", 0.0, -1.0],
		["1f", (1.0 - origin) / 60.0, -1.0], ["0f", -1.0 if frames else 0.0, -1.0]]
	var rows: Array[Dictionary] = []
	var bad := 0
	for test: Array in tests:
		var result := await _observe(board, field, test[0], test[1], test[2])
		if result.has("hold"):
			return result
		bad += int(result.old_jump)
		rows.append(result)
	if bad not in [0, 5]:
		return {"hold": "partial reproduction or partial repair", "old_wrong_jumps": bad}
	return {"frames": frames, "ruler_start": number, "old_wrong_jumps": bad, "rows": rows}


func _run() -> void:
	if AudioServer.get_driver_name() != "Dummy":
		print("SEEK1252_HOLD Dummy audio required")
		quit(3)
		return
	root.mode = Window.MODE_WINDOWED
	root.gui_embed_subwindows = true
	root.size = Vector2i(1920, 1080)
	root.content_scale_size = root.size
	var fit: Node = root.get_node_or_null("ScreenFit")
	if fit != null and root.size_changed.is_connected(fit.fit):
		root.size_changed.disconnect(fit.fit)
	var board := Board.new()
	root.add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	board.edit_shot({"duration": 40.0, "layer_order": "free", "tracks":
		[{"id": "caption", "kind": "text", "layer": 1, "start": 0.0, "end": 40.0,
			"source": "", "properties": {"text": "移動試験"}, "keys": {}}]})
	board._show_aux_bars(true)
	await _settle()
	board._timeline.set_scale_level(SCALE, 0.0)
	var seconds := await _case(board, false)
	var frames: Dictionary = {} if seconds.has("hold") else await _case(board, true)
	var owner := board.get_instance_id()
	board.free()
	await _settle()
	if seconds.has("hold") or frames.has("hold") or is_instance_id_valid(owner) \
			or seconds.get("old_wrong_jumps", -1) != frames.get("old_wrong_jumps", -2):
		print("SEEK1252_HOLD ", JSON.stringify({"seconds": seconds, "frames": frames}))
		quit(3)
		return
	var old_red: bool = seconds.old_wrong_jumps == 5
	print("SEEK1252_RESULT ", JSON.stringify({"seconds": seconds, "frames": frames, "old_red": old_red,
		"synthetic_viewport_input": true, "physical_input": false, "saved": false, "retired": true}))
	quit(1 if old_red else 0)
