# 時間軸の帯と段名へ実際のマウス入力を送り、複数選択と複写を確かめる。
# 固定した帯を途中に置き、選択だけでは時刻・台本・履歴が変わらないことも調べる。
extends SceneTree

const Board := preload("res://scripts/strategy/cutscene_editor.gd")

var _board: Board
var _timeline: Control
var _passed := 0
var _failed := 0


# ウィンドウが入力を受けられるようになってから試験を始める。
func _initialize() -> void:
	_run.call_deferred()


# 同じ段に複数の字幕を並べ、下の二段をまたぐ選択も試せるようにする。
func _run() -> void:
	root.size = Vector2i(1920, 1080)
	_board = Board.new()
	root.add_child(_board)
	_board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_board.edit_shot({"duration": 10.0, "layer_order": "free", "tracks": [
		{"id": "first", "kind": "text", "layer": 1, "start": 1.0, "end": 2.0,
			"properties": {"text": "最初"}, "keys": {"x": [[0.5, 300.0]]}},
		{"id": "fixed", "kind": "text", "layer": 1, "start": 2.5, "end": 3.5,
			"locked": true, "properties": {"text": "固定"}},
		{"id": "middle", "kind": "text", "layer": 1, "start": 4.0, "end": 6.0,
			"properties": {"text": "中央"}, "keys": {"x": [[0.5, 200.0]]}},
		{"id": "last", "kind": "text", "layer": 1, "start": 7.0, "end": 9.0,
			"properties": {"text": "最後"}},
		{"id": "second", "kind": "text", "layer": 2, "start": 3.0, "end": 6.0,
			"properties": {"text": "二段目"}},
		{"id": "third", "kind": "text", "layer": 3, "start": 7.0, "end": 8.0,
			"properties": {"text": "三段目"}},
	]})
	_timeline = _board._timeline
	var split: VSplitContainer = _board.find_child("StoryTimelineSplit", true, false)
	split.split_offset = -270
	await process_frame
	await process_frame
	_click(_point(3, 7.5), false)
	_check(_board._current().get("id") == "third", "通常クリックで三段目を選ぶ")
	_board.seek(0.25)
	var original := _board.shot.duplicate(true)
	var history := _board.get_edit_history()
	_click(_point(1, 1.5))
	_expect(["first"], "設定対象とCtrl選択を分ける")
	_click(_point(1, 1.5))
	_expect([], "再度Ctrlで押した帯だけ外す")
	await _rectangle()
	_layers()
	var last_pixel := Vector2(48.0, _timeline.HEADER + _timeline.ROW - 1.0)
	_click(_point(1, 1.5), false)
	_board.seek(0.25)
	_click(last_pixel)
	_expect(["first", "middle", "last"], "段名の最終ピクセルを押しても次の段は変えない")
	_button(last_pixel, true)
	_button(last_pixel + Vector2(0, 3), false)
	_expect(["first", "middle", "last"], "小さな手ぶれでは押した段だけを選ぶ")
	_click(_point(1, 1.5), false)
	_board.seek(0.25)
	_timeline._zoom = 2.6
	var outside := _point(1, 4.2)
	_button(_point(1, 0.5), true)
	_motion(outside)
	_button(outside, false)
	_expect(["first"], "右端を越えて囲んでも見えない帯を選ばない")
	_timeline._zoom = 1.0
	_board._select_key_range(1.4, 1.6, false)
	_button(_point(1, 4.2), true, true, false, true)
	_motion(_point(1, 4.8))
	_button(_point(1, 4.8), false, true, false, true)
	_check(_board._key_selection.size() == 2, "Ctrl+Shiftドラッグで既存のキー選択に追加")
	_check(_board.shot == original and _board.get_edit_history() == history,
		"Ctrlで選択・取消・複写しても台本と履歴が変わらない")
	_expanded_move(original)
	_board.free()
	print("帯の複数選択　成功 %d、失敗 %d" % [_passed, _failed])
	quit(int(_failed > 0))


# 両端とも空白から始められる矩形で、部分的に交差した帯と固定帯を区別する。
func _rectangle() -> void:
	var top := _point(1, 0.5)
	var bottom := _point(3, 4.5)
	var inside := ["first", "middle", "second"]
	_button(top, true)
	_motion(bottom)
	await process_frame
	await RenderingServer.frame_post_draw
	var path := OS.get_environment("VAHREN_BAND_CAPTURE")
	if not path.is_empty():
		_check(root.get_texture().get_image().save_png(path) == OK, "選択矩形の表示中に画面を保存する")
	_button(bottom, false)
	_expect(inside, "矩形に一部でも重なる帯で選択を置き換え、固定帯を除く")
	_key(KEY_C, true)
	var copied: Array[String] = []
	for track: Dictionary in _board._band_clipboard:
		copied.append(track.id)
	copied.sort()
	_check(copied == inside, "Ctrl+Cで矩形内の三本だけを複写する")
	_button(top, true)
	_motion(_point(3, 9.5))
	_key(KEY_ESCAPE, false)
	_button(_point(3, 9.5), false)
	_expect(inside, "矩形をEscで取り消してから離しても選択が残る")
	_click(_point(3, 7.5))
	_expect(["first", "middle", "second", "third"], "逆向きに囲む前に矩形外の帯を追加する")
	_button(bottom, true)
	_motion(top)
	_button(top, false)
	_expect(["first", "middle", "second", "third"], "逆向きの矩形でも選択済みの帯を保つ")
	_click(_point(3, 7.5))


# 段名と帯の両端を使い、同じ段のどこまで選ぶかを検査する。
func _layers() -> void:
	var label := _point(1, 0.0)
	label.x = 48.0
	var lower := _point(3, 0.0)
	lower.x = label.x
	_click(lower)
	_expect(["first", "middle", "second", "third"], "段名で他の段を残して追加する")
	_click(lower)
	_expect(["first", "middle", "second", "third"], "段名を再度押しても維持する")
	_button(label, true)
	_motion(lower)
	_button(lower, false)
	_expect(["first", "middle", "last", "second", "third"], "段名を三段にわたってドラッグする")
	_click(label)
	_expect(["first", "middle", "last", "second", "third"], "一段目を再指定しても維持する")
	_click(label)
	_expect(["first", "middle", "last", "second", "third"], "固定を除く一段目の全帯を追加する")
	var whole := ["first", "middle", "last"]
	_click(_point(3, 7.5), false)
	_board.seek(0.25)
	_click(_point(1, 5.0), true, true)
	_expect(whole, "Ctrlダブルクリックで同段だけを選ぶ")
	_click(_point(3, 7.5), false)
	_board.seek(0.25)
	_click(_point(1, 4.0), true, true)
	_expect(["first", "middle"], "左端なら押した帯を含めて前を選ぶ")
	_click(_point(3, 7.5), false)
	_board.seek(0.25)
	_click(_point(1, 6.0), true, true)
	_expect(["middle", "last"], "右端なら押した帯を含めて後ろを選ぶ")
	_click(_point(1, 1.5), false)
	_board.seek(0.25)
	_click(_point(1, 1.5))
	_click(_point(1, 8.0), true, false, true)
	_expect(whole, "Ctrl+Shiftで現在の帯から押した帯までを選ぶ")


# 開いた段の項目を囲ってもキーが選ばれず、そのまま帯の組を移せる。
func _expanded_move(original: Dictionary) -> void:
	_click(_point(1, 1.5), false)
	_board.seek(0.25)
	_board._show_aux_bars(true)
	var expand := _point(1, 1.0)
	expand.x = 10
	_button(expand, true, false, false, false, MOUSE_BUTTON_RIGHT)
	_button(expand, false, false, false, false, MOUSE_BUTTON_RIGHT)
	var menu := root.find_child("StoryLayerMenu", true, false) as PopupMenu
	if not _check_menu(menu):
		return
	_check(_timeline.layer_slot(2) > 1, "一段目の項目を開く")
	var start := _point(1, 0.5)
	var finish := _point(1, 4.5) + Vector2(0, 2 * _timeline.ROW)
	_button(start, true)
	_motion(finish)
	_button(finish, false)
	_expect(["first", "middle"], "項目行を含めて囲んでも一段目の帯だけを選ぶ")
	var grab := _point(1, 1.5)
	var target := _point(1, 1.75)
	_button(grab, true, false)
	_motion(target, false)
	_button(target, false, false)
	var tracks: Array = _board.shot.tracks
	_check(is_equal_approx(tracks[0].start, 1.25) and is_equal_approx(tracks[2].start, 4.25)
		and tracks[1] == original.tracks[1], "選択した帯だけが同じ量だけ動く")
	_check(_board.undo_edit() and _board.shot == original, "一度で移動前に戻せる")


# 段の中央と時刻を時間軸の座標に変える。
func _point(layer: int, at: float) -> Vector2:
	return Vector2(_timeline.pixel(at), _timeline.HEADER + (_timeline.layer_slot(layer) + 0.5) * _timeline.ROW)


# 押した時と離した時に同じ修飾キーを使う。
func _click(point: Vector2, ctrl := true, twice := false, shift := false) -> void:
	_button(point, true, ctrl, twice, shift)
	_button(point, false, ctrl, false, shift)


# 実際のウィンドウへマウスボタンの入力を送る。
func _button(point: Vector2, pressed: bool, ctrl := true, twice := false, shift := false, which := MOUSE_BUTTON_LEFT) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = which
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


# 取消と複写は時間軸にフォーカスがある状態で送る。
func _key(code: Key, ctrl: bool) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.pressed = true
	event.ctrl_pressed = ctrl
	root.push_input(event, true)


# 選択した帯の過不足と下見時刻を操作ごとに確認する。
func _expect(ids: Array, label: String) -> void:
	var expected := {}
	for id: String in ids:
		expected[id] = true
	_check(_board._band_selection == expected and is_equal_approx(_board.time, 0.25),
		"%s　実際の選択 %s、時刻 %.3f" % [label, _board._band_selection, _board.time])


# 失敗した操作を表示し、残りも続ける。
func _check(ok: bool, label: String) -> void:
	if ok:
		_passed += 1
	else:
		_failed += 1
		printerr("失敗　" + label)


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
