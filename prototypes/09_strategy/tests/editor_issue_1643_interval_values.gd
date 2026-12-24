# 区間の左右を実画面から別々に編集する。
extends "res://tests/editor_issue_1642_inspector_time.gd"

# #1644（#2459）：X欄は舞台の中央が0の表示。保存値＝欄の値＋中央。
const CENTER_X := Board.Cuts.STAGE_SIZE.x * 0.5


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.has("--x-interval-handoff-only") or args.has("--x-interval-boundary-only"):
		await _handoff_run(args.has("--x-interval-boundary-only"))
		print("区間の左右入力 成功 %d 件、失敗 %d 件" % [passed, failed])
		quit(int(failed > 0))
		return
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(1920, 1080)
	await _settle()
	var board := Board.new()
	root.add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	board.edit_shot({"duration": 8.0, "layer_order": "free", "tracks": []})
	board.add_short_text()
	board._current().keys = {"x": [[0.0, 257.87, "linear"], [1.0, 400.18, "out"], [2.0, 550.0, "linear"]]}
	board.edit_shot(board.shot.duplicate(true))
	board.select_track(0)
	board.seek(0.4)
	var panel := board._inspector
	await _settle()
	var split := board.find_child("StoryColumnSplit", true, false) as SplitContainer
	split.split_offset += int(panel.size.x) - 316
	await _settle()
	var path := OS.get_environment("VAHREN_BAND_CAPTURE")
	for extent: Vector2i in [Vector2i(1920, 1080), Vector2i(1366, 768)]:
		root.size = extent
		await _settle()
		board.seek(0.4)
		await _settle()
		var offset := panel.global_position
		var slider: SpinBox = board._property_rows.x.input
		var left: SpinBox = slider.pair.get_child(0)
		var right: SpinBox = slider.pair.get_child(1)
		print(extent, " ", left.bar.global_position - offset, " ", right.bar.global_position - offset, " ", left.bar.size, " ", right.bar.size)
		_check(left.bar.global_position - offset == Vector2(108, 98) and left.bar.size == Vector2(90, 22), "左欄の寸法")
		_check(right.bar.global_position - offset == Vector2(200, 98) and right.bar.size == Vector2(90, 22), "右欄の寸法")
		_check(not slider.strip.visible and board._property_rows.y.input.strip.visible, "固定値と区間の切替")
		_check(is_equal_approx(left.value, 257.87 - CENTER_X) and is_equal_approx(right.value, 400.18 - CENTER_X), "最初の区間")
		if extent.x == 1920:
			var frame := root.get_texture().get_image()
			var colors := PackedInt32Array()
			for x in [108, 109, 110, 111, 197, 198, 199, 200, 286, 287, 288, 289]:
				colors.append(frame.get_pixel(int(offset.x) + x, int(offset.y) + 100).r8)
			_check(colors == PackedInt32Array([144, 144, 96, 144, 96, 56, 56, 96, 144, 96, 144, 144]), "実機の左右の線と中央の隙間")
			if not path.is_empty():
				frame.save_png(path)
		board.seek(1.0)
		_check(is_equal_approx(left.value, 400.18 - CENTER_X) and right.value == 550 - CENTER_X, "中間点から次の区間")
		board.seek(2.0)
		_check(is_equal_approx(left.value, 400.18 - CENTER_X) and right.value == 550 - CENTER_X, "最後の区間")
		board.seek(2.1)
		_check(not left.editable and not right.editable, "帯の外では編集不可")
		board.seek(0.4)
		for side in 2:
			await _settle()
			var point := panel.global_position + Vector2(153 + 92 * side, 109)
			var before := board.shot.duplicate(true)
			var expected := before.duplicate(true)
			expected.tracks[0].keys.x[side][1] += 120.0
			await _drag_end(point, 12.0)
			if extent.x == 1920 and not path.is_empty():
				root.get_texture().get_image().save_png(path.get_basename() + "-%d.png" % side)
			print("キー ", board._current().keys.x)
			var actual: float = board._current().keys.x[side][1]
			_check(absf(actual - expected.tracks[0].keys.x[side][1]) < 0.000001, "ドラッグ量")
			expected.tracks[0].keys.x[side][1] = actual
			_check(board.shot == expected and is_equal_approx(board.time, 0.4), "片端だけを変更 " + str(side))
			_check(board.undo_edit() and board.shot == before, "ドラッグを一度で戻す")
			await _settle()
		await _drag_end(panel.global_position + Vector2(153, 109), 12.0, true)
		_check(is_equal_approx(board._current().keys.x[0][1], 269.87), "Shiftで微調整")
		_check(board.undo_edit(), "微調整を取り消す")
		await _settle()
		var prior := board.shot.duplicate(true)
		await _click(panel.global_position + Vector2(245, 109))
		var end: SpinBox = board._property_rows.x.input.pair.get_child(1)
		_check(end.get_line_edit().has_focus(), "右欄の直接入力")
		end.get_line_edit().text = "377.25"
		_send_key(KEY_ENTER)
		await _settle()
		var edited := prior.duplicate(true)
		edited.tracks[0].keys.x[1][1] = 377.25 + CENTER_X
		_check(board.shot == edited, "右端だけ入力")
		_check(board.undo_edit() and board.shot == prior, "直接入力を戻す")
		await _settle()
		await _click(panel.global_position + Vector2(153, 109))
		board.seek(1.2)
		_send_key(KEY_ESCAPE)
		await _settle()
		var start: SpinBox = board._property_rows.x.input.pair.get_child(0)
		_check(start.key_time == 1.0 and is_equal_approx(start.value, 400.18 - CENTER_X) and board.shot == prior, "取消後に区間を再同期")
	board.free()
	await _handoff_run()
	print("区間の値 成功 %d 件、失敗 %d 件" % [passed, failed])
	quit(int(failed > 0))


func _drag_end(point: Vector2, distance: float, fine := false) -> void:
	for down in [true, false]:
		var click := InputEventMouseButton.new()
		click.position = point if down else point + Vector2(distance, 0)
		click.global_position = click.position
		click.button_index = MOUSE_BUTTON_LEFT
		click.shift_pressed = fine
		click.pressed = down
		root.push_input(click, true)
		if down:
			for part in [0.5, 1.0]:
				var motion := InputEventMouseMotion.new()
				motion.position = point + Vector2(distance * part, 0)
				motion.global_position = motion.position
				motion.shift_pressed = fine
				motion.relative = Vector2(distance * 0.5, 0)
				motion.button_mask = MOUSE_BUTTON_MASK_LEFT
				root.push_input(motion, true)
		await process_frame
	await _settle()


func _send_key(code: Key) -> void:
	for down in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.pressed = down
		root.push_input(event, true)


# 以下は #1643 の同じX行の連続入力。合成イベントと論理寸法を試験し、実画素は既存の試験が担当する。
var _handoff_board: Board
var _handoff_checked := 0
var _handoff_control_fail := 0
var _handoff_want := 0
var _handoff_gaps := 0
var _handoff_cases := 0

func _handoff_settle() -> void:
	for i in 5:
		await process_frame

func _handoff_test(ok: bool, label: String, defect := false) -> void:
	if defect:
		_handoff_want += 1
		if not ok:
			_handoff_gaps += 1
			print("GAP ", label)
	else:
		_handoff_checked += 1
		if not ok:
			_handoff_control_fail += 1
			print("FAIL ", label)

func _handoff_endpoint(which: int) -> SpinBox:
	return _handoff_board._property_rows.x.input.pair.get_child(which)

func _handoff_send_key(code: Key, ctrl := false, utf := 0) -> void:
	for down in [true, false]:
		var key := InputEventKey.new()
		key.keycode = code
		key.ctrl_pressed = ctrl
		key.unicode = utf if down else 0
		key.pressed = down
		root.push_input(key, true)

func _handoff_type(text: String) -> void:
	_handoff_send_key(KEY_A, true)
	for i in text.length():
		_handoff_send_key(KEY_NONE, false, text.unicode_at(i))

func _handoff_press(point: Vector2) -> void:
	for down in [true, false]:
		var e := InputEventMouseButton.new()
		e.position = point
		e.global_position = point
		e.pressed = down
		e.button_index = MOUSE_BUTTON_LEFT
		root.push_input(e, true)

func _handoff_shot() -> Dictionary:
	return {"duration":8.0, "layer_order":"free","tracks":[
		{"id":"circle","kind":Board.Cuts.FRAME_CLIP,"figure":{"type":"円","rounded":false},"layer":1,
			"start":0.0,"end":8.0,"properties":{"x":960.0,"y":450.0,"scale":1.0},
			"keys":{"x":[[0.0,257.87,"linear"],[1.0,400.18,"linear"],[2.0,550.0,"linear"]]}},
		{"id":"other","kind":Board.Cuts.FRAME_CLIP,"figure":{"type":"四角形","rounded":false},"layer":2,
			"start":0.0,"end":8.0,"properties":{"x":320.0,"y":650.0,"scale":1.0}}
	]}

func _handoff_assert_model(before: Dictionary, first_side: int, first_text: String, second_text: String,
		first_count: int, second_count: int, label: String, defect := false) -> void:
	var expected := before.duplicate(true)
	if first_count > 0:
		expected.tracks[0].keys.x[first_side][1] = first_text.to_float() + CENTER_X
	if second_count > 0:
		expected.tracks[0].keys.x[1-first_side][1] = second_text.to_float() + CENTER_X
	var model := _handoff_board.shot.duplicate(true)
	if second_count > 0:
		model.tracks[0].keys.x[1-first_side][1] = snappedf(float(model.tracks[0].keys.x[1-first_side][1]), 0.01)
	if first_count > 0:
		model.tracks[0].keys.x[first_side][1] = snappedf(float(model.tracks[0].keys.x[first_side][1]), 0.01)
	_handoff_test(model == expected and _handoff_board.time == 0.4 and _handoff_board._current().id == "circle", label + " only correct endpoint / clock / selection", defect)
	var history := _handoff_board.get_edit_history()
	_handoff_test(history.position == first_count + second_count and history.labels.size() == first_count + second_count,
		label + " history count", defect)

func _handoff_one(extent: Vector2i, side: int, mode: String) -> void:
	var label := "%s %s %s" % [extent, "L->R" if side == 0 else "R->L", mode]
	var defect := mode == "switch"
	_handoff_board.edit_shot(_handoff_shot())
	_handoff_board.select_track(0)
	_handoff_board.seek(0.4)
	_handoff_board._open_property_details("y" if mode == "other_detail" else "x", false)
	await _handoff_settle()
	var initial := _handoff_board.shot.duplicate(true)
	var old_first := _handoff_endpoint(side)
	var old_second := _handoff_endpoint(1-side)
	var a := old_first.get("bar") as Control
	var b := old_second.get("bar") as Control
	_handoff_test(Board.Cuts.validate(initial).is_empty() and _handoff_board.get_edit_history().position == 0
		and a.is_visible_in_tree() and b.is_visible_in_tree(), label + " scene and editable paired controls")
	_handoff_press(a.get_global_rect().get_center())
	await _handoff_settle()
	_handoff_test(old_first.get_line_edit().has_focus(), label + " first keyboard focus")
	var first_text := "321.25" if side == 0 else "377.25"
	if mode == "invalid":
		first_text = "1/0"
	_handoff_type(first_text)
	_handoff_test(old_first.get_line_edit().text == first_text, label + " first text entered by synthetic keys")
	if mode == "enter":
		_handoff_send_key(KEY_ENTER)
		await _handoff_settle()
	if mode == "escape":
		_handoff_send_key(KEY_ESCAPE)
		await _handoff_settle()
	var expected_first := 0 if mode in ["escape", "invalid"] else 1
	var second_now := _handoff_endpoint(1-side)
	b = second_now.get("bar") as Control
	var focus_target := b.get_global_rect().get_center()
	var old_target := second_now.get_instance_id()
	_handoff_press(focus_target)
	var immediate := is_instance_valid(second_now) and second_now.get_line_edit().has_focus()
	await _handoff_settle()
	var new_target := _handoff_endpoint(1-side)
	var has_focus := new_target.get_line_edit().has_focus()
	var new_id := new_target.get_instance_id()
	var second_text := "459.75" if side == 0 else "299.75"
	_handoff_assert_model(initial, side, first_text, second_text, expected_first, 0, label + " first commit")
	print("FOCUS ",label," immediate=",immediate," stable=",has_focus," recreated=",old_target!=new_id,
		" values=",_handoff_board._current().keys.x," history=",_handoff_board.get_edit_history())
	_handoff_test(has_focus, label + " one click retains second input focus", defect)
	if has_focus:
		_handoff_type(second_text)
		_handoff_test(new_target.get_line_edit().text == second_text, label + " second text entered", defect)
		_handoff_send_key(KEY_ENTER)
		await _handoff_settle()
	_handoff_assert_model(initial, side, first_text, second_text, expected_first, 1, label + " second commit", defect)
	# 旧版でも最初だけが記録された状態を正常に1回のUndoで戻せるかを分ける。
	var actual_undos: int = _handoff_board.get_edit_history().position
	var intermediate := initial.duplicate(true)
	if actual_undos == 2:
		intermediate.tracks[0].keys.x[side][1] = first_text.to_float() + CENTER_X
	for n in actual_undos:
		_handoff_test(_handoff_board.undo_edit(), label + " Undo " + str(n+1))
		if n == 0 and actual_undos == 2:
			var after_undo := _handoff_board.get_edit_history()
			_handoff_test(_handoff_board.shot == intermediate and after_undo.position == 1 and after_undo.labels.size() == 2,
				label + " 1回目のUndoは第2入力だけを戻す")
	_handoff_test(_handoff_board.shot == initial and _handoff_board.get_edit_history().position == 0, label + " exact original restored")
	for n in actual_undos:
		_handoff_test(_handoff_board.redo_edit(), label + " Redo " + str(n+1))
		if n == 0 and actual_undos == 2:
			var after_redo := _handoff_board.get_edit_history()
			_handoff_test(_handoff_board.shot == intermediate and after_redo.position == 1 and after_redo.labels.size() == 2,
				label + " 1回目のRedoは第1入力だけを復元")
	if not has_focus and defect:
		_handoff_assert_model(initial, side, first_text, second_text, expected_first, 0, label + " original one-edit redo")
	else:
		_handoff_assert_model(initial, side, first_text, second_text, expected_first, 1, label + " current two-edit redo")
	_handoff_cases += 1

func _handoff_run(boundary_only := false) -> void:
	root.mode = Window.MODE_WINDOWED
	root.gui_embed_subwindows = true
	root.size = Vector2i(1920,1080)
	await _handoff_settle()
	_handoff_board = Board.new()
	root.add_child(_handoff_board)
	_handoff_board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	await _handoff_settle()
	for extent: Vector2i in [Vector2i(1920,1080), Vector2i(1366,768)]:
		root.size = extent
		await _handoff_settle()
		if not boundary_only:
			for side in [0,1]:
				for mode in ["switch","enter","escape","invalid","other_detail"]:
					await _handoff_one(extent,side,mode)
			await _handoff_outside(extent)
		for first_side in [0, 1]:
			await _handoff_cross_interval(extent, first_side, true)
			await _handoff_cross_interval(extent, first_side, false)
	_handoff_board.free()
	print("左右連続入力: ケース=", _handoff_cases, " 対照=", _handoff_checked - _handoff_control_fail, "/", _handoff_checked,
		" 修正対象=", _handoff_want - _handoff_gaps, "/", _handoff_want, " 合成入力")
	passed += _handoff_checked - _handoff_control_fail + _handoff_want - _handoff_gaps
	failed += _handoff_control_fail + _handoff_gaps



# 別のコントロールや帯に移ったときは、焦点を奪わず古い行へ書き戻さない。
func _handoff_outside(extent: Vector2i) -> void:
	var label := "%s 別コントロール" % [extent]
	_handoff_board.edit_shot(_handoff_shot())
	_handoff_board.select_track(0)
	_handoff_board.seek(0.4)
	_handoff_board._open_property_details("x", false)
	await _handoff_settle()
	var initial := _handoff_board.shot.duplicate(true)
	var target := LineEdit.new()
	target.position = Vector2(18, 12)
	target.size = Vector2(180, 26)
	root.add_child(target)
	var field := _handoff_endpoint(0)
	var control: Control = field.bar
	_handoff_press(control.get_global_rect().get_center())
	await _handoff_settle()
	_handoff_test(field.get_line_edit().has_focus(), label + " 開始欄へ入力")
	_handoff_type("321.25")
	_handoff_press(target.get_global_rect().get_center())
	await _handoff_settle()
	_handoff_test(target.has_focus(), label + " 通常の焦点へ移る")
	_handoff_type("654")
	_handoff_test(target.text == "654", label + " 別欄で入力")
	_handoff_assert_model(initial, 0, "321.25", "", 1, 0, label)
	target.free()
	# 新しい帯に切り替えた時点で、先のX欄への遅延更新を捨てる。
	_handoff_board.edit_shot(_handoff_shot())
	_handoff_board.select_track(0)
	_handoff_board.seek(0.4)
	_handoff_board._open_property_details("x", false)
	await _handoff_settle()
	initial = _handoff_board.shot.duplicate(true)
	var first: Control = _handoff_endpoint(0).bar
	var second: Control = _handoff_endpoint(1).bar
	_handoff_press(first.get_global_rect().get_center())
	await _handoff_settle()
	_handoff_type("321.25")
	_handoff_press(second.get_global_rect().get_center())
	await _handoff_settle()
	_handoff_test(_handoff_board.get_edit_history().position == 1, label + " 切替前に最初の確定")
	_handoff_board.select_track(1)
	await _handoff_settle()
	_handoff_test(_handoff_board._current().id == "other"
		and _handoff_board._current() == initial.tracks[1], label + " 別帯と値を保持")
	_handoff_test(_handoff_board.get_edit_history().position == 1
		and is_equal_approx(float(_handoff_board.shot.tracks[0].keys.x[0][1]), 321.25 + CENTER_X),
		label + " 旧行の確定は一件のみ")


# 再生位置が別の補間区間へ移れば、旧欄の入力は旧キーにだけ書き、手渡しの保護は行わない。
func _handoff_cross_interval(extent: Vector2i, first_side: int, nonlinear_first: bool) -> void:
	var doc := _handoff_shot()
	doc.tracks[0].keys.x[0][2] = "in" if nonlinear_first else "linear"
	doc.tracks[0].keys.x[1][2] = "linear" if nonlinear_first else "in"
	_handoff_board.edit_shot(doc)
	_handoff_board.select_track(0)
	_handoff_board.seek(0.4)
	_handoff_board._open_property_details("x", false)
	await _handoff_settle()
	var label := "%s 跨ぐ %s→%s 側%d" % [extent, doc.tracks[0].keys.x[0][2], doc.tracks[0].keys.x[1][2], first_side]
	var initial := _handoff_board.shot.duplicate(true)
	var first := _handoff_endpoint(first_side)
	var start_key_time: float = first.key_time
	var first_bar: Control = first.bar
	_handoff_press(first_bar.get_global_rect().get_center())
	await _handoff_settle()
	_handoff_test(first.get_line_edit().has_focus(), label + " 旧欄の入力開始")
	var new_value := "321.25" if first_side == 0 else "377.25"
	_handoff_type(new_value)
	_handoff_test(first.get_line_edit().text == new_value, label + " 旧欄の未確定文字")
	_handoff_board.seek(1.25)
	await _handoff_settle()
	_handoff_test(first.key_time == start_key_time and is_equal_approx(_handoff_board.time, 1.25),
		label + " 旧入力のキー時刻は固定")
	var other := _handoff_endpoint(1 - first_side)
	var old_id := other.get_instance_id()
	var other_bar: Control = other.bar
	_handoff_press(other_bar.get_global_rect().get_center())
	await _handoff_settle()
	var rebuilt := _handoff_endpoint(1 - first_side)
	_handoff_test(rebuilt.get_instance_id() != old_id and not rebuilt.get_line_edit().has_focus(),
		label + " 別区間への移動では従来の詳細更新", true)
	var expected := initial.duplicate(true)
	expected.tracks[0].keys.x[first_side][1] = new_value.to_float() + CENTER_X
	_handoff_test(_handoff_board.shot == expected and _handoff_board.get_edit_history().position == 1
		and is_equal_approx(_handoff_board.time, 1.25), label + " 凍結した旧キーだけを確定")
	_handoff_test(_handoff_board.undo_edit() and _handoff_board.shot == initial, label + " 一度で取り消し")
