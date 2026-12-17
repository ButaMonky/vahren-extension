extends "res://tests/editor_issue_1642_inspector_time.gd"

var board: Board
var cases := 0
var source_template: Dictionary
var nominal := 0
var rejected := 0
var focus_gaps := 0
var reached_transfers := 0

func _run() -> void:
	root.gui_embed_subwindows = true
	root.mode = Window.MODE_WINDOWED
	var fit := root.get_node_or_null("ScreenFit")
	if fit != null and root.size_changed.is_connected(fit.fit):
		root.size_changed.disconnect(fit.fit)
	board = Board.new()
	root.add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	board.edit_shot({"duration": 8.0, "layer_order": "free", "tracks": []})
	board.add_short_text()
	source_template = board.shot.duplicate(true)
	source_template.tracks[0].id = "fixed"
	source_template.tracks[0].start = 0.0
	source_template.tracks[0].end = 4.0
	source_template.tracks[0].keys = {}
	source_template.tracks[0].properties.x = 960.0
	source_template.tracks[0].properties.y = 540.0
	var dimensions := [Vector2i(1366,768)] if OS.get_cmdline_user_args().has("--small-continuation") else ([Vector2i(1920,1080)] if OS.get_cmdline_user_args().has("--large-continuation") else [Vector2i(1920,1080),Vector2i(1366,768)])
	for extent: Vector2i in dimensions:
		root.size = extent
		root.content_scale_size = extent
		await tick()
		for mode: String in ["forward_changed", "reverse_changed", "forward_same", "reverse_same", "invalid_tab", "chosen_focus", "keyed_peer", "enter", "escape", "popup_escape"]:
			await run_case(mode, extent)
	board.free()
	print("FIXED_NUMERIC_CASES ",cases," control ",nominal," control_fail ",rejected," forward_reverse_focus_gap ",focus_gaps," transfers ",reached_transfers)
	print("固定 X/Y の Tab 入力 成功 %d 件、失敗 %d 件" % [nominal + reached_transfers, rejected + focus_gaps])
	quit(int(rejected + focus_gaps > 0))

func run_case(mode: String, extent: Vector2i) -> void:
	cases += 1
	var tag := "%dx%d:%s" % [extent.x, extent.y, mode]
	var reverse := mode.begins_with("reverse")
	var dest_prop := "x" if reverse else "y"
	var source_prop := "y" if reverse else "x"
	var case_doc := source_template.duplicate(true)
	if mode == "keyed_peer":
		case_doc.tracks[0].keys.y = [[0.0, 540.0, "linear"], [1.0, 550.0, "linear"]]
	board.edit_shot(case_doc)
	board.select_track(0)
	board.seek(0.55)
	await tick()
	var source: SpinBox = board._property_rows[source_prop].input
	var dest: SpinBox = board._property_rows[dest_prop].input
	var edit: LineEdit = source.get_line_edit()
	var initial_dst: int = dest.get_line_edit().get_instance_id()
	var before: Dictionary = board.shot.duplicate(true)
	var prior_pos: int = board.get_edit_history().position
	report(source.editable and not source.endpoint and (mode == "keyed_peer" or (dest.editable and not dest.endpoint)),tag,"right input type and initial eligibility")
	click(source.bar.get_global_rect().get_center(),MOUSE_BUTTON_LEFT)
	await tick()
	if not report(root.gui_get_focus_owner() == edit and source.editing,tag,"physical-style Viewport click reached real source"):
		return
	var typed := str(source.value) if mode.ends_with("_same") else ("1+" if mode == "invalid_tab" else "12.5")
	type_number(typed)
	await tick()
	report(edit.text == typed and board.shot == before and board.get_edit_history().position == prior_pos,tag,"input draft real text; no history yet")
	if mode == "popup_escape":
		var menu := edit.get_menu()
		click(edit.get_global_rect().get_center(), MOUSE_BUTTON_RIGHT)
		await tick()
		print("FIXED_POPUP ",tag," menu=",menu.visible," focus=", focus_label()," draft=",edit.text," unchanged=",board.shot==before)
		report(menu.visible and menu.get_item_index(1625) >= 0 and board.shot == before,tag,"real LineEdit context menu is open without committing")
		if menu.visible:
			touch_key(KEY_ESCAPE)
			await tick()
			report(not menu.visible and board.shot == before and board.get_edit_history().position == prior_pos,tag,"Escape from menu no mutation")
		return
	var sentinel: LineEdit
	if mode == "chosen_focus":
		sentinel = LineEdit.new()
		sentinel.position = Vector2(180,24)
		sentinel.size = Vector2(120,24)
		root.add_child(sentinel)
		edit.focus_exited.connect(func(): sentinel.grab_focus(), CONNECT_ONE_SHOT)
	var changed := mode not in ["escape", "forward_same", "reverse_same", "invalid_tab"]
	var stored := board._panel_input(board._current(), source_prop, float(typed))
	var expected_transfer := mode.begins_with("forward") or reverse or mode == "invalid_tab"
	if expected_transfer or mode in ["keyed_peer", "chosen_focus"]:
		touch_key(KEY_TAB,reverse)
	else:
		touch_key(KEY_ESCAPE if mode=="escape" else KEY_ENTER)
	await tick()
	var after := before.duplicate(true)
	if changed:
		after.tracks[0].properties[source_prop] = stored
	report(board.shot==after and board.get_edit_history().position==prior_pos+int(changed),tag,"entire shot + one history only for a real commit")
	report(is_equal_approx(board.time,0.55) and board._current().id=="fixed",tag,"object selection and time retained")
	var title := focus_label()
	# A successful edit of the current channel can replace the whole detail area.
	# Measure the live inspector field, not the previous node which can be freed.
	var live_dest: SpinBox = board._property_rows[dest_prop].input
	var dst: LineEdit = live_dest.get_line_edit()
	var hover: bool = root.gui_get_focus_owner()==dst and bool(live_dest.get("editing"))
	if expected_transfer:
		if not hover:
			focus_gaps += 1
		print("FIXED_TAB ",tag," focus=",title," reached=",hover," expected=",dest_prop," rebuilt=",initial_dst!=dst.get_instance_id()," model=",board.shot==after)
		if hover:
			reached_transfers += 1
			type_number("18.5")
			await tick()
			report(dst.text=="18.5" and board.shot==after,tag,"second field receives keys without a mouse click")
			if changed:
				var next := after.duplicate(true)
				next.tracks[0].properties[dest_prop] = board._panel_input(board._current(),dest_prop,18.5)
				touch_key(KEY_ENTER)
				await tick()
				report(board.shot==next and board.get_edit_history().position==prior_pos+2,tag,"the second Enter adds one distinct history entry")
				report(board.undo_edit() and board.shot==after and board.get_edit_history().position==prior_pos+1,tag,"first Undo returns to first commit only")
				report(board.undo_edit() and board.shot==before and board.get_edit_history().position==prior_pos,tag,"second Undo returns to original")
				report(board.redo_edit() and board.shot==after and board.get_edit_history().position==prior_pos+1,tag,"first Redo returns to first commit only")
				report(board.redo_edit() and board.shot==next and board.get_edit_history().position==prior_pos+2,tag,"second Redo restores second value")
				return
			touch_key(KEY_ESCAPE)
			await tick()
			report(board.shot == after and board.get_edit_history().position==prior_pos,tag,"second field Escape does not change the model")
	if mode == "chosen_focus":
		report(root.gui_get_focus_owner()==sentinel,tag,"an input explicitly focused during source release is not overridden")
		sentinel.free()
	if mode == "keyed_peer":
		report(not hover and board._current().keys.y == before.tracks[0].keys.y,tag,"a keyed destination does not gain direct input or change keys")
	if changed:
		report(board.undo_edit() and board.shot==before and board.get_edit_history().position==prior_pos,tag,"Undo once shows original full model")
		report(board.redo_edit() and board.shot==after and board.get_edit_history().position==prior_pos+1,tag,"Redo once shows actual commit")

func type_number(typed: String) -> void:
	touch_key(KEY_A, false, 0, true)
	for ch in typed:
		var u := ch.unicode_at(0)
		touch_key(u if u >= 48 and u <= 57 else (KEY_PLUS if ch == "+" else KEY_PERIOD), false, u)


func focus_label() -> String:
	var c: Control = root.gui_get_focus_owner()
	if not is_instance_valid(c):
		return "<none>"
	var p := c.get_parent()
	var a := p.get_parent() if p != null else null
	return "%s/%s/%s[%s]" % [a.name if a != null else "-", p.name if p != null else "-", c.name, c.text if c is Button else str(c.get_class())]

func click(pos: Vector2, which: MouseButton) -> void:
	var m := InputEventMouseMotion.new()
	m.position = pos
	m.global_position = pos
	root.push_input(m,true)
	for press in [true,false]:
		var e := InputEventMouseButton.new()
		e.position = pos
		e.global_position = pos
		e.button_index = which
		e.pressed = press
		e.button_mask = (MOUSE_BUTTON_MASK_LEFT if which==MOUSE_BUTTON_LEFT else MOUSE_BUTTON_MASK_RIGHT) if press else 0
		root.push_input(e,true)

func touch_key(code: Key, shift := false, printable := 0, ctrl := false)->void:
	for pressing in [true,false]:
		var e := InputEventKey.new()
		e.keycode = code
		e.pressed = pressing
		e.unicode = printable
		e.shift_pressed = shift
		e.ctrl_pressed = ctrl
		root.push_input(e,true)

func tick() -> void:
	for _i in 4:
		await process_frame

func report(ok: bool, tag: String, detail: String) -> bool:
	if ok:
		nominal += 1
	else:
		rejected += 1
		print("FIXED_CONDITION_FAIL ",tag," ",detail," focus=",focus_label())
	return ok
