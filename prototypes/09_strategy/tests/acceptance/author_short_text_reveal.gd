# #1259: the normal ＋テキスト action should reveal only an off-screen added band.
# Independent Board instance and test data; no project save, physical input or media.
extends SceneTree

const Board := preload("res://scripts/strategy/cutscene_editor.gd")
const Layers := preload("res://scripts/strategy/cutscene_layers.gd")
const Composition := preload("res://scripts/strategy/cutscene_composition.gd")
const OFFSET := 0.75
const AT := 1.25
const LAYERS := 38
const OFFSCREEN_RED := "new-band-not-vertically-revealed"

func _initialize() -> void:
	_run.call_deferred()


func _settle() -> void:
	for frame in 3:
		await process_frame


func _shot() -> Dictionary:
	var bands: Array[Dictionary] = []
	for i in range(LAYERS):
		bands.append({"id": "existing_%02d" % [i + 1], "kind": "text", "layer": i + 1,
			"start": 0.0, "end": 20.0, "source": "", "keys": {},
			"properties": {"text": "Test %02d" % [i + 1]}})
	return {"duration": 24.0, "layer_order": "free", "tracks": bands}


func _axis(board: Board) -> Dictionary:
	return {"playhead": board.time, "left": board._timeline._view_start,
		"seconds": board._timeline._visible_duration(), "scale": board._timeline.scale_level()}


func _full_row(board: Board, index: int) -> bool:
	var line := board._timeline
	if index < 0 or index >= line._band_slots.size():
		return false
	var y := float(line.HEADER) + float(line._band_slots[index]) * line.row_height
	var scroll: ScrollContainer = board._timeline_scroll
	var top := float(scroll.scroll_vertical)
	return (y >= top + line.HEADER
		and y + line.row_height <= top + scroll.size.y)


func _click(control: Button) -> bool:
	if control == null or not control.is_visible_in_tree() or control.disabled or control.get_viewport() != root:
		return false
	# A Control-local point goes through its Canvas transform once, then directly to root.
	var point := control.get_global_transform_with_canvas() * (control.size * 0.5)
	if not root.get_visible_rect().has_point(point):
		return false
	for down: bool in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.position = point
		ev.global_position = point
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = down
		ev.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
		root.push_input(ev, true)
	return true


func _observe(board: Board, already_visible: bool) -> Dictionary:
	board.edit_shot(_shot())
	board._show_aux_bars(true)
	await _settle()
	board._timeline.set_scale_level(22, 0.0)
	board._timeline.scroll_to_time(OFFSET)
	board.seek(AT)
	await _settle()
	var view: ScrollContainer = board._timeline_scroll
	view.scroll_vertical = int(view.get_v_scroll_bar().max_value) if already_visible else 0
	await _settle()
	var scroll_before: int = view.scroll_vertical
	var axis_before := _axis(board)
	var document: Dictionary = board.shot.duplicate(true)
	var before: int = board.get_edit_history().position
	var add := board.find_child("StoryShortTextAdd", true, false) as Button
	var reveal := board.find_child("StoryRevealSelected", true, false) as Button
	if board._display != 0 or view.size.y < float(board._timeline.HEADER) + board._timeline.row_height * 4.0 \
			or add == null or add.text != "＋テキスト" or reveal == null or not is_equal_approx(axis_before.left, OFFSET) \
			or not is_equal_approx(axis_before.playhead, AT) or ((scroll_before > 0) != already_visible):
		return {"hold": "separate ordinary tab, actual toolbar and nonzero horizontal offset required"}
	if not _click(add):
		return {"hold": "normal short text button is not clickable"}
	await _settle()
	var history_after: int = board.get_edit_history().position
	if board.selected < 0 or board.shot.tracks.size() != LAYERS + 1:
		return {"hold": "the real button did not produce and select one new band"}
	var chosen: Dictionary = board.shot.tracks[board.selected]
	var unchanged: Dictionary = board.shot.duplicate(true)
	unchanged.tracks.remove_at(board.selected)
	if chosen.kind != "text" or chosen.layer != LAYERS + 1 or not is_equal_approx(float(chosen.start), AT) \
			or unchanged != document or _axis(board) != axis_before or history_after != before + 1:
		return {"hold": "addition mutated another band, horizontal view, playhead, or edit history"}
	var scroll_after: int = view.scroll_vertical
	var shown := _full_row(board, board.selected)
	if already_visible and (scroll_after != scroll_before or not shown):
		return {"hold": "an already-visible added row was moved or hidden"}
	# The existing manual reveal is a geometry control, not part of the automatic result.
	# Baseline must fail only the automatic action, while manual reveal succeeds on the same row.
	if not _click(reveal):
		return {"hold": "normal reveal-selected button is not clickable"}
	await _settle()
	if not _full_row(board, board.selected) or _axis(board) != axis_before \
			or board.get_edit_history().position != history_after:
		return {"hold": "manual reveal did not reach the same row without other changes"}
	if not board.undo_edit() or board.shot != document or board.get_edit_history().position != before:
		return {"hold": "one Undo did not restore the full scene and pointer"}
	await _settle()
	var improved := (shown and scroll_after > scroll_before) if not already_visible else true
	var original_failure := not already_visible and not shown and scroll_after == scroll_before
	if not improved and not original_failure:
		return {"hold": "automatic scroll changed, but the complete added row was not visible"}
	return {"before_vertical": scroll_before, "after_vertical": scroll_after, "shown_before_manual": shown,
		"axis": axis_before, "history_increment": history_after - before, "undo_exact": true,
		"selection_was_added": true, "other_bands_exact": true, "manual_reveal_control": true,
		"red": OFFSCREEN_RED if original_failure else ""}


func _rejected_add(board: Board) -> Dictionary:
	# 旧帯を含めて参照展開の正式上限512本。末尾段が同時刻で埋まるため新規候補はその一段手前。
	var child_bands: Array[Dictionary] = []
	for i in range(510):
		child_bands.append({"id": "padding_%03d" % i, "kind": "text", "source": "", "layer": i + 1,
			"start": 5.0, "end": 6.0, "properties": {"text": ""}, "keys": {}})
	child_bands.append({"id": "existing_hard_last", "kind": "text", "source": "", "layer": Layers.LAYER_HARD_MAX,
		"start": 0.0, "end": 4.0, "properties": {"text": "元からある最後の段"}, "keys": {}})
	var child: Dictionary = {"duration": 24.0, "layer_order": "free", "tracks": child_bands}
	board.edit_shot({"duration": 24.0, "layer_order": "free", "tracks":
		[{"id": "embedded", "title": "埋め込み子", "kind": "composition",
			"layer": 1, "start": 0.0, "end": 24.0, "source_in": 0.0, "shot": child}]})
	# Alt+ダブルクリックと同じ実子シーン遷移をセットアップに使う。
	board._navigation.enter(board, board.shot.tracks[0])
	board._show_aux_bars(true)
	await _settle()
	board._timeline.set_scale_level(22, 0.0)
	board._timeline.scroll_to_time(OFFSET)
	board.seek(AT)
	board._timeline_scroll.scroll_vertical = 0
	await _settle()
	var view: ScrollContainer = board._timeline_scroll
	var add := board.find_child("StoryShortTextAdd", true, false) as Button
	var document: Dictionary = board._navigation.document(board.shot)
	var before_parent := document.duplicate(true)
	var before_shot: Dictionary = board.shot.duplicate(true)
	var before_axis := _axis(board)
	var before_index: int = board.selected
	var before_history: Dictionary = board.get_edit_history().duplicate(true)
	var before_vertical: int = view.scroll_vertical
	var end_index: int = board.shot.tracks.size() - 1
	var landing := {"id": "predicted_new", "kind": "text", "source": "", "layer": Layers.LAYER_HARD_MAX - 1,
		"start": AT, "end": AT + Board.SHORT_TEXT_LENGTH, "properties": {"text": "テキスト"}, "keys": {}}
	var expanded: Dictionary = before_parent.duplicate(true)
	expanded.tracks[0].shot.tracks.append(landing)
	Layers.sort(expanded.tracks[0].shot)
	var expected_problem := Composition.replacement_problem(expanded, {}, {})
	if board._navigation.parents.size() != 1 or is_same(document, board.shot) or end_index != 510 \
			or board.shot.tracks[end_index].id != "existing_hard_last" \
			or not Composition.replacement_problem(before_parent, {}, {}).is_empty() \
			or expected_problem != "トラック「embedded」：入れ子を含めたトラックは512本までです。" \
			or Board._append_track_layer(board.shot, landing) != Layers.LAYER_HARD_MAX - 1 \
			or before_vertical != 0 or _full_row(board, end_index) or add == null or not _click(add):
		return {"hold": "composition limit, normal button and occupied hidden hard-max band required",
			"problem": expected_problem, "end_index": end_index, "old_offset": before_vertical}
	await _settle()
	var status: String = board._track_status.text
	var after_vertical: int = view.scroll_vertical
	if status != expected_problem or not board._track_status.visible or int(board._last_placed) != end_index \
			or board.shot != before_shot or document != before_parent or board.selected != before_index \
			or board.get_edit_history() != before_history or _axis(board) != before_axis:
		return {"hold": "the add must reach genuine 513/512 rollback; no edits, selection or time change",
			"problem": status, "expected": expected_problem, "temporary_index": board._last_placed}
	var prior_band_revealed := after_vertical > before_vertical and _full_row(board, end_index)
	if after_vertical != before_vertical and not prior_band_revealed:
		return {"hold": "vertical position changed for an unrelated reason"}
	return {"rollback_red": prior_band_revealed, "before_vertical": before_vertical, "after_vertical": after_vertical,
		"problem": status, "selected_unchanged": true, "parent_child_history_exact": true,
		"prior_band_id": board.shot.tracks[end_index].id}


func _run() -> void:
	if AudioServer.get_driver_name() != "Dummy":
		print("TEXT1259_HOLD require Dummy audio")
		quit(3)
		return
	root.mode = Window.MODE_WINDOWED
	root.gui_embed_subwindows = true
	root.size = Vector2i(1366, 768)
	root.content_scale_size = root.size
	var fit: Node = root.get_node_or_null("ScreenFit")
	if fit != null and root.size_changed.is_connected(fit.fit):
		root.size_changed.disconnect(fit.fit)
	var board := Board.new()
	root.add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	await _settle()
	var outside := await _observe(board, false)
	var visible: Dictionary = {} if outside.has("hold") else await _observe(board, true)
	var rejected: Dictionary = {} if outside.has("hold") or visible.has("hold") else await _rejected_add(board)
	var owner := board.get_instance_id()
	board.free()
	await _settle()
	if outside.has("hold") or visible.has("hold") or rejected.has("hold") or is_instance_id_valid(owner):
		print("TEXT1259_HOLD ", JSON.stringify({"outside": outside, "visible": visible, "rejected": rejected}))
		quit(3)
		return
	var old_red: bool = outside.red == OFFSCREEN_RED and visible.red == ""
	print("TEXT1259_RESULT ", JSON.stringify({"outside": outside, "already_visible": visible, "old_red": old_red, "rejected": rejected,
		"physical_input": false, "saved": false, "retired": true}))
	quit(1 if old_red else (2 if rejected.rollback_red else 0))
