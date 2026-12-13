# タイムラインの帯のコピーと貼り付け。
extends SceneTree

const Board := preload("res://scripts/strategy/cutscene_editor.gd")


var _passed := 0
var _failed := 0


# ウィンドウの配置ができてから、試験の入力を送る。
func _initialize() -> void:
	_run.call_deferred()


# 二本の帯と、移動先に残す字幕を同じ演出に載せる。
func _run() -> void:
	root.size = Vector2i(1920, 1080)
	var board := Board.new()
	root.add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	board.edit_shot({"duration": 7.0, "layer_order": "free", "tracks": [
		{"id": "first", "kind": "text", "layer": 1, "start": 1.0, "end": 3.0,
			"properties": {"text": "最初の字幕"}, "keys": {"x": [[0.5, 300.0]]}},
		{"id": "second", "kind": "text", "layer": 2, "start": 2.0, "end": 4.0,
			"properties": {"text": "次の字幕"}},
		{"id": "fixed", "kind": "text", "layer": 2, "start": 4.0, "end": 7.0,
			"locked": true, "properties": {"text": "固定の字幕"}},
	]})
	var split: VSplitContainer = board.find_child("StoryTimelineSplit", true, false)
	split.split_offset = -270
	await process_frame
	await process_frame
	await _exercise(board)
	board.free()
	print("選んだ帯をまとめて複写　成功 %d、失敗 %d" % [_passed, _failed])
	quit(int(_failed > 0))


# 段の名前とショートカットで複数帯を複写する。
func _exercise(board: Board) -> void:
	var timeline: Control = board._timeline
	# 貼り付けの起点を一段目に置いてから、Ctrlで二段分を明示する。
	var first := _point(timeline, 1, timeline.pixel(2.0))
	_button(timeline, first, true)
	_button(timeline, first, false)
	_click_label(timeline, 2, true)
	_click_label(timeline, 1, true)
	var selection := {"first": true, "second": true}
	if not _check(board._band_selection == selection and board._current().id == "first",
			"帯を選んでからCtrlと段名で二本を選択する"):
		return
	_click_label(timeline, 1, true)
	_check(board._current().get("id") == "first" and board._command_band_ids() == selection, "段名を再指定しても設定対象と選択を維持")
	_click_label(timeline, 1, true)
	board.seek(3.0)
	var original := board.shot.duplicate(true)
	_ctrl(KEY_C)
	_check(board.shot == original, "コピーだけでは変更なし")
	_ctrl(KEY_V)
	await process_frame
	if not _check(board.shot.tracks.size() == 5, "2本を複製"):
		return
	var copies: Array = board.shot.tracks.filter(func(t): return t.id in board._band_selection)
	if not _check(copies.size() == 2, "貼り付けた2本を選択"):
		return
	_check(copies[0].start == 6.0 and copies[1].start == 7.0 and board.shot.duration == 9.0,
		"固定帯を避けて全体を延長")
	_check(copies[0].keys.x == [[0.5, 300.0]] and copies[0].layer == 1 and copies[1].layer == 2, "キーと段を維持")
	var after := board.shot.duplicate(true)
	_ctrl(KEY_Z)
	_check(board.shot == original and board._band_selection == selection, "一度で元に戻す")
	_ctrl(KEY_Y)
	_check(board.shot == after, "一度でやり直す")
	board.seek(7.5)
	_check(board._canvas._pose.texts.size() == 2, "下見で両方表示")
	if not OS.get_environment("VAHREN_BAND_CAPTURE").is_empty():
		await RenderingServer.frame_post_draw
		_check(root.get_texture().get_image().save_png(OS.get_environment("VAHREN_BAND_CAPTURE")) == OK, "描画記録")
	board.edit_shot({"duration": 12.0, "tracks": []})
	board.seek(1.0)
	timeline.grab_focus()
	_ctrl(KEY_V)
	if _check(board.shot.tracks.size() == 2, "別の場面に貼れる"):
		_check(board.shot.tracks[0].start == 1.0 and board.shot.tracks[1].start == 2.0, "再生位置からの差を維持")
		board.select_track(0)
		timeline.grab_focus()
		_ctrl(KEY_C)
		board.seek(6.0)
		_ctrl(KEY_V)
		_check(board.shot.tracks.size() == 4, "連続貼り付け")
		await process_frame
		board._select_key_range(1.4, 1.6, false)
		_ctrl(KEY_C)
		_check(not board._last_copy_was_bands and board._key_clipboard.size() == 1, "キー選択時はキーを複写")
		var body := _point(timeline, 2, timeline.pixel(2.5))
		_button(timeline, body, true)
		_button(timeline, body, false)
		_ctrl(KEY_C)
		_check(board._last_copy_was_bands and board._band_clipboard.size() == 1, "帯本体をクリックして単独複写")
		board.seek(10.0)
		_ctrl(KEY_V)
		_check(board.shot.tracks.size() == 5, "単独で貼り付け")
	var split := Board.Cuts.split_track(original, 0, 2.0, "right")
	var pieces := Board.BandClipboard.capture(split.shot, {"first": true, "right": true})
	var result := Board.BandClipboard.paste(split.shot, pieces, 4.0)
	if _check(result.problem.is_empty(), "分割した両方を複製"):
		var parts: Array = result.shot.tracks.filter(func(t): return t.id in result.ids)
		_check(parts[0].split_group == parts[1].split_group and parts[0].split_group != "first"
			and parts[1].key_start == 4.0, "新しい分割グループとキーの起点")


	var base := {"kind": "portrait", "id": "base", "layer": 1, "source": "base.png",
		"start": 0.0, "end": 2.0, "properties": {}}
	var clip := base.duplicate(true)
	clip.merge({"id": "top", "layer": 2, "clip_base": "base"}, true)
	var stack := {"duration": 6.0, "tracks": [base, clip]}
	var child := Board.BandClipboard.capture(stack, {"top": true})
	_check(not Board.BandClipboard.paste(stack, child, 3.0, false).problem.is_empty(),
		"別の場面に同じIDの土台があっても無断で接続しない")
	var pair := Board.BandClipboard.capture(stack, {"base": true, "top": true})
	var pasted := Board.BandClipboard.paste(stack, pair, 3.0)
	_check(pasted.problem.is_empty() and pasted.shot.tracks[3].clip_base == pasted.shot.tracks[2].id,
		"複写した土台を参照する " + pasted.problem)


func _ctrl(code: Key) -> void:
	var event := InputEventKey.new()
	event.ctrl_pressed = true
	event.keycode = code
	event.pressed = true
	root.push_input(event, true)
	event.pressed = false
	root.push_input(event, true)


# 描画される段の中心を入力先にする。
func _point(timeline: Control, layer: int, x: float) -> Vector2:
	return Vector2(x, timeline.HEADER + (timeline.layer_slot(layer) + 0.5) * timeline.ROW)


# 帯本体から選び、追加時はCtrlと段名を使う。
func _click_label(timeline: Control, layer: int, add: bool) -> void:
	var position := _point(timeline, layer, 48.0 if add else timeline.pixel(3.0))
	_button(timeline, position, true, add)
	_button(timeline, position, false, add)


# 時間軸の座標をウィンドウの座標へ変えてクリックを送る。
func _button(timeline: Control, position: Vector2, pressed: bool, add := false) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.position = timeline.get_global_transform_with_canvas() * position
	event.global_position = event.position
	event.pressed = pressed
	event.ctrl_pressed = add
	root.push_input(event, true)


# 失敗した条件を記録し、残りの試験を続ける。
func _check(ok: bool, label: String) -> bool:
	if ok:
		_passed += 1
	else:
		_failed += 1
		printerr("失敗　" + label)
	return ok
