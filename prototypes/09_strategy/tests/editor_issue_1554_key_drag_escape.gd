# 帯で既存のX座標キーと重なる中間点をつかみ、Esc前後と通常の確定・履歴を比較する。
extends SceneTree

const Board := preload("res://scripts/strategy/cutscene_editor.gd")
var passed := 0
var failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.size = Vector2i(1920, 1080)
	var board := Board.new()
	root.add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	board.edit_shot({"duration": 6.0, "tracks": [
		{"id": "letter", "kind": "text", "start": 1.0, "end": 5.0, "properties": {"text": "合図"},
			"midpoints": [0.5, 2.5], "keys": {"x": [[0.5, 100], [2.5, 300]]}},
		{"id": "locked", "kind": "text", "start": 1.0, "end": 5.0, "locked": true,
			"properties": {"text": "別の帯"}, "keys": {"x": [[0.5, 500]]}},
	]})
	await process_frame
	await process_frame
	await _exercise(board)
	board.free()
	print("演出の中間点移動をEscで取消：成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed > 0))


func _exercise(board: Board) -> void:
	board._show_aux_bars(true)
	var timeline: Control = board._timeline
	await process_frame
	var points: RefCounted = timeline._points
	var row: int = timeline.layer_slot(1)
	if not _check(timeline.rows.at(row).members.has(0), "先頭の段に字幕の帯がある"):
		return
	var y: float = timeline.HEADER + (row + 0.5) * timeline.row_height
	var grab := Vector2(timeline.pixel(1.5), y)
	var drop := Vector2(timeline.pixel(2.25), y)
	var original := board.shot.duplicate(true)
	var history: int = board.get_edit_history().labels.size()
	_button(timeline, grab, true)
	_move(timeline, drop)
	_check(timeline.has_focus() and points.dragging() and board.selected == 0
		and points.visible_times(board._current()) == [2.25, 3.5],
		"帯の最初の中間点だけを移動先に仮表示する")
	_check(board.shot == original and board.get_edit_history().labels.size() == history,
		"ドラッグ中は台本と履歴が変わらない")
	var selection := board._key_selection.duplicate(true)
	var playhead := board.time
	_escape(timeline)
	_check(not points.dragging() and points.visible_times(board._current()) == [1.5, 3.5],
		"Escで中間点のドラッグが直ちに終了し、元の位置に戻る")
	_move(timeline, drop + Vector2(15.0, 0.0))
	_button(timeline, drop, false)
	_check(board.shot == original and board.get_edit_history().labels.size() == history,
		"Escの後でマウスを離しても全帯の台本と履歴が一致する")
	_check(board.selected == 0 and board._key_selection == selection and is_equal_approx(board.time, playhead),
		"選んだ帯とキーの選択状態、再生位置を保つ")

	# Escを使った直後の普通のドラッグも確定する。
	_button(timeline, grab, true)
	_move(timeline, drop)
	_button(timeline, drop, false)
	var expected := original.duplicate(true)
	expected.tracks[0].midpoints[0] = 1.25
	_check(board.shot == expected and board.get_edit_history().labels.size() == history + 1,
		"次のドラッグはX座標キーを保って中間点だけを動かし、履歴が一件増える")
	_check(board.undo_edit() and board.shot == original, "一回のUndoで確定前に戻る")
	_check(board.redo_edit() and board.shot == expected, "一回のRedoで確定した中間点移動に戻る")


func _button(timeline: Control, position: Vector2, pressed: bool) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.position = timeline.get_global_transform_with_canvas() * position
	event.global_position = event.position
	event.pressed = pressed
	timeline.get_viewport().push_input(event, true)


func _move(timeline: Control, position: Vector2) -> void:
	var event := InputEventMouseMotion.new()
	event.position = timeline.get_global_transform_with_canvas() * position
	event.global_position = event.position
	event.button_mask = MOUSE_BUTTON_MASK_LEFT
	timeline.get_viewport().push_input(event, true)


func _escape(timeline: Control) -> void:
	var event := InputEventKey.new()
	event.pressed = true
	event.keycode = KEY_ESCAPE
	timeline.get_viewport().push_input(event, true)


func _check(ok: bool, label: String) -> bool:
	if ok:
		passed += 1
	else:
		failed += 1
		printerr("失敗　" + label)
	return ok
