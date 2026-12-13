# タイムラインで複数の帯を切り取り、削除、複製する試験。
# キー選択と土台の参照がある場面でも同じ入力経路を通す。
extends SceneTree

const Board := preload("res://scripts/strategy/cutscene_editor.gd")

var _passed := 0
var _failed := 0


# 画面が入力を受け取れるまで待つ。
func _initialize() -> void:
	_run.call_deferred()


# 終端が異なる二本と、操作対象外の一本を用意する。
func _run() -> void:
	root.size = Vector2i(1920, 1080)
	var board := Board.new()
	root.add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	board.edit_shot({"duration": 10.0, "layer_order": "free", "tracks": [
		{"id": "first", "kind": "text", "layer": 1, "start": 1.0, "end": 3.0,
			"properties": {"text": "前"}, "keys": {"x": [[0.5, 300.0]]}},
		{"id": "second", "kind": "text", "layer": 2, "start": 2.0, "end": 4.0,
			"properties": {"text": "後"}},
		{"id": "keep", "kind": "text", "layer": 3, "start": 0.0, "end": 9.0,
			"properties": {"text": "残す"}},
	]})
	await process_frame
	await process_frame
	_commands(board)
	_reference(board)
	_all_bands(board)
	_emitter(board)
	board.free()
	print("帯の編集操作　成功 %d、失敗 %d" % [_passed, _failed])
	quit(int(_failed > 0))


# 最後に選んだ帯よりも遅く終わる帯を含めて操作する。
func _commands(board: Board) -> void:
	board._timeline.grab_focus()
	board._select_band(2, false)
	_press(KEY_C)
	var saved := board._band_clipboard.duplicate(true)
	board._select_band(1, false)
	board._select_band(0, true)
	var before := board.shot.duplicate(true)
	board._select_key_range(1.4, 1.6, false)
	_check(board._key_selection.size() == 1, "キーを選択")
	for code: Key in [KEY_D, KEY_X, KEY_DELETE]:
		_press(code)
		_check(board.shot == before, "キー選択中は帯を変更しない %s" % OS.get_keycode_string(code))
	board._select_band(1, false)
	board._select_band(0, true)
	_press(KEY_D)
	var copies: Array = board.shot.tracks.filter(func(t): return t.id in board._band_selection)
	_check(board.shot.tracks.size() == 5 and copies.size() == 2 and copies[0].start == 1.0
		and copies[1].start == 2.0 and copies[0].layer == 4 and copies[1].layer == 5, "元の時刻を保ち、使用中の三段目を避けて複製分を選択")
	_check(saved.size() == 1 and board._band_clipboard == saved and board._last_copy_was_bands,
		"複製しても複写内容を保持")
	_history(board, before, "複製")
	_press(KEY_Z)
	_press(KEY_DELETE)
	_check(board.shot.tracks == [before.tracks[2]] and board._band_selection.is_empty()
		and board._current().is_empty(), "選んだ二本を削除し、残った帯は選択しない")
	_press(KEY_DELETE)
	_check(board.shot.tracks == [before.tracks[2]], "連続削除でも対象外の帯を残す")
	_history(board, before, "削除")
	_press(KEY_Z)
	_press(KEY_X)
	_check(board.shot.tracks == [before.tracks[2]] and board._band_clipboard.size() == 2,
		"二本まとめて切り取り")
	_history(board, before, "切り取り")
	board.seek(5.0)
	_press(KEY_V)
	var pasted: Array = board.shot.tracks.filter(func(t): return t.id != "keep")
	_check(pasted.size() == 2 and pasted[0].start == 5.0 and pasted[1].start == 6.0
		and pasted[0].get("keys", {}).get("x") == [[0.5, 300.0]], "切り取った二本をキーごと貼り付け")


# 土台だけを抜くと残る帯の参照が切れるため、複写内容も変更しない。
func _reference(board: Board) -> void:
	var base := {"kind": "portrait", "id": "base", "layer": 1, "source": "base.png",
		"start": 0.0, "end": 2.0, "properties": {}}
	var clip := base.duplicate(true)
	clip.merge({"id": "top", "layer": 2, "clip_base": "base"}, true)
	board.edit_shot({"duration": 6.0, "tracks": [base, clip]})
	board._timeline.grab_focus()
	board._select_band(1, false)
	_press(KEY_C)
	var saved := board._band_clipboard.duplicate(true)
	board._select_band(0, false)
	var before := board.shot.duplicate(true)
	_press(KEY_X)
	_check(board.shot == before and saved.size() == 1 and board._band_clipboard == saved,
		"土台の切り取り失敗時は元の帯と複写内容を保持")
	_press(KEY_DELETE)
	_check(board.shot == before, "参照されている土台の削除を防ぐ")


# 最後の二本を一度に外したあとも、同じタイムラインから戻せる。
func _all_bands(board: Board) -> void:
	board._select_band(1, true)
	var original := board.shot.duplicate(true)
	_press(KEY_X)
	_check(board.shot.tracks.is_empty(), "土台とクリッピングをまとめて切り取る")
	board.seek(3.0)
	_press(KEY_V)
	_check(board.shot.tracks.size() == 2 and board.shot.tracks[1].clip_base == board.shot.tracks[0].id
		and board.shot.tracks[0].start == 3.0, "空の場面に関係を保って貼り付ける")
	_press(KEY_Z)
	_press(KEY_Z)
	_check(board.shot == original, "貼り付けと切り取りを個別に戻す")
	board._select_display(1)
	_press(KEY_DELETE)
	_check(board.shot == original, "項目表示では帯を削除しない")
	board._select_display(0)
	var edit := LineEdit.new()
	board.add_child(edit)
	edit.grab_focus()
	_press(KEY_DELETE)
	_check(edit.has_focus() and board.shot == original, "文字入力中は帯を削除しない")
	edit.free()


# 発生元だけを消すとパーティクルの描画位置を復元できなくなる。
func _emitter(board: Board) -> void:
	board.edit_shot({"duration": 2.0, "tracks": [
		{"id": "torch", "kind": "portrait", "start": 0.0, "end": 2.0, "source": "torch.json"},
		{"id": "mist", "kind": "particle", "start": 0.0, "end": 2.0,
			"emitter": Board.Cuts.EMITTER_DEFAULT.duplicate(true),
			"bone_emitter": {"portrait": "torch", "bone": "tip", "offset": [3, 2]}}]})
	board._timeline.grab_focus()
	board._select_band(0, false)
	var before := board.shot.duplicate(true)
	var saved := board._band_clipboard.duplicate(true)
	_press(KEY_X)
	_check(board.shot == before and board._band_clipboard == saved, "粒子の発生元だけを切り取らない")
	if board.shot != before:
		return
	_press(KEY_DELETE)
	_check(board.shot == before, "粒子の発生元だけを削除しない")
	board._select_band(1, true)
	_press(KEY_DELETE)
	_check(board.shot.tracks.is_empty(), "粒子と発生元をまとめて削除できる")


# 一回の操作で組全体を戻し、再適用できることを確認する。
func _history(board: Board, before: Dictionary, label: String) -> void:
	var after := board.shot.duplicate(true)
	_press(KEY_Z)
	_check(board.shot == before and board._band_selection == {"first": true, "second": true},
		label + "を一度で取り消して選択を復元")
	_press(KEY_Y)
	_check(board.shot == after, label + "を一度でやり直す")


# Delete 以外は Ctrl を押しながら入力する。
func _press(code: Key) -> void:
	var event := InputEventKey.new()
	event.ctrl_pressed = code != KEY_DELETE
	event.keycode = code
	event.pressed = true
	root.push_input(event, true)
	event.pressed = false
	root.push_input(event, true)


# 条件ごとに失敗を表示する。
func _check(ok: bool, label: String) -> void:
	if ok:
		_passed += 1
	else:
		_failed += 1
		printerr("失敗　" + label)
