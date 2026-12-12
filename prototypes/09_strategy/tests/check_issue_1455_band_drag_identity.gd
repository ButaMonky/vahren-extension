# 段を入れ替えてもドラッグ中の時刻変更が別の帯に入らないことを確かめる。
extends "res://tests/editor_cutscene_timeline_pointer.gd"

var _work: CutEditor
var _timeline: CutEditor.Timeline


func _run() -> void:
	root.size = Vector2i(1920, 1080)
	_work = CutEditor.new()
	root.add_child(_work)
	_work.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_timeline = _work._timeline
	await _check_blocked_drop()
	await _check_body()
	await _check_right_edge()
	await _check_cancel()
	await _check_unavailable_band()
	_work.free()
	print("段の入れ替え中の帯ドラッグ　成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed != 0))


# 置けない段へ離したとき、同じ行に移ってきた別の帯を動かさない。
func _check_blocked_drop() -> void:
	await _fixture()
	var before: Dictionary = _work.shot.duplicate(true)
	_start_then_swap(2.5)
	var swapped: Dictionary = _work.shot.duplicate(true)
	_release(3.5, 1)
	_check(_work.shot == swapped and int(_work.get_edit_history().position) == 1,
		"重なる段へ離しても別の帯の時刻と履歴を変えない")
	_check(_work.undo_edit() and _work.shot == before, "入れ替えは一回で取り消せる")


# つかんだ音声を新しい段で動かし、キーと素材の読み始めを維持する。
func _check_body() -> void:
	await _fixture()
	_start_then_swap(2.5)
	var swapped: Dictionary = _work.shot.duplicate(true)
	var other: Dictionary = swapped.tracks[0]
	_release(3.5, 2)
	var track: Dictionary = _work.shot.tracks[1]
	_check(track.id == "held" and track.layer == 2 and is_equal_approx(float(track.start), 2.0)
		and is_equal_approx(float(track.end), 5.0) and track.keys == swapped.tracks[1].keys
		and is_equal_approx(float(track.key_start), 1.5)
		and is_equal_approx(float(track.source_clock[0]), 1.5)
		and is_equal_approx(float(track.source_clock[1]), 0.25),
		"同じ音声の時間だけを動かし、キーと素材の相対位置を保つ")
	_check(_work.shot.tracks[0] == other, "段を入れ替えた相手の帯は変更しない")
	var after: Dictionary = _work.shot.duplicate(true)
	_check(int(_work.get_edit_history().position) == 2 and _work.undo_edit() and _work.shot == swapped
		and _work.redo_edit() and _work.shot == after, "横移動のUndo/Redoは段の入れ替えと別に一回ずつ")


# 端の調整でも、入れ替え後の元の行に落ちた帯へ対象が切り替わらない。
func _check_right_edge() -> void:
	await _fixture()
	_start_then_swap(4.0)
	var other: Dictionary = _work.shot.tracks[0].duplicate(true)
	_release(4.5, 1)
	var track: Dictionary = _work.shot.tracks[1]
	_check(track.id == "held" and is_equal_approx(float(track.end), 4.5)
		and _work.shot.tracks[0] == other, "つかんだ帯の右端だけを伸ばす")


# Escで取り消したドラッグは離しても再開せず、確定済みの段の履歴は残る。
func _check_cancel() -> void:
	await _fixture()
	_start_then_swap(2.5)
	var swapped: Dictionary = _work.shot.duplicate(true)
	var escape := InputEventKey.new()
	escape.keycode = KEY_ESCAPE
	escape.pressed = true
	_timeline._gui_input(escape)
	_release(3.5, 2)
	_check(_work.shot == swapped and int(_work.get_edit_history().position) == 1,
		"Escで帯のドラッグだけ取り消す")


# 別の操作で固定・削除された帯を、その後のマウス解放で変更しない。
func _check_unavailable_band() -> void:
	await _fixture()
	_mouse(Vector2(_timeline.pixel(2.5), _row(1)), true)
	_work._layer_action(0, 3)
	var locked: Dictionary = _work.shot.duplicate(true)
	_release(3.5, 1)
	_check(_work.shot == locked and int(_work.get_edit_history().position) == 1,
		"途中で固定した帯をドラッグで変更しない")

	await _fixture()
	_mouse(Vector2(_timeline.pixel(2.5), _row(1)), true)
	_work._remove_track_at(0)
	var removed: Dictionary = _work.shot.duplicate(true)
	_release(3.5, 2)
	_check(_work.shot == removed and int(_work.get_edit_history().position) == 1,
		"途中で削除した帯の配列位置に入った別の帯を変更しない")


# 互いに重なる二つの帯で、Ctrl＋下が実際に配列順を入れ替えるようにする。
func _fixture() -> void:
	_work.edit_shot({"duration": 8.0, "tracks": [
		{"id":"held", "kind":"audio", "layer":1, "start":1.0, "end":4.0,
			"key_start":0.5, "source_clock":[0.5,0.25], "keys":{"volume":[[0.5,0.5],[1.0,0.75]]}},
		{"id":"other", "kind":"text", "layer":2, "start":1.0, "end":4.0},
	]})
	await process_frame
	await process_frame


# 本番と同じ行選択・押下・ショートカットの順で入力する。
func _start_then_swap(at: float) -> void:
	var label := Vector2(160.0, _row(1))
	_mouse(label, true)
	_mouse(label, false)
	_mouse(Vector2(_timeline.pixel(at), _row(1)), true)
	var reorder := InputEventKey.new()
	reorder.keycode = KEY_DOWN
	reorder.ctrl_pressed = true
	reorder.pressed = true
	_timeline._gui_input(reorder)
	_check(_work.shot.tracks[0].id == "other" and _work.shot.tracks[1].id == "held"
		and int(_work.get_edit_history().position) == 1, "ドラッグの途中で選んだ帯の段を入れ替える")


# ポインターを動かし、目的の段でマウスを離す。
func _release(at: float, layer: int) -> void:
	var point := Vector2(_timeline.pixel(at), _row(layer))
	var motion := InputEventMouseMotion.new()
	motion.position = point
	motion.button_mask = MOUSE_BUTTON_MASK_LEFT
	_timeline._gui_input(motion)
	_mouse(point, false)


# 表示上の段の中央を使う。
func _row(layer: int) -> float:
	return _timeline.HEADER + (_timeline.layer_slot(layer) + 0.5) * _timeline.ROW


# 試験ではウィンドウやポインターを奪わず、通常のGUI入力処理へ送る。
func _mouse(point: Vector2, down: bool) -> void:
	var event := InputEventMouseButton.new()
	event.position = point
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = down
	_timeline._gui_input(event)
