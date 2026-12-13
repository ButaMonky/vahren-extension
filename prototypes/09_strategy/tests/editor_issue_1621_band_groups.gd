# 時間軸への実入力で、帯のグループ化と解除、段をまたぐ選択と移動を確認する。
# 作品を開き直してから、複製・貼り付けの組が元の組と独立しているかも調べる。
extends SceneTree

const Board := preload("res://scripts/strategy/cutscene_editor.gd")
const Document := preload("res://scripts/strategy/scenario_authoring.gd")
const Loader := preload("res://scripts/data_loader.gd")

var _board: Board
var _timeline: Control
var _passed := 0
var _failed := 0


# 画面が用意されてから入力する。
func _initialize() -> void:
	_run.call_deferred()


# 二段の字幕をまとめ、三段目は組の外に残す。
func _run() -> void:
	root.size = Vector2i(1920, 1080)
	_board = Board.new()
	root.add_child(_board)
	_board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_board.edit_shot({"duration": 10.0, "layer_order": "free", "tracks": [
		{"id": "first", "kind": "text", "layer": 1, "start": 1.0, "end": 2.0,
			"properties": {"text": "一段目"}},
		{"id": "second", "kind": "text", "layer": 2, "start": 2.0, "end": 3.0,
			"properties": {"text": "二段目"}},
		{"id": "other", "kind": "text", "layer": 3, "start": 7.0, "end": 8.0,
			"properties": {"text": "組の外"}},
	]})
	_timeline = _board._timeline
	var split: VSplitContainer = _board.find_child("StoryTimelineSplit", true, false)
	split.split_offset = -270
	await process_frame
	await process_frame
	_click(_point(1, 1.5), false)
	_click(_point(1, 1.5))
	_click(_point(2, 2.5))
	var original := _board.shot.duplicate(true)
	_key(KEY_G)
	var group_id := _group("first")
	_check(group_id != "" and _group("second") == group_id and not _track("other").has("band_group"),
		"Ctrl+Gで選んだ二本だけに共通の文字列を記録する")
	var grouped := _board.shot.duplicate(true)
	_check(_board.undo_edit() and _board.shot == original, "一度でグループ化を取り消す")
	_check(_board.redo_edit() and _board.shot == grouped, "同じ組をやり直す")
	_select_and_move()
	_save_and_preview(_board)
	await process_frame
	_click(_point(3, 7.5), false)
	_click(_point(2, 2.75), false)
	_check(_group("first") == group_id and _group("second") == group_id and _pair(),
		"開き直した後も二段目から同じ組を選べる")
	_copies(group_id)
	var locked := grouped.duplicate(true)
	locked.tracks[1].locked = true
	_board.edit_shot(locked)
	await process_frame
	var before := _board.shot.duplicate(true)
	_click(_point(3, 7.5), false)
	_click(_point(1, 1.5), false)
	_check(_board._current().get("id") == "first", "固定帯のある組を押した後に以前の選択を残さない")
	_click(_point(3, 7.5), false)
	_drag(_point(1, 0.5), _point(1, 1.75), true)
	_check(_board._current().get("id") == "other" and _board._band_selection.has("first"), "囲んだ組と設定対象を区別する")
	_drag(_point(1, 1.5), _point(1, 1.75), false)
	_check(_board.shot == before, "固定帯のある組を一部だけ動かさない")
	_key(KEY_DELETE, false, false)
	_check(_board.shot == before, "固定帯のある組を一部だけ削除しない")
	_board._select_band(0, false)
	_board._key_scale.value = 1.25
	_board._stretch_selected_bands()
	_check(_board.shot == before, "固定帯のある組は伸縮しない")
	_board._move_layer(1, 2)
	_check(_board.shot == before, "段移動でも鍵を守る")
	_board._layer_menu_action(5, 1)
	_check(_board.shot == before, "段メニューから組の一部だけを消さない")
	_check(not _board._clip_edit_problem({}, ["first"]).is_empty(), "字幕の置き換えで組を分断しない")
	_check(not _board._clip_edit_problem({"first": {"layer": 3}}, []).is_empty(),
		"新しい帯を挿入するときも鍵のある組を動かさない")
	var plain := original.duplicate(true)
	plain.tracks[0].band_group = ""
	_check(Board.BandGroups.expand(plain, {"first": true}) == {"first": true}, "空の組名を他の帯に結び付けない")
	_board.free()
	print("帯の編集グループ　成功 %d、失敗 %d" % [_passed, _failed])
	quit(int(_failed > 0))


# 組の一部だけを指したときも組全体を扱う。
func _select_and_move() -> void:
	var other := _point(3, 7.5)
	var first := _point(1, 1.5)
	var label := first
	label.x = 48.0
	_click(other, false)
	_click(label)
	_check(_pair(), "一段目の段名から二段とも選ぶ")
	_click(other)
	_check(_board._band_selection == {"first": true, "second": true, "other": true}, "組に別の帯を追加する")
	_click(first)
	_check(_board._band_selection == {"other": true}, "Ctrlで組だけを外す")
	_drag(_point(1, 0.5), _point(1, 1.75), true)
	_check(_board._band_selection == {"first": true, "second": true, "other": true}, "矩形で組全体を既存の選択に追加する")
	_click(other, false)
	_click(first, false)
	_check(_pair(), "帯本体から組を選び直す")
	_drag(first, _point(1, 1.75), false)
	_check(is_equal_approx(_track("first").start, 1.25) and is_equal_approx(_track("second").start, 2.25)
		and is_equal_approx(_track("other").start, 7.0), "組だけが同じ時間だけ移動する")


# 元の組と複製を残したまま、貼り付けた組だけを解除する。
func _copies(source: String) -> void:
	_key(KEY_C)
	_key(KEY_D)
	var copied := _selected_group()
	_check(copied != "" and copied != source and _board.shot.tracks.size() == 5, "複製に独立した組を割り当てる")
	_board.seek(5.5)
	_key(KEY_V)
	var pasted := _selected_group()
	_check(pasted != "" and pasted != source and pasted != copied and _board.shot.tracks.size() == 7,
		"貼り付けは元とも複製とも別の組になる")
	var ids := _board._band_selection.keys()
	var before := _board.shot.duplicate(true)
	_key(KEY_G, true)
	_check(_board._band_selection.size() == 1, "解除後はすぐに一つずつ動かせる")
	for id: String in ids:
		_check(not _track(id).has("band_group"), "Ctrl+Shift+Gで組の項目を取り除く " + id)
	_check(_group("first") == source and _group("second") == source, "解除しても元の組は変わらない")
	_check(_board.undo_edit() and _board.shot == before, "組の解除を一度で取り消せる")


# 二本が同じ組に属す場合だけその識別子を返す。
func _selected_group() -> String:
	var ids := _board._band_selection.keys()
	return _group(ids[0]) if ids.size() == 2 and _group(ids[0]) == _group(ids[1]) else ""


# 選択に過不足がないことを確認する。
func _pair() -> bool:
	return _board._band_selection == {"first": true, "second": true}


# 文字列以外の識別子は無効とする。
func _group(id: String) -> String:
	var value: Variant = _track(id).get("band_group")
	return value if value is String else ""


# 並び順によらず帯を探す。
func _track(id: String) -> Dictionary:
	for track: Dictionary in _board.shot.tracks:
		if track.id == id:
			return track
	return {}


# 矩形選択と移動を同じ順序の入力で試す。
func _drag(start: Vector2, finish: Vector2, ctrl: bool) -> void:
	_button(start, true, ctrl)
	_motion(finish, ctrl)
	_button(finish, false, ctrl)

# 作品の保存と読み直しを経由し、移動前後の区間を下見で確認する。
func _save_and_preview(board: Board) -> void:
	var path := "user://band-groups-%d.json" % Time.get_ticks_usec()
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
		board.seek(1.5)
		_check(_visible_subtitles(board) == ["first"], "組を保存しても各帯の表示時間を保つ")
		board.seek(2.5)
		_check(_visible_subtitles(board) == ["second"], "次の字幕だけが表示される")
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))

# 下見に現れた字幕をIDで比較できるように並べる。
func _visible_subtitles(board: Board) -> Array[String]:
	var ids: Array[String] = []
	for item: Dictionary in board._canvas._pose.texts:
		ids.append(String(item.id))
	ids.sort()
	return ids


# 段の中央と時刻を時間軸の座標に変える。
func _point(layer: int, at: float) -> Vector2:
	return Vector2(_timeline.pixel(at), _timeline.HEADER + (_timeline.layer_slot(layer) + 0.5) * _timeline.ROW)


# 押した時と離した時に同じ修飾キーを使う。
func _click(point: Vector2, ctrl := true, twice := false, shift := false) -> void:
	_button(point, true, ctrl, twice, shift)
	_button(point, false, ctrl, false, shift)


# 実際のウィンドウへ左ボタンの入力を送る。
func _button(point: Vector2, pressed: bool, ctrl := true, twice := false, shift := false) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.position = _timeline.get_global_transform_with_canvas() * point
	event.global_position = event.position
	event.pressed = pressed
	event.ctrl_pressed = ctrl
	event.shift_pressed = shift
	event.double_click = twice
	root.push_input(event, true)


# Ctrlと左ボタンを押したまま移動する。
func _motion(point: Vector2, ctrl := true) -> void:
	var event := InputEventMouseMotion.new()
	event.position = _timeline.get_global_transform_with_canvas() * point
	event.global_position = event.position
	event.button_mask = MOUSE_BUTTON_MASK_LEFT
	event.ctrl_pressed = ctrl
	root.push_input(event, true)


# キー操作をウィンドウへ送る。
func _key(code: Key, shift := false, ctrl := true) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.pressed = true
	event.ctrl_pressed = ctrl
	event.shift_pressed = shift
	root.push_input(event, true)

# 失敗した確認を表示して後続の検査も行う。
func _check(ok: bool, label: String) -> bool:
	if ok:
		_passed += 1
	else:
		_failed += 1
		printerr("失敗　" + label)
	return ok
