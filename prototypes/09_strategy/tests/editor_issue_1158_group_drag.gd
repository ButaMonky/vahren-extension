# 選択した字幕の帯を時間軸の座標からまとめて動かす。
# 重なりを避けるガイド、Esc、履歴、作品を保存して開いた後の下見を確かめる。
extends SceneTree

const Board := preload("res://scripts/strategy/cutscene_editor.gd")
const Document := preload("res://scripts/strategy/scenario_authoring.gd")
const Loader := preload("res://scripts/data_loader.gd")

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
	print("選んだ帯をまとめてドラッグ　成功 %d、失敗 %d" % [_passed, _failed])
	quit(int(_failed > 0))


# 座標から帯の本体をつかみ、離すまで台本が変わらないことと確定後の位置を調べる。
func _exercise(board: Board) -> void:
	var timeline: Control = board._timeline
	_click_label(timeline, 1, false)
	_click_label(timeline, 1, true)
	_click_label(timeline, 2, true)
	var selection := {"first": true, "second": true}
	if not _check(board._band_selection == selection and board._current().id == "first",
			"帯を選んでからCtrlと段名で二本を選択する"):
		return
	board.seek(0.5)
	var original := board.shot.duplicate(true)
	var history_size: int = board.get_edit_history().labels.size()
	var grab := _point(timeline, 1, timeline.pixel(2.0))
	var near := _point(timeline, 2, timeline.pixel(3.5))
	var drop := _point(timeline, 2, timeline.pixel(6.0))
	_button(timeline, grab, true)
	_motion(timeline, near)
	_check(is_equal_approx(timeline._group_plan.shift, 1.0), "手前に近い場合は字幕の直前に収める")
	_motion(timeline, drop)
	await process_frame
	await RenderingServer.frame_post_draw
	var extended := root.get_texture().get_image()
	_check(_right_note(extended, timeline, 2) and _right_note(extended, timeline, 3)
		and is_equal_approx(float(timeline.pixel(6.0)), drop.x),
		"目盛りを動かさず、右端を越えた二本の時刻を各段に表示する")
	_check(timeline._band_row >= 0
		and is_equal_approx(float(timeline._group_plan.get("shift", 0.0)), 6.0)
		and timeline._group_plan.get("layers", {}) == {"first": 2, "second": 3},
		"移動先の固定字幕の終端に合わせて二本の仮のガイドが出る")
	_check(board.shot == original and board.get_edit_history().labels.size() == history_size,
		"ガイドを表示している間は台本と履歴が変わらない")
	var escape := InputEventKey.new()
	escape.pressed = true
	escape.keycode = KEY_ESCAPE
	root.push_input(escape, true)
	_check(timeline._band_row < 0, "Escで帯のドラッグが終わる")
	_button(timeline, drop, false)
	_check(board.shot == original and board.get_edit_history().labels.size() == history_size
		and board._band_selection == selection and is_equal_approx(board.time, 0.5),
		"Escの後に離しても台本、履歴、選択、下見の位置が残る")

	var horizontal := _point(timeline, 1, timeline.pixel(1.5))
	_button(timeline, grab, true)
	_motion(timeline, horizontal)
	await process_frame
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	_check(_guide_visible(timeline, image, 1, 0.75) and _guide_visible(timeline, image, 2, 1.75),
		"水平移動中は二本とも移動先に選択色の帯が描かれる")
	_button(timeline, horizontal, false)
	_check(_at(board, "first", 1, 0.5, 2.5) and _at(board, "second", 2, 1.5, 3.5)
		and is_equal_approx(float(board.shot.duration), 7.0)
		and board.get_edit_history().labels.size() == history_size + 1,
		"水平に動かすと、二本とも段を保って同じ時間だけ移動する")
	_check(board.undo_edit() and board.shot == original,
		"一回の取り消しで水平移動の前に戻る")

	_check(board._command_band_ids()=={"first":true},"水平移動を戻してもつかんだ帯が対象")
	_click_label(timeline, 1, true)
	_click_label(timeline, 2, true)
	_check(board._band_selection==selection,"次の移動前に再度二本を明示選択")
	_drag(timeline, grab, drop)
	_check(_at(board, "first", 2, 7.0, 9.0) and _at(board, "second", 3, 8.0, 10.0)
		and is_equal_approx(float(board.shot.duration), 10.0),
		"一段下に動かした二本が時間差を保って後ろへずれ、演出が10秒まで伸びる")
	_check(_track(board, "fixed") == original.tracks[2] and board._band_selection == {"first": true} and board._current().id=="first"
		and _track(board, "first").get("keys") == original.tracks[0].keys,
		"固定字幕と帯内のキーを保ち、つかんだ帯を選択")
	var moved := board.shot.duplicate(true)
	_check(board.get_edit_history().labels.size() == history_size + 1,
		"段移動と延長が一件の履歴になる")
	_check(board.undo_edit() and board.shot == original and board._band_selection == {"first": true} and board._current().id=="first",
		"一回の取り消しで元の段、時刻、演出の長さに戻る")
	_check(board.redo_edit() and board.shot == moved and board._band_selection == {"first": true} and board._current().id=="first",
		"一回のやり直しで段移動と延長が復元される")
	_save_and_preview(board)


# 右端の時刻表示の下地と文字の両方を確認する。
func _right_note(image: Image, timeline: Control, layer: int) -> bool:
	var point := _point(timeline, layer, timeline.pixel(7.0))
	var pos := Vector2i(timeline.get_global_transform_with_canvas() * point)
	var background := 0
	var ink := 0
	for x in range(pos.x - 58, pos.x - 3):
		for y in range(pos.y - 6, pos.y + 6):
			var color := image.get_pixel(x, y)
			if color.to_html(false) == "fee095":
				background += 1
			elif color.r < 0.45:
				ink += 1
	return background > 200 and ink > 10


# 帯の上辺の位置に選択色があるか実画素で確かめる。
func _guide_visible(timeline: Control, image: Image, layer: int, at: float) -> bool:
	var point := _point(timeline, layer, timeline.pixel(at))
	point.y += 3.0 - timeline.ROW * 0.5
	var pos := Vector2i(timeline.get_global_transform_with_canvas() * point)
	for y in range(pos.y - 2, pos.y + 3):
		if image.get_pixel(pos.x, y).to_html(false) == "5868ff":
			return true
	return false


# 作品の保存と読み直しを経由し、移動前後の区間を下見で確認する。
func _save_and_preview(board: Board) -> void:
	var path := "user://group-drag-%d.json" % Time.get_ticks_usec()
	var document := Document.new()
	document.data = Loader.load_json("res://data/strategy/city_workshop.json")
	document.data.intro_events = {}
	document.data.events = [{"id": "drag_test", "name": "字幕の移動", "start": "shot", "nodes": [
		{"id": "shot", "kind": "shot", "title": "字幕の移動", "shot": board.shot, "next": "end"},
		{"id": "end", "kind": "end", "text": "終わり"},
	]}]
	if _check(document.save(path) == OK and document.open(path) == OK,
			"作品を保存して開き直す。%s" % document.problem):
		var reopened: Dictionary = document.data.events[0].nodes[0].shot
		board.edit_shot(reopened)
		_check(_at(board, "first", 2, 7.0, 9.0) and _at(board, "second", 3, 8.0, 10.0)
			and _at(board, "fixed", 2, 4.0, 7.0) and is_equal_approx(float(board.shot.duration), 10.0),
			"保存を読み直しても三本の段と時刻、演出の長さが残る")
		board.seek(2.5)
		_check(_visible_subtitles(board).is_empty(), "以前の時間には動かした字幕が出ない")
		board.seek(6.5)
		_check(_visible_subtitles(board) == ["fixed"], "固定した字幕は以前の時間に出る")
		board.seek(8.5)
		_check(_visible_subtitles(board) == ["first", "second"], "移動後の重なる時間には二本とも出る")
		board.seek(9.5)
		_check(_visible_subtitles(board) == ["second"], "延長部分でも残りの字幕を下見できる")
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


# 描画順が変わるため、保存した帯をIDで探す。
func _track(board: Board, id: String) -> Dictionary:
	for track: Dictionary in board.shot.tracks:
		if track.id == id:
			return track
	return {}


# 指定された帯の配置を確認する。
func _at(board: Board, id: String, layer: int, first: float, last: float) -> bool:
	var track := _track(board, id)
	return not track.is_empty() and int(track.layer) == layer \
		and is_equal_approx(float(track.start), first) and is_equal_approx(float(track.end), last)


# 下見に現れた字幕をIDで比較できるように並べる。
func _visible_subtitles(board: Board) -> Array[String]:
	var ids: Array[String] = []
	for item: Dictionary in board._canvas._pose.texts:
		ids.append(String(item.id))
	ids.sort()
	return ids


# 描画される段の中心を入力先にする。
func _point(timeline: Control, layer: int, x: float) -> Vector2:
	return Vector2(x, timeline.HEADER + (timeline.layer_slot(layer) + 0.5) * timeline.ROW)


# 帯本体から選び、追加時はCtrlと段名を使う。
func _click_label(timeline: Control, layer: int, add: bool) -> void:
	var position := _point(timeline, layer, 48.0 if add else timeline.pixel(2.0))
	_button(timeline, position, true, add)
	_button(timeline, position, false, add)


# つかむ、動かす、離すの順に入力する。
func _drag(timeline: Control, from: Vector2, to: Vector2) -> void:
	_button(timeline, from, true)
	_motion(timeline, to)
	_button(timeline, to, false)


# 時間軸の座標をウィンドウの座標へ変えてクリックを送る。
func _button(timeline: Control, position: Vector2, pressed: bool, add := false) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.position = timeline.get_global_transform_with_canvas() * position
	event.global_position = event.position
	event.pressed = pressed
	event.ctrl_pressed = add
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
