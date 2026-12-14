# 同じ組でつかんだ側だけが揃う字幕を、時間軸から伸縮する。
# 別の段の隣接帯とキーによる制限を画面と台本の両方で確かめる。
extends SceneTree

const Board := preload("res://scripts/strategy/cutscene_editor.gd")

var _passed := 0
var _failed := 0


# 画面の準備ができてから入力を送る。
func _initialize() -> void:
	_run.call_deferred()


# 先頭の帯に対し二段目は開始だけ、三段目は終了だけを揃える。
func _run() -> void:
	root.size = Vector2i(1920, 1080)
	var board := Board.new()
	root.add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	board.edit_shot({"duration": 8.0, "layer_order": "free", "tracks": [
		{"id": "main", "kind": "text", "layer": 1, "start": 2.0, "end": 6.0,
			"band_group": "a", "properties": {"text": "操作する字幕"}},
		{"id": "left", "kind": "text", "layer": 2, "start": 2.0, "end": 5.0,
			"band_group": "a", "properties": {"text": "開始が同じ"}},
		{"id": "right", "kind": "text", "layer": 3, "start": 3.0, "end": 6.0,
			"band_group": "a", "properties": {"text": "終了が同じ"}, "keys": {"x": [[2.0, 300.0]]}},
		{"id": "other", "kind": "text", "layer": 4, "start": 2.0, "end": 6.0,
			"band_group": "b", "properties": {"text": "別の組"}},
		{"id": "solo", "kind": "text", "layer": 5, "start": 2.0, "end": 6.0,
			"properties": {"text": "単独"}},
		{"id": "before", "kind": "text", "layer": 2, "start": 0.0, "end": 1.0,
			"properties": {"text": "直前の字幕"}},
	]})
	var split: VSplitContainer = board.find_child("StoryTimelineSplit", true, false)
	split.split_offset = -270
	await process_frame
	await process_frame
	await _exercise(board)
	await _boundaries(board)
	board.free()
	print("組で揃う端の伸縮　成功 %d、失敗 %d" % [_passed, _failed])
	quit(int(_failed > 0))


# 台本を丸ごと比べ、反対の端、別の組、隣の帯やキーへの副作用も検出する。
func _exercise(board: Board) -> void:
	var timeline: Control = board._timeline
	var original := board.shot.duplicate(true)
	var history_size: int = board.get_edit_history().labels.size()
	var left := _point(timeline, 1, timeline.pixel(2.0))
	var earlier := _point(timeline, 1, timeline.pixel(0.5))
	_button(timeline, left, true)
	_motion(timeline, earlier)
	await process_frame
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	var capture := OS.get_environment("VAHREN_BAND_CAPTURE")
	if not capture.is_empty():
		_check(image.save_png(capture) == OK, "開始の予告画面を保存する")
	_check(_guides(timeline, image, 2, 1.25, 0.75), "二段目の直前の字幕が終わる一秒から二本を予告する")
	_check(board.shot == original and board.get_edit_history().labels.size() == history_size,
		"予告中は台本も履歴も変わらない")
	var escape := InputEventKey.new()
	escape.pressed = true
	escape.keycode = KEY_ESCAPE
	root.push_input(escape, true)
	_button(timeline, earlier, false)
	_check(timeline._band_row < 0 and board.shot == original
		and board.get_edit_history().labels.size() == history_size, "Esc後に離しても確定しない")

	_drag(timeline, left, earlier)
	var expected := original.duplicate(true)
	for track: Dictionary in expected.tracks:
		if track.id in ["main", "left"]:
			track.start = 1.0
	_check(board.shot == expected and board.get_edit_history().labels.size() == history_size + 1,
		"同じ組で開始が揃う二本だけが一秒から始まり履歴は一件になる")
	_check(board.undo_edit() and board.shot == original, "一度で二本の開始を戻せる")
	_check(board.redo_edit() and board.shot == expected, "一度で二本の開始を復元できる")
	_check(board.undo_edit() and board.shot == original, "開始を元に戻して終了を試す")
	await process_frame

	var right := _point(timeline, 1, timeline.pixel(6.0))
	var shorter := _point(timeline, 1, timeline.pixel(4.0))
	_button(timeline, right, true)
	_motion(timeline, shorter)
	await process_frame
	await RenderingServer.frame_post_draw
	image = root.get_texture().get_image()
	_check(_guides(timeline, image, 3, 4.75, 5.25), "三段目の最後のキーがある五秒まで二本を予告する")
	_button(timeline, shorter, false)
	expected = original.duplicate(true)
	for track: Dictionary in expected.tracks:
		if track.id in ["main", "right"]:
			track.end = 5.0
	_check(board.shot == expected, "同じ組で終了が揃う二本だけをキーが残る五秒まで縮める")
	_check(board.undo_edit() and board.shot == original, "一度で二本の終了を戻せる")
	await process_frame

	_drag(timeline, _point(timeline, 5, timeline.pixel(6.0)), _point(timeline, 5, timeline.pixel(4.0)))
	_check(is_equal_approx(float(_track(board, "solo").end), 4.0)
		and _track(board, "main").end == 6.0, "単独の帯は同じ時刻で終わる組から独立して動く")
	var locked := original.duplicate(true)
	for track: Dictionary in locked.tracks:
		if track.id == "left":
			track.locked = true
	board.edit_shot(locked)
	await process_frame
	await process_frame
	var before := board.shot.duplicate(true)
	history_size = board.get_edit_history().labels.size()
	_drag(timeline, left, earlier)
	_check(board.shot == before and board.get_edit_history().labels.size() == history_size,
		"開始が揃う相手に鍵があると片方だけの変更や履歴を残さない")


# 差を取り直すと0.2秒をわずかに下回る境界と、切り取り済みのキーを確認する。
func _boundaries(board: Board) -> void:
	var t: Control = board._timeline
	var shot := {"duration": 4.0, "tracks": [
		{"id": "a", "kind": "text", "layer": 1, "band_group": "g", "start": 1.0, "end": 2.0,
			"properties": {"text": "一"}},
		{"id": "b", "kind": "text", "layer": 2, "band_group": "g", "start": 1.0, "end": 2.0,
			"properties": {"text": "二"}, "keys": {"x": [[0.2, 300.0]]}}]}
	board.edit_shot(shot.duplicate(true))
	await process_frame
	var a := _point(t, 1, t.pixel(1.0))
	var b := _point(t, 1, t.pixel(2.0))
	_drag(t, b, a)
	_check(is_equal_approx(board.shot.tracks[0].end, 1.2) and board.shot.tracks[1].end - 1.0 >= 0.2,
		"右端を小数キーまで縮めて確定する")
	board.edit_shot(shot.duplicate(true))
	_drag(t, a, b)
	_check(is_equal_approx(board.shot.tracks[0].start, 1.8) and 2.0 - board.shot.tracks[1].start >= 0.2,
		"左端を小数キーまで縮めて確定する")
	shot.tracks[1].key_start = 1.0
	shot.tracks[1].key_duration = 3.0
	shot.tracks[1].keys.x.append([2.5, 250.0])
	board.edit_shot(shot.duplicate(true))
	_button(t, b, true)
	_button(t, b, false)
	_check(board.shot.tracks[0].end == 2.0 and board.shot.tracks[1].end == 2.0, "端を押すだけでは長さを変えない")
	_drag(t, b, _point(t, 1, t.pixel(1.5)))
	_check(is_equal_approx(board.shot.tracks[0].end, 1.5) and board.shot.tracks[1].keys.x.size() == 2,
		"切り取り済みの範囲外のキーを残したまま縮める")
	board.edit_shot(shot.duplicate(true))
	var plan := board._band_drag_plan(board.shot.tracks[0], Board.Timeline.BandHit.LEFT_EDGE, -0.7, 1, 0.3)
	board._commit_band_drag(0, Board.Timeline.BandHit.LEFT_EDGE, plan.guide, 0.3)
	_check(board.shot.tracks[1].start == 0.3 and board.shot.tracks[1].key_start == 0.3,
		"小数の目印へ左端を吸着してもキーの起点と一致")
	shot.tracks[1].split_group = "b"
	shot.tracks.append({"id": "piece", "kind": "text", "layer": 3, "split_group": "b",
		"start": 2.5, "end": 3.0, "properties": {"text": "三"}})
	board.edit_shot(shot.duplicate(true))
	_drag(t, b, _point(t, 1, t.pixel(3.5)))
	_check(board.shot.tracks[0].end == 2.5 and board.shot.tracks[1].end == 2.5,
		"別段に移った分割片の開始で止まる")


# 制限の内側と外側を調べ、予告が制限を越えていないことも確認する。
func _guides(timeline: Control, image: Image, peer: int, inside: float, outside: float) -> bool:
	for layer: int in [1, peer]:
		if not _guide_visible(timeline, image, layer, inside) or _guide_visible(timeline, image, layer, outside):
			return false
	return true

# 帯の上辺の位置に実機の選択色があるか実画素で確かめる。
func _guide_visible(timeline: Control, image: Image, layer: int, at: float) -> bool:
	var point := _point(timeline, layer, timeline.pixel(at))
	point.y += 3.0 - timeline.ROW * 0.5
	var pos := Vector2i(timeline.get_global_transform_with_canvas() * point)
	for y in range(pos.y - 2, pos.y + 3):
		if image.get_pixel(pos.x, y).to_html(false) == "5868ff":
			return true
	return false


# 描画順が変わるため、保存した帯をIDで探す。
func _track(board: Board, id: String) -> Dictionary:
	for track: Dictionary in board.shot.tracks:
		if track.id == id:
			return track
	return {}


# 描画される段の中心を入力先にする。
func _point(timeline: Control, layer: int, x: float) -> Vector2:
	return Vector2(x, timeline.HEADER + (timeline.layer_slot(layer) + 0.5) * timeline.ROW)


# つかむ、動かす、離すの順に入力する。
func _drag(timeline: Control, from: Vector2, to: Vector2) -> void:
	_button(timeline, from, true)
	_motion(timeline, to)
	_button(timeline, to, false)


# 時間軸の座標をウィンドウの座標へ変えてクリックを送る。
func _button(timeline: Control, position: Vector2, pressed: bool) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.position = timeline.get_global_transform_with_canvas() * position
	event.global_position = event.position
	event.pressed = pressed
	root.push_input(event, true)


# 左ボタンを押して動かした座標をウィンドウに送る。
func _motion(timeline: Control, position: Vector2) -> void:
	var event := InputEventMouseMotion.new()
	event.position = timeline.get_global_transform_with_canvas() * position
	event.global_position = event.position
	event.button_mask = MOUSE_BUTTON_MASK_LEFT
	root.push_input(event, true)


# 失敗した条件を記録し、残りの試験を続ける。
func _check(ok: bool, label: String) -> bool:
	if ok:
		_passed += 1
	else:
		_failed += 1
		printerr("失敗　" + label)
	return ok
