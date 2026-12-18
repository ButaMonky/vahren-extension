# Private acceptance candidate. Uses the author Board on a synthetic watergate-sized dialogue pair.
extends SceneTree

const Board := preload("res://scripts/strategy/cutscene_editor.gd")
const Cuts := preload("res://scripts/strategy/cutscene_sample.gd")
const Message := preload("res://scripts/strategy/cutscene_message.gd")
const Clock := preload("res://scripts/strategy/cutscene_clock.gd")
const HINT := "StoryTextBodyWaitProblem"
const ORIGINAL := "あいうえおかきくけ<p>"
const FOLLOWING := "次の台詞です。<p>"
var board: Control
var guards: Dictionary = {}
var notice_cases: Dictionary = {}


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var profile := ProjectSettings.globalize_path("user://").simplify_path().trim_suffix("/")
	var expected := OS.get_environment("DOT4_AUTHOR_TEXT_TIMING_PROFILE").simplify_path().trim_suffix("/")
	if OS.get_cmdline_user_args() != PackedStringArray(["--author-text-wait-fit"]) \
			or DisplayServer.get_name() != "headless" or AudioServer.get_driver_name() != "Dummy" \
			or expected.is_empty() or not expected.is_absolute_path() or profile != expected:
		print("AUTHOR_TEXT_WAIT_FIT_HOLD isolated headless profile not admitted")
		quit(2)
		return
	board = Board.new()
	root.add_child(board)
	await process_frame
	await _open(_mini())
	guards.aux_menu = _menu("その他", "補助操作バーを表示")
	await process_frame
	var aux := _find("StoryTransportBar") as Control
	guards.aux_menu = guards.aux_menu and aux != null and aux.is_visible_in_tree()
	var original: Dictionary = _model().duplicate(true)
	guards.original_contract = _game_timing_good(0.3) and _line().properties.text == ORIGINAL and _hint_hidden()
	guards.layout_original = _layout_ok(false)
	guards.aux_display_unchanged = await _exercise_aux_visibility()

	var inside := "あ".repeat(14) + "<p>"
	var edge := "あ".repeat(15) + "<p>"
	var long := "あ".repeat(17) + "<p>"
	guards.inside_edit = await _body(inside)
	guards.inside_model_only = _model() == _expected(original, inside) and _game_timing_good(14.0 / 30.0) and _hint_hidden()
	guards.edge_edit = await _body(edge)
	guards.edge_model_only = _model() == _expected(original, edge) and _strict_timing_reason()
	notice_cases.equal_end_visible = _hint_has_existing_reason()

	guards.undo_edge = await _undo()
	guards.undo_edge_model = _model() == _expected(original, inside) and _game_timing_good(14.0 / 30.0) and _hint_hidden()
	guards.long_edit = await _body(long)
	guards.long_model_only = _model() == _expected(original, long) and _strict_timing_reason()
	notice_cases.late_visible = _hint_has_existing_reason()
	guards.layout_warning_uses_body_slot = _layout_ok(true)
	guards.section_fold_unchanged = await _exercise_body_fold()

	var speed := _find("StoryPropertyValue_reveal_speed") as SpinBox
	guards.repair_via_speed = speed != null and speed.is_visible_in_tree() and speed.editable
	if guards.repair_via_speed:
		speed.value = 40.0
		await process_frame
		guards.repair_model_only = _model() == _expected(original, long, 40.0) \
				and _game_timing_good(17.0 / 40.0) and _hint_hidden() and _layout_ok(false)
		guards.undo_speed = await _undo()
		guards.undo_speed_model = _model() == _expected(original, long) and _strict_timing_reason()
		notice_cases.undo_speed_restores_notice = _hint_has_existing_reason()
		guards.undo_long = await _undo()
		guards.undo_inside = await _undo()
		guards.original_restored = _model() == original and _game_timing_good(0.3) and _hint_hidden() and _layout_ok(false)

	var escaped := "あ".repeat(17) + "<<p>"
	guards.escaped_edit = await _body(escaped)
	guards.escaped_no_wait = _model() == _expected(original, escaped) \
			and Message.text_stops(_line()).is_empty() and Cuts.validate(_model()).is_empty() and _hint_hidden()

	# Delays and multiple pauses use the original reader, not clamped render stop times.
	await _open(_mini())
	var labeled := "あ<w0.48><p>"
	guards.delay_edit = await _body(labeled)
	var delayed := _raw_pauses()
	var placed := Message.text_stops(_line())
	guards.delay_is_raw_not_clamped = delayed.size() == 1 and float(delayed[0].time) > 0.5 \
			and placed.size() == 1 and float(placed[0].time) < 0.5 and _strict_timing_reason()
	notice_cases.delay_notice_one = _hint_has_existing_reason(1)

	guards.multi_edit = await _body("あ<p>い<w0.46><p>")
	var pauses := _raw_pauses()
	guards.multi_late_second_only = pauses.size() == 2 and float(pauses[0].time) < 0.5 \
			and float(pauses[1].time) > 0.5 and "2 個目" in Message.text_problem(_line())
	notice_cases.multi_notice_two = _hint_has_existing_reason(2)

	# Repair through the existing time controls, with room before the next dialogue band.
	var spaced := _mini()
	spaced.tracks[1].start = 0.9
	spaced.tracks[1].end = 1.25
	await _open(spaced)
	var same_id_new_scene: Dictionary = _model().duplicate(true)
	guards.same_id_rebind = _line().id == "first" and _line().properties.text == ORIGINAL and _hint_hidden()
	guards.length_case_edit = await _body(long)
	var end_field: SpinBox = await _track_end()
	guards.repair_via_end = end_field != null and end_field.is_visible_in_tree() and end_field.editable
	if guards.repair_via_end:
		var expected_end := _expected(same_id_new_scene, long)
		expected_end.tracks[0].end = 0.65
		end_field.value = 0.65
		await process_frame
		guards.repair_end_model = _model() == expected_end and _game_timing_good(17.0 / 30.0) and _hint_hidden()
		guards.undo_end = await _undo()
		guards.undo_end_model = _model() == _expected(same_id_new_scene, long) and _strict_timing_reason()
		notice_cases.undo_end_restores_notice = _hint_has_existing_reason(1)

	# A real earlier stock validation reason is neither suppressed nor replaced by a local note.
	var blocked := _mini()
	blocked.markers = [{"kind":"label","name":"境界外","time":3.5}]
	await _open(blocked)
	var before_blocked: Dictionary = _model().duplicate(true)
	var global_reason := Cuts.validate(before_blocked)
	guards.other_problem_first = "境界外" in global_reason
	board.call("_show_track_status", global_reason)
	var global_label := board.get("_track_status") as Label
	guards.other_problem_edit = await _body(long)
	guards.other_problem_preserved = _model() == _expected(before_blocked, long) \
			and Cuts.validate(_model()) == global_reason and not Message.text_problem(_line()).is_empty() \
			and global_label != null and global_label.text == global_reason and global_label.is_visible_in_tree()
	notice_cases.local_notice_coexists = _hint_has_existing_reason(1)
	guards.other_problem_repair_edit = await _body(ORIGINAL)
	guards.other_problem_still_primary = _model() == before_blocked and Cuts.validate(_model()) == global_reason \
			and global_label != null and global_label.text == global_reason and _hint_hidden()
	await _finish()


func _finish() -> void:
	var expected := ["aux_menu", "original_contract", "layout_original", "aux_display_unchanged", "inside_edit",
			"inside_model_only", "edge_edit", "edge_model_only", "layout_warning_uses_body_slot", "section_fold_unchanged",
			"undo_edge", "undo_edge_model", "long_edit", "long_model_only", "repair_via_speed", "repair_model_only",
			"undo_speed", "undo_speed_model", "undo_long", "undo_inside", "original_restored", "escaped_edit",
			"escaped_no_wait", "delay_edit", "delay_is_raw_not_clamped", "multi_edit", "multi_late_second_only",
			"same_id_rebind", "length_case_edit", "repair_via_end", "repair_end_model", "undo_end", "undo_end_model",
			"other_problem_first", "other_problem_edit", "other_problem_preserved",
			"other_problem_repair_edit", "other_problem_still_primary"]
	var hold: Array[String] = []
	var missing_notices: Array[String] = []
	for key: String in expected:
		if guards.get(key) != true:
			hold.append(key)
	for key: String in ["equal_end_visible", "late_visible", "undo_speed_restores_notice",
			"delay_notice_one", "multi_notice_two", "undo_end_restores_notice", "local_notice_coexists"]:
		if notice_cases.get(key) != true:
			missing_notices.append(key)
	board.call("end_edit_session")
	board.queue_free()
	await process_frame
	await process_frame
	if is_instance_valid(board):
		hold.append("board_owner_alive")
	print("AUTHOR_TEXT_WAIT_FIT_RESULT " + JSON.stringify({"guards": guards, "notices": notice_cases,
			"hold": hold,"notice_red": missing_notices, "physical_input": false,"pixels": false,"saved": false}))
	quit(2 if not hold.is_empty() else (1 if not missing_notices.is_empty() else 0))


func _open(model: Dictionary) -> void:
	board.call("edit_shot", model)
	board.call("select_track", 0)
	await process_frame
	await process_frame


func _mini() -> Dictionary:
	return {"duration": 1.4, "layer_order": "free", "tracks": [
		{"id": "first", "kind": "text", "layer": 2, "start": 0.0, "end": 0.5, "source": "",
			"properties": {"text": ORIGINAL, "reveal_speed": 30.0, "align": "left"}},
		{"id": "following", "kind": "text", "layer": 2, "start": 0.5, "end": 0.9666666666666667, "source": "",
			"properties": {"text": FOLLOWING, "reveal_speed": 30.0, "align": "left"}}]}


func _model() -> Dictionary:
	return board.get("shot")


func _line() -> Dictionary:
	return _model().tracks[0]


func _expected(snapshot: Dictionary, body: String, speed: float = 30.0) -> Dictionary:
	var expected := snapshot.duplicate(true)
	expected.tracks[0].properties.text = body
	expected.tracks[0].properties.reveal_speed = speed
	return expected


func _game_timing_good(stop: float) -> bool:
	var points: Array = Message.text_stops(_line())
	return Cuts.validate(_model()).is_empty() and points.size() == 1 and is_equal_approx(float(points[0].time), stop) \
			and Clock.effective_stops(_model()).size() == 2


func _strict_timing_reason() -> bool:
	var problem := Message.text_problem(_line())
	return not problem.is_empty() and Cuts.validate(_model()) == ("トラック「first」：%s" % problem)


# Base owns the original body row directly; a candidate must use one inspector slot with no idle spacer.
func _layout_ok(showing: bool) -> bool:
	var row := _find("StoryTextBodyRow") as HBoxContainer
	var note := _find(HINT) as Label
	var fields: Control = board.get("_fields")
	if row == null or not row.is_visible_in_tree():
		return false
	if note == null:
		return row.get_parent() == fields
	var stack := row.get_parent() as VBoxContainer
	if stack == null or stack.get_parent() != fields or note.get_parent() != stack \
			or stack.get_theme_constant("separation") != 0 or note.is_visible_in_tree() != showing:
		return false
	var body := _find("TextBody") as TextEdit
	var rail := _find("StoryTextBodyScroll") as VScrollBar
	if body == null or rail == null or body.get_parent() != row or rail.get_parent() != row:
		return false
	var box_height := stack.get_combined_minimum_size().y
	var row_height := row.get_combined_minimum_size().y
	return box_height > row_height if showing else is_equal_approx(box_height, row_height)


func _exercise_aux_visibility() -> bool:
	var row := _find("StoryTextBodyRow") as HBoxContainer
	var bar := _find("StoryTransportBar") as Control
	var before := _model().duplicate(true)
	if row == null or bar == null or not row.is_visible_in_tree() or not bar.is_visible_in_tree() \
			or not _menu("その他", "補助操作バーを表示"):
		return false
	await process_frame
	var off := not bar.is_visible_in_tree() and row.is_visible_in_tree() and _layout_ok(false)
	if not _menu("その他", "補助操作バーを表示"):
		return false
	await process_frame
	return off and bar.is_visible_in_tree() and row.is_visible_in_tree() and _layout_ok(false) and _model() == before


func _exercise_body_fold() -> bool:
	var row := _find("StoryTextBodyRow") as HBoxContainer
	var note := _find(HINT) as Label
	var inspector: Variant = board.get("_inspector")
	var groups: Dictionary = inspector.groups
	var section := groups.get("object", {}).get("button") as BaseButton
	var before := _model().duplicate(true)
	if row == null or not row.is_visible_in_tree() or section == null:
		return false
	section.pressed.emit()
	await process_frame
	var folded := not row.is_visible_in_tree() and (note == null or not note.is_visible_in_tree())
	section.pressed.emit()
	await process_frame
	return folded and row.is_visible_in_tree() and _layout_ok(true) and _model() == before


func _hint_hidden() -> bool:
	var note := _find(HINT) as Label
	return note == null or not note.is_visible_in_tree()


func _hint_has_existing_reason(ordinal: int = 1) -> bool:
	var note := _find(HINT) as Label
	var reason := Message.text_problem(_line())
	return note != null and note.is_visible_in_tree() and note.text.begins_with("この帯の本文") \
			and not reason.is_empty() and reason in note.text and ("%d 個目" % ordinal) in reason


func _raw_pauses() -> Array:
	var properties: Dictionary = _line().properties
	return Message.reveal_text(properties.text, float(properties.reveal_speed)).stops


func _track_end() -> SpinBox:
	var field := _find("StoryTrackEnd") as SpinBox
	if field == null:
		for item: Node in board.find_children("*", "Button", true, false):
			var button := item as Button
			if button != null and button.text == "▸ 素材と時間":
				button.pressed.emit()
				await process_frame
				return _find("StoryTrackEnd") as SpinBox
	return field


func _find(id: String) -> Node:
	return board.find_child(id, true, false)


func _body(value: String) -> bool:
	var edit := _find("TextBody") as TextEdit
	if edit == null or not edit.is_visible_in_tree() or not edit.editable:
		return false
	edit.text = value
	edit.text_changed.emit()
	await process_frame
	return _line().properties.text == value


func _undo() -> bool:
	var before := _model().duplicate(true)
	if not _menu("編集", "元に戻す"):
		return false
	await process_frame
	return _model() != before


func _menu(title: String, command: String) -> bool:
	for node: Node in board.find_children("*", "MenuButton", true, false):
		var button := node as MenuButton
		if button == null or button.text != title:
			continue
		var menu := button.get_popup()
		for i: int in range(menu.item_count):
			if menu.get_item_text(i) == command and not menu.is_item_disabled(i):
				menu.index_pressed.emit(i)
				return true
	return false
