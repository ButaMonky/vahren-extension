# 展開した帯でキーをつかみ、Esc前後と通常の確定・履歴を比較する。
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
			"keys": {"x": [[0.5, 100], [2.5, 300]]}},
		{"id": "locked", "kind": "text", "start": 1.0, "end": 5.0, "locked": true,
			"properties": {"text": "別の帯"}, "keys": {"x": [[0.5, 500]]}},
	]})
	await process_frame
	await process_frame
	await _exercise(board)
	board.free()
	print("演出のキー移動をEscで取消：成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed > 0))


func _exercise(board: Board) -> void:
	board._show_aux_bars(true)
	var timeline: Control = board._timeline
	var header := Vector2(10.0, timeline.HEADER + 0.5 * timeline.ROW)
	_button(timeline, header, true, MOUSE_BUTTON_RIGHT)
	_button(timeline, header, false, MOUSE_BUTTON_RIGHT)
	var menu := root.find_child("StoryLayerMenu", true, false) as PopupMenu
	if not _check_menu(menu):
		return
	await process_frame
	var row := -1
	for slot in range(timeline.rows.size()):
		var entry: Dictionary = timeline.rows.at(slot)
		if entry.track == 0 and entry.prop == "x":
			row = slot
			break
	if not _check(row >= 0, "字幕の帯を開いてX座標のキー行を表示する"):
		return
	var y: float = timeline.HEADER + (row + 0.5) * timeline.ROW
	var grab := Vector2(timeline.pixel(1.5), y)
	var drop := Vector2(timeline.pixel(2.25), y)
	var original := board.shot.duplicate(true)
	var history: int = board.get_edit_history().labels.size()
	_button(timeline, grab, true)
	_move(timeline, drop)
	_check(timeline.has_focus() and timeline._drag_key_x >= 0.0 and board.selected_key == 0,
		"展開行の最初のキーをつかんで移動を始める")
	_check(board.shot == original and board.get_edit_history().labels.size() == history,
		"ドラッグ中は台本と履歴が変わらない")
	var selection := board._key_selection.duplicate(true)
	var playhead := board.time
	_escape(timeline)
	_check(timeline._drag_key_x < 0.0, "Escでキーのドラッグが直ちに終了する")
	_move(timeline, drop + Vector2(15.0, 0.0))
	_button(timeline, drop, false)
	_check(board.shot == original and board.get_edit_history().labels.size() == history,
		"Escの後でマウスを離しても全帯の台本と履歴が一致する")
	_check(board._key_selection == selection and is_equal_approx(board.time, playhead),
		"選んだキーと再生位置を保つ")

	# Escを使った直後の普通のドラッグも確定する。
	_button(timeline, grab, true)
	_move(timeline, drop)
	_button(timeline, drop, false)
	var expected := original.duplicate(true)
	expected.tracks[0].keys.x[0][0] = 1.25
	_check(board.shot == expected and board.get_edit_history().labels.size() == history + 1,
		"次のドラッグはキーの時刻だけを動かし、履歴が一件増える")
	_check(board.undo_edit() and board.shot == original, "一回のUndoで確定前に戻る")
	_check(board.redo_edit() and board.shot == expected, "一回のRedoで確定したキー移動に戻る")


func _button(timeline: Control, position: Vector2, pressed: bool, which := MOUSE_BUTTON_LEFT) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = which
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


# 見出しのメニューから設定項目を開く。
func _check_menu(menu: PopupMenu) -> bool:
	if menu != null and menu.visible:
		for i in menu.item_count:
			if menu.get_item_text(i) == "設定項目を開く" and not menu.is_item_disabled(i):
				menu.id_pressed.emit(menu.get_item_id(i))
				menu.hide()
				return true
		menu.hide()
	_check(false, "設定項目を開く操作が見つからない")
	return false
