# #1193：作者の［目印…］パネルから秒・コマ・種類を確定し、正しい拒否の理由だけが増えることを調べる。
extends SceneTree

const Board := preload("res://scripts/strategy/cutscene_editor.gd")
const EXPECTED := "2.000秒には『東門』のクリック待ちがあります"

func _initialize() -> void:
	_run.call_deferred()


func _settle() -> void:
	for _frame in 3:
		await process_frame


func _tap(control: Control, owner: Window) -> bool:
	if control == null or not control.is_visible_in_tree() or control.get_viewport() != owner:
		return false
	var point := control.get_global_transform_with_canvas() * (control.size * 0.5)
	if not owner.get_visible_rect().has_point(point):
		return false
	for down: bool in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.position = point
		ev.global_position = point
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
		ev.pressed = down
		owner.push_input(ev, true)
	return true


func _enter(owner: Window) -> void:
	for down: bool in [true, false]:
		var ev := InputEventKey.new()
		ev.keycode = KEY_ENTER
		ev.pressed = down
		owner.push_input(ev, true)


func _submit(field: SpinBox, owner: Window, number: String) -> bool:
	if not field.editable or not _tap(field.get_line_edit(), owner):
		return false
	var line := field.get_line_edit()
	await _settle()
	if owner.gui_get_focus_owner() != line or not line.is_editing():
		return false
	var submitted: Array[String] = []
	var changed: Array[float] = []
	var watch := func(value: float): changed.append(value)
	field.value_changed.connect(watch)
	line.text_submitted.connect(func(value: String): submitted.append(value), CONNECT_ONE_SHOT)
	line.text = number
	_enter(owner)
	await _settle()
	field.value_changed.disconnect(watch)
	return submitted.size() == 1 and submitted[0].begins_with(number) \
		and changed.size() == 1 and is_equal_approx(changed[0], number.to_float())


func _choose_stop(kind: OptionButton, owner: Window) -> Dictionary:
	if kind.selected != 0 or kind.disabled or not kind.is_visible_in_tree() or kind.get_viewport() != owner:
		return {"hold": "kind initial admission", "selected": kind.selected, "disabled": kind.disabled}
	# 位置入力とは別の証拠。標準コントロールをフォーカスし、同じ ui_accept で正規メニューを開く。
	kind.grab_focus()
	if owner.gui_get_focus_owner() != kind:
		return {"hold": "normal kind focus was not acquired"}
	var opened: Array[int] = []
	kind.pressed.connect(func(): opened.append(1), CONNECT_ONE_SHOT)
	_enter(owner)
	await _settle()
	var menu := kind.get_popup()
	var focus := Window.get_focused_window()
	var detail := {"owner_visible": owner.visible, "menu_visible": menu.visible, "embedded": menu.is_embedded(),
		"item_count": menu.item_count, "id": menu.get_item_id(1) if menu.item_count == 2 else -1,
		"focused_window": String(focus.name) if is_instance_valid(focus) else "",
		"focused_is_menu": focus == menu, "opener_presses": opened.duplicate()}
	if opened != [1] or not menu.visible or not menu.is_embedded() or menu.item_count != 2 \
			or menu.is_item_disabled(1) or menu.get_item_index(int(detail.id)) != 1:
		detail.hold = "kind popup or choice ID admission"
		return detail
	if focus != menu:
		menu.grab_focus()
		await _settle()
		focus = Window.get_focused_window()
	if focus != menu or not menu.visible:
		detail.hold = "kind popup could not acquire embedded keyboard focus"
		detail.focus_after = String(focus.name) if is_instance_valid(focus) else ""
		return detail
	var selected: Array[int] = []
	var picked: Array[int] = []
	var enters: Array[bool] = []
	kind.item_selected.connect(func(value: int): selected.append(value), CONNECT_ONE_SHOT)
	menu.index_pressed.connect(func(value: int): picked.append(value), CONNECT_ONE_SHOT)
	var observe_key := func(event: InputEvent):
		if event is InputEventKey and event.keycode == KEY_ENTER:
			enters.append(event.pressed)
	menu.window_input.connect(observe_key)
	menu.set_focused_item(1)
	if menu.get_focused_item() != 1:
		detail.hold = "kind popup did not focus exactly the click-wait row"
		return detail
	_enter(root)
	await _settle()
	menu.window_input.disconnect(observe_key)
	detail.menu_index = picked
	detail.selected_signal = selected
	detail.enters = enters
	detail.menu_visible_after = menu.visible
	detail.owner_visible_after = owner.visible
	if picked != [1] or selected != [1] or true not in enters:
		detail.hold = "kind popup input or actual selection signal"
	elif menu.visible or not owner.visible:
		detail.hold = "kind popup close or author panel visibility"
	return detail


func _active(board: Board) -> Dictionary:
	return {"time": board.time, "track": board.selected, "marker": board._marker_index,
		"history": board.get_edit_history().duplicate(true), "drag_notice": board._timeline._marker_stop_notice_at,
		"x": board._timeline._view_start, "zoom": board._timeline.scale_level()}


func _none_visible(notice: Label) -> bool:
	return notice == null or not notice.is_visible_in_tree()


func _reason(notice: Label, kind: OptionButton, seconds: SpinBox, owner: Window) -> Dictionary:
	if notice == null:
		return {"missing": true} if kind.tooltip_text == Board.TEXT_DUPLICATE_STOP else {"hold": "original duplicate guard did not report"}
	var row := seconds.get_parent()
	var near := notice.get_parent() == row.get_parent() or notice.get_parent().get_parent() == row.get_parent()
	var bounds := notice.get_global_transform_with_canvas() * Rect2(Vector2.ZERO, notice.size)
	if not near or notice.get_viewport() != owner or not notice.is_visible_in_tree() \
			or not owner.get_visible_rect().encloses(bounds) or not bounds.has_area() or not notice.text.contains(EXPECTED):
		return {"hold": "the evidence must be the full visible message near the same controls",
			"reason": notice.text, "visible": notice.is_visible_in_tree(), "bounds": str(bounds)}
	return {"missing": false, "reason": notice.text, "inside_popup": true}


func _exercise(board: Board, popup: PopupPanel) -> Dictionary:
	var seconds := popup.find_child("TimelineMarkerSeconds", true, false) as SpinBox
	var frames := popup.find_child("TimelineMarkerFrames", true, false) as SpinBox
	var kind := popup.find_child("TimelineMarkerKind", true, false) as OptionButton
	var notice := popup.find_child("TimelineMarkerNotice", true, false) as Label
	if seconds == null or frames == null or kind == null or not _none_visible(notice):
		return {"hold": "normal marker controls must start clear"}
	var initial := board.shot.duplicate(true)
	var history_start: int = board.get_edit_history().position
	var marks: Array[Dictionary] = []
	board._select_marker(1)
	await _settle()
	var refused := _active(board)
	if board._marker_index != 1 or not is_equal_approx(seconds.value, 4.0) or frames.value != 240.0:
		return {"hold": "West wait is not the selected ordinary marker"}
	for target: int in [0, 1]:
		var number := "2" if target == 0 else "120"
		if not (await _submit(seconds if target == 0 else frames, popup, number)):
			return {"hold": "number field did not admit ordinary Enter", "mode": target}
		if board.shot != initial or _active(board) != refused or seconds.value != 4.0 or frames.value != 240.0:
			return {"hold": "the rejected time altered markers, axes, selection, ruler notice, or history", "mode": target}
		var got := _reason(notice, kind, seconds, popup)
		if got.has("hold"):
			return got
		got.mode = "seconds" if target == 0 else "frames"
		marks.append(got)
	if not (await _submit(seconds, popup, "3")) or board.shot.markers[1].time != 3.0 \
			or board.shot.markers[0].time != 2.0 or board.get_edit_history().position != history_start + 1 \
			or not _none_visible(notice):
		return {"hold": "a legal 3-second edit must work and clear the old explanation"}
	board._select_marker(2)
	await _settle()
	if not (await _submit(seconds, popup, "2")) or board.shot.markers[2].time != 2.0 \
			or board.shot.markers[0].time != 2.0 or board.shot.markers[2].kind == "stop" \
			or kind.selected != 0 or board.get_edit_history().position != history_start + 2:
		return {"hold": "a normal marker may coexist with a wait at exactly the same time"}
	var shared := board.shot.duplicate(true)
	refused = _active(board)
	var kind_rejected := await _choose_stop(kind, popup)
	if kind_rejected.has("hold"):
		return {"hold": "type action admission", "type": kind_rejected,
			"time_contrasts": marks, "legal_move": true, "ordinary_same_time": true}
	if board.shot != shared or _active(board) != refused or kind.selected != 0 or seconds.value != 2.0:
		return {"hold": "changing to a duplicate wait must leave the normal marker and undo pointer untouched"}
	var got := _reason(notice, kind, seconds, popup)
	if got.has("hold"):
		return got
	got.mode = "kind"
	got.actual_input = kind_rejected
	marks.append(got)
	# 有効な移動と、空いた時刻でのクリック待ち化も同じ操作につなぐ。
	if not (await _submit(seconds, popup, "5")) or not _none_visible(notice):
		return {"hold": "legal position before accepting a wait at 5 seconds"}
	var kind_accepted := await _choose_stop(kind, popup)
	if kind_accepted.has("hold"):
		return {"hold": "valid type action admission", "type": kind_accepted}
	if kind.selected != 1 or board.shot.markers[2].get("kind") != "stop" \
			or board.shot.markers[2].time != 5.0 or board.get_edit_history().position != history_start + 4:
		return {"hold": "legal move and kind change failed to retain separate undo entries"}
	for i in range(4):
		if not board.undo_edit():
			return {"hold": "undo missing a normal edit", "step": i}
	if board.shot != initial or board.get_edit_history().position != history_start or not _none_visible(notice):
		return {"hold": "undo failed to restore the complete original shot"}
	return {"marks": marks, "original_and_axis_exact_on_rejection": true,
		"overlay_untouched": true, "legal_history": 4, "undo_exact": true, "coexisting_normal_marker": true, "accepted_type": kind_accepted}


func _run() -> void:
	if AudioServer.get_driver_name() != "Dummy":
		print("STOP1193_HOLD Dummy audio required")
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
	board.edit_shot({"duration": 10.0, "layer_order": "free",
		"tracks": [{"id": "guard", "kind": "text", "layer": 1, "source": "", "start": 1.0, "end": 8.0,
			"keys": {}, "properties": {"text": "水門"}}],
		"markers": [{"name": "東門", "time": 2.0, "kind": "stop"},
			{"name": "西門", "time": 4.0, "kind": "stop"}, {"name": "通過", "time": 6.0, "kind": "label"}]})
	board._show_aux_bars(true)
	await _settle()
	var opener := board.find_child("StoryMarkerOptions", true, false) as Button
	var popup := board.find_child("StoryMarkerOptionsPopup", true, false) as PopupPanel
	var result := {"hold": "ordinary marker popup did not open"}
	if popup != null and opener != null and opener.text == "目印…" and _tap(opener, root):
		await _settle()
		if popup.visible and popup.is_embedded():
			result = await _exercise(board, popup)
	var owner := board.get_instance_id()
	board.free()
	await _settle()
	if result.has("hold") or is_instance_id_valid(owner):
		print("STOP1193_HOLD ", JSON.stringify(result))
		quit(3)
		return
	var missing := 0
	for mark: Dictionary in result.marks:
		missing += int(mark.missing)
	if missing not in [0, 3]:
		print("STOP1193_HOLD some explanations missing")
		quit(3)
		return
	print("STOP1193_RESULT ", JSON.stringify({"result": result, "old_red": missing == 3,
		"viewports_used": true, "physical_input": false, "saved": false, "retired": true}))
	quit(1 if missing == 3 else 0)
