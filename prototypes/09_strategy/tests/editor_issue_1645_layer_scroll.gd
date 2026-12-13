# 段のスクロールと固定目盛りを実画面で確認する。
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


# 時間目盛りと段を別々に操作する。
func _mouse(point: Vector2, down: bool, key := MOUSE_BUTTON_RIGHT) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = key
	e.position = board._timeline_scroll.get_global_transform_with_canvas() * point
	e.global_position = e.position
	e.pressed = down
	root.push_input(e, true)


func _move(point: Vector2) -> void:
	var e := InputEventMouseMotion.new()
	e.position = board._timeline_scroll.get_global_transform_with_canvas() * point
	e.global_position = e.position
	e.button_mask = MOUSE_BUTTON_MASK_RIGHT
	root.push_input(e, true)


# 同じ画面座標で、スクロール前後の目盛りと目印を比較する。
func _header() -> PackedByteArray:
	var start := Vector2i(board._timeline_scroll.get_global_transform_with_canvas().origin)
	return root.get_texture().get_image().get_region(Rect2i(start, Vector2i(640, 33))).get_data()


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
		{"id": "fourth", "kind": "text", "layer": 4, "start": 5.0, "end": 7.0, "properties": {"text": "四"}},
		{"id": "lower", "kind": "text", "layer": 97, "start": 7.0, "end": 8.0, "properties": {"text": "下段"}}]})
	line = board._timeline
	board.select_track(1)
	board.seek(1.0)
	await _settle()
	board._add_marker()
	await _settle()
	var scroll := board._timeline_scroll
	var header := _header()
	var start := Vector2(40, 145)
	_mouse(start, true)
	_check(board.find_child("StoryLayerMenu", true, false) == null, "押した時点でメニューを出さない")
	for distance in [22, 32, 64]:
		_move(start - Vector2(0, distance))
		await _settle()
		_check(scroll.scroll_vertical == (0 if distance == 22 else distance), "段単位の移動 %d 実測%d" % [distance, scroll.scroll_vertical])
	_mouse(start - Vector2(0, 64), false)
	await _settle()
	_check(board.find_child("StoryLayerMenu", true, false) == null, "右ドラッグ後にメニューを出さない")
	_check(_header() == header, "目盛りと目印の画素が一致")
	var path := OS.get_environment("VAHREN_BAND_CAPTURE")
	if not path.is_empty():
		root.get_texture().get_image().save_png(path)
	var seek := Vector2(line.pixel(3.5), 10)
	_check(line._band_hit(seek + Vector2(0, 64)) == line.BandHit.OUTSIDE, "目盛り裏の帯をつかまない")
	_mouse(seek, true, MOUSE_BUTTON_LEFT)
	_mouse(seek, false, MOUSE_BUTTON_LEFT)
	_check(is_equal_approx(board.time, 3.5), "固定目盛りで時刻を選択")
	var marker := Vector2(line.pixel(1.0), 23)
	_mouse(marker, true, MOUSE_BUTTON_LEFT)
	_check(line.marker_drag == 0, "固定目盛りの目印を取得")
	_mouse(marker, true)
	_mouse(marker, false, MOUSE_BUTTON_LEFT)
	_mouse(marker, false)
	_check(line.marker_drag < 0, "右ボタン併用でも左の解放で目印を離す")
	var from := Vector2(line.pixel(2.5), 48)
	_mouse(from, true, MOUSE_BUTTON_LEFT)
	_mouse(Vector2(from.x, 12), false, MOUSE_BUTTON_LEFT)
	_check(board.shot.tracks[3].layer == 3, "目盛りで帯を離しても最下段へ飛ばない")
	_mouse(Vector2(40, 48), true, MOUSE_BUTTON_LEFT)
	_mouse(Vector2(40, 12), false, MOUSE_BUTTON_LEFT)
	_check(board.shot.tracks[3].layer == 3 and board._preview_hidden_ids.is_empty(), "目盛り裏へ段を移動せず表示も維持")
	start = Vector2(line.pixel(2.5), 48)
	_mouse(start, true)
	_move(start + Vector2(0, 64))
	await _settle()
	_mouse(start + Vector2(0, 64), false)
	_check(scroll.scroll_vertical == 0, "帯から下へ右ドラッグ")
	start = Vector2(40, 60)
	_mouse(start, true)
	_move(start + Vector2(1, 1))
	_mouse(start + Vector2(1, 1), false)
	_check(board.find_child("StoryLayerMenu", true, false) != null, "小さなぶれは右クリック")
	print("段のスクロール 合格%d 失敗%d" % [passed, failed])
	quit(int(failed > 0))
