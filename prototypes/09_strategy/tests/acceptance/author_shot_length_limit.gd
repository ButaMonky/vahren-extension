# #1192：普通の長さ欄へ数値を確定し、既存の保護と、理由からの移動を同じ素材で調べる。
extends SceneTree

const Board := preload("res://scripts/strategy/cutscene_editor.gd")
const AT := 1.25
const REQUEST := 4.0

func _initialize() -> void:
	_run.call_deferred()


func _settle() -> void:
	for _frame in 3:
		await process_frame


func _text_band(id: String, title: String, layer: int, end: float, locked := false) -> Dictionary:
	return {"id": id, "name": title, "kind": "text", "source": "", "layer": layer,
		"start": 1.0, "end": end, "keys": {}, "properties": {"text": title}, "locked": locked}


func _click(control: Control, local: Vector2) -> bool:
	if control == null or not control.is_visible_in_tree() or control.get_viewport() != root:
		return false
	var point := control.get_global_transform_with_canvas() * local
	if not root.get_visible_rect().has_point(point):
		return false
	for down: bool in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.position = point
		ev.global_position = point
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
		ev.pressed = down
		root.push_input(ev, true)
	return true


func _submit(field: SpinBox, value: float) -> bool:
	if field == null or not field.is_visible_in_tree():
		return false
	var line := field.get_line_edit()
	if not _click(line, Vector2(line.size.x * 0.3, line.size.y * 0.5)):
		return false
	await _settle()
	if root.gui_get_focus_owner() != line or not line.is_editing():
		return false
	# 数字は直接用意するが、確定は実ウィンドウ入力経路（ソフト合成）を通す。
	line.text = "%.2f" % value
	for down: bool in [true, false]:
		var ev := InputEventKey.new()
		ev.keycode = KEY_ENTER
		ev.pressed = down
		root.push_input(ev, true)
	await _settle()
	return true


func _band_visible(board: Board, index: int) -> bool:
	var line := board._timeline
	if index < 0 or index >= line._band_slots.size():
		return false
	var top := float(line.HEADER) + float(line._band_slots[index]) * line.row_height
	var view: ScrollContainer = board._timeline_scroll
	return top >= float(view.scroll_vertical) + line.HEADER \
		and top + line.row_height <= float(view.scroll_vertical) + view.size.y


func _model_matches(before: Dictionary, board: Board, new_length: float) -> bool:
	var expected := before.duplicate(true)
	expected.duration = new_length
	return board.shot == expected


func _normal_case(board: Board, mode: String) -> Dictionary:
	var bands: Array[Dictionary] = [_text_band("short", "早い字幕", 1, 7.0)]
	var marks: Array[Dictionary] = [{"name": "欄外のメモ", "kind": "memo", "time": 11.25}]
	if mode in ["band", "tie"]:
		# 原因の段を、縦スクロールが必要な位置へ置く。
		for i in range(2, 38):
			bands.append(_text_band("fill_%d" % i, "先に終わる字幕", i, 7.0))
		bands.append(_text_band("tail", "遅い字幕", 38, 8.0, mode == "band"))
	if mode in ["wait", "tie", "pass"]:
		marks.append({"name": "離れた待ち", "kind": "stop", "time": 8.0})
	if mode == "pass":
		marks.append({"name": "通過点", "kind": "label", "time": 9.0})
	board.edit_shot({"duration": 10.0, "tracks": bands, "markers": marks, "layer_order": "free"})
	board.select_track(-1)
	if mode == "band":
		board._preview_hidden_ids["tail"] = true
		board._refresh_track_preview()
	await _settle()
	board._timeline.set_scale_level(22, 0.0)
	board._timeline.scroll_to_time(0.5)
	board.seek(AT)
	board._timeline_scroll.scroll_vertical = 0
	await _settle()
	var field := board.find_child("StoryShotLength", true, false) as SpinBox
	var limit := 9.0 if mode == "pass" else 8.0
	var before: Dictionary = board.shot.duplicate(true)
	var history: int = board.get_edit_history().position
	var first_left: float = board._timeline._view_start
	var target_band := -1
	var target_mark := -1
	for i in board.shot.tracks.size():
		if board.shot.tracks[i].id == "tail":
			target_band = i
	for i in board.shot.markers.size():
		if board.shot.markers[i].name == ("通過点" if mode == "pass" else "離れた待ち"):
			target_mark = i
	var expected_band := mode in ["band", "tie"]
	var expected_mark := mode != "band"
	var band_hidden := mode == "band"
	if not is_equal_approx(first_left, 0.5) or board._display != 0 or board.selected != -1 \
			or (target_mark >= 0) != expected_mark or (target_band >= 0) != expected_band \
			or (expected_band and _band_visible(board, target_band)):
		return {"hold": "ordinary settings and genuinely offscreen cause required"}
	if not (await _submit(field, REQUEST)):
		return {"hold": "ordinary numeric story length did not accept real viewport Enter"}
	if not _model_matches(before, board, limit) or not is_equal_approx(field.value, limit) \
			or not is_equal_approx(board.time, AT) or not is_equal_approx(board._timeline._view_start, first_left) \
			or board.get_edit_history().position != history + 1 or board._preview_hidden_ids.has("tail") != band_hidden:
		return {"hold": "existing clamp, original tracks/markers, view or one-step history changed"}
	var notice := board.find_child("StoryShotLengthNotice", true, false) as Label
	var jump := board.find_child("StoryShotLengthReveal", true, false) as Button
	if (notice == null) != (jump == null):
		return {"hold": "only one of the notice and cause action exists"}
	var missing := notice == null
	var detail := ""
	var hopped := false
	if not missing:
		detail = notice.text
		var field_row := field.get_parent()
		if not notice.is_visible_in_tree() or not jump.is_visible_in_tree() or jump.disabled \
				or notice.get_parent() != field_row.get_parent() or notice.get_index() != field_row.get_index() + 1 \
				or jump.get_parent() != notice.get_parent() or jump.get_index() != notice.get_index() + 1 \
				or not detail.contains("4.00") or not detail.contains("%.2f" % limit) \
				or detail.contains("遅い字幕") != expected_band or detail.contains("離れた待ち") != (mode in ["wait", "tie"]) \
				or detail.contains("通過点") != (mode == "pass") or detail.contains("欄外のメモ"):
			return {"hold": "a visible nearby reason must name only the actual limit(s)", "text": detail}
		if detail.contains("帯「遅い字幕」") != expected_band:
			return {"hold": "missing band type"}
		if (mode in ["wait", "tie"] and not detail.contains("クリック待ち")) \
				or (mode == "pass" and not detail.contains("再生を止めない目印")):
			return {"hold": "missing cause type", "text": detail}
		if not _click(jump, jump.size * 0.5):
			return {"hold": "the actual cause action is not available"}
		await _settle()
		var line := board._timeline
		hopped = is_equal_approx(board.time, limit) \
			and limit >= line._view_start and limit <= line._view_start + line._visible_duration() + 0.000001
		if not hopped or (expected_band and not _band_visible(board, target_band)) \
				or (expected_mark and board._marker_index != target_mark) \
				or not _model_matches(before, board, limit) or board.get_edit_history().position != history + 1 \
				or board._preview_hidden_ids.has("tail") != band_hidden:
			return {"hold": "cause action missed the mark/row or modified data, lock, preview, or history"}
	if mode == "wait":
		var legal := board.find_child("StoryShotLength", true, false) as SpinBox
		var visible_notice := board.find_child("StoryShotLengthNotice", true, false) as Label
		if not (await _submit(legal, 9.5)) or not is_equal_approx(legal.value, 9.5) \
				or not _model_matches(before, board, 9.5) or board.get_edit_history().position != history + 2 \
				or (not missing and (visible_notice == null or visible_notice.is_visible_in_tree())):
			return {"hold": "valid change must retain data and remove the previous notice"}
		if not board.undo_edit() or not _model_matches(before, board, limit):
			return {"hold": "valid edit failed ordinary Undo"}
	if not board.undo_edit() or board.shot != before or board.get_edit_history().position != history:
		return {"hold": "ordinary Undo failed to restore the exact original after checking the blocker"}
	await _settle()
	return {"mode": mode, "limit": limit, "missing_notice": missing, "detail": detail,
		"jump": hopped, "preserved_document_except_duration": true, "undo_exact": true}


func _run() -> void:
	if AudioServer.get_driver_name() != "Dummy":
		print("LENGTH1192_HOLD Dummy audio required")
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
	await _settle()
	var results: Array[Dictionary] = []
	for mode: String in ["band", "wait", "tie", "pass"]:
		var result := await _normal_case(board, mode)
		results.append(result)
		if result.has("hold"):
			break
	var owner := board.get_instance_id()
	board.free()
	await _settle()
	if results.size() != 4 or results.back().has("hold") or is_instance_id_valid(owner):
		print("LENGTH1192_HOLD ", JSON.stringify(results))
		quit(3)
		return
	var missing := 0
	for result: Dictionary in results:
		missing += int(result.missing_notice)
	if missing not in [0, 4]:
		print("LENGTH1192_HOLD partially present notice")
		quit(3)
		return
	print("LENGTH1192_RESULT ", JSON.stringify({"cases": results, "old_red": missing == 4,
		"synthetic_viewport_input": true, "physical_input": false, "saved": false, "retired": true}))
	quit(1 if missing == 4 else 0)
