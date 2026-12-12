# レイヤー名のクリックと並べ替えを確認する。
extends SceneTree

const Board := preload("res://scripts/strategy/cutscene_editor.gd")
var failed := 0
var passed := 0


# ウィンドウ初期化を待つ。
func _initialize() -> void:
	_run.call_deferred()


# 分割と描画を待つ。
func _settle() -> void:
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw


# 全項目を集計する。
func _check(ok: bool, label: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		print("失敗 ", label)


var board := Board.new()
var line: Control


# 段名の中央に実際のウィンドウ経由で入力する。
func _send(layer: int, down: bool, alt := false) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.position = line.get_global_transform_with_canvas() * Vector2(48, line.HEADER + (layer - 0.5) * line.ROW)
	e.global_position = e.position
	e.pressed = down
	e.alt_pressed = alt
	root.push_input(e, true)


func _move(layer: int) -> void:
	var e := InputEventMouseMotion.new()
	e.position = line.get_global_transform_with_canvas() * Vector2(48, line.HEADER + (layer - 0.5) * line.ROW)
	e.global_position = e.position
	e.button_mask = MOUSE_BUTTON_MASK_LEFT
	root.push_input(e, true)


# 二段目に時間の異なる二本を置く。段ごとの入れ替えと帯単体の移動を区別する。
func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(1920, 1080)
	await _settle()
	root.add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	board.edit_shot({"duration": 8.0, "layer_order": "free", "tracks": [
		{"id": "first", "kind": "text", "layer": 1, "start": 4.0, "end": 6.0, "properties": {"text": "一"}},
		{"id": "a", "kind": "text", "layer": 2, "start": 0.0, "end": 2.0, "properties": {"text": "二"}},
		{"id": "b", "kind": "text", "layer": 2, "start": 3.0, "end": 5.0, "properties": {"text": "後半"}},
		{"id": "third", "kind": "text", "layer": 3, "start": 2.0, "end": 3.0, "properties": {"text": "三"}},
		{"id": "fourth", "kind": "text", "layer": 4, "start": 5.0, "end": 7.0, "properties": {"text": "四"}}]})
	line = board._timeline
	board.select_track(1)
	board.seek(1.0)
	await _settle()
	var original := board.shot.duplicate(true)
	var history: int = board.get_edit_history().position
	_send(2, true)
	_check(not board._canvas._pose.texts.is_empty(), "押した時点では表示を維持")
	_send(2, false)
	_check(board._canvas._pose.texts.is_empty() and board._preview_hidden_ids == {"a": true, "b": true}, "離した時点で段ごと非表示")
	_send(2, true)
	_send(2, false)
	_check(board._preview_hidden_ids.is_empty() and not board._canvas._pose.texts.is_empty(), "再表示")
	_send(2, true, true)
	_send(2, false, true)
	_check(board._preview_hidden_ids == {"first": true, "third": true, "fourth": true}, "Altで他の段を隠す")
	_send(2, true, true)
	_send(2, false, true)
	_check(board._preview_hidden_ids.is_empty(), "Altで再表示")
	_send(2, true)
	_move(4)
	await _settle()
	_check(line.rows[3].members == [1, 2] and line.rows[1].members == [3] and line.rows[2].members == [4], "ドラッグ中に間の段が詰まる")
	_check(board.shot == original and board.get_edit_history().position == history, "ドラッグ中に作品を書き換えない")
	var image := root.get_texture().get_image()
	var at := line.get_global_transform_with_canvas() * Vector2(line.pixel(1.5), line.HEADER + line.ROW * 3.5 + 7)
	var color := image.get_pixelv(Vector2i(at))
	_check(color.b > color.r + 0.25, "四段目に仮の帯を描画")
	var capture := OS.get_environment("VAHREN_BAND_CAPTURE")
	if not capture.is_empty():
		image.save_png(capture)
	var cancel := InputEventKey.new()
	cancel.keycode = KEY_ESCAPE
	cancel.pressed = true
	root.push_input(cancel, true)
	_send(4, false)
	_check(line.rows[1].members == [1, 2] and board.shot == original, "Escで並べ替えを取り消す")
	_send(2, true)
	_move(4)
	_send(4, false)
	_check(board.shot.tracks.map(func(t: Dictionary): return t.id) == ["first", "third", "fourth", "a", "b"], "確定後の並び")
	_check(board._current().id == "a" and board._preview_hidden_ids.is_empty(), "選択と表示を維持")
	_check(board.get_edit_history().position == history + 1 and board.undo_edit() and board.shot == original, "取り消し一回で復元")
	board.shot.tracks[3].locked = true
	var locked := board.shot.duplicate(true)
	_send(2, true)
	_move(4)
	_check(line.rows[1].members == [1, 2], "施錠をまたぐ並べ替えは仮表示しない")
	_send(4, false)
	_check(board.shot == locked and board._preview_hidden_ids.is_empty(), "移動できなくても表示を切り替えない")
	_send(2, true)
	_send(2, false)
	_send(2, true, true)
	_send(2, false, true)
	_check(board._preview_hidden_ids == {"first": true, "third": true, "fourth": true}, "Alt操作では押した段自身を再表示")
	board.free()
	print("段名の操作 成功 %d 失敗 %d" % [passed, failed])
	quit(int(failed > 0))
