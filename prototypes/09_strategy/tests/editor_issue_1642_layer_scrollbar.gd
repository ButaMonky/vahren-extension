# 縦スクロールバーの描画と操作を確認する。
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


var bar: Control


func _button(y: float, down: bool, key := MOUSE_BUTTON_LEFT) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = key
	event.pressed = down
	event.position = bar.get_global_transform_with_canvas() * Vector2(10, y)
	event.global_position = event.position
	root.push_input(event, true)


func _drag(y: float, goal: float) -> void:
	_button(y, true)
	var move := InputEventMouseMotion.new()
	move.button_mask = MOUSE_BUTTON_MASK_LEFT
	move.position = bar.get_global_transform_with_canvas() * Vector2(10, goal)
	move.global_position = move.position
	root.push_input(move, true)
	_button(goal, false)


func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(1920, 1080)
	await _settle()
	root.add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	board.edit_shot({"duration": 10.0, "layer_order": "free", "tracks": [
		{"id": "dialog", "kind": "text", "layer": 2, "start": 0.0, "end": 6.0, "properties": {"text": "霧の渡し場"}},
		{"id": "lower", "kind": "text", "layer": 97, "start": 7.0, "end": 8.0, "properties": {"text": "下段"}}]})
	line = board._timeline
	bar = board.find_child("StoryLayerScrollBar", true, false)
	var scale_bar := board.find_child("StoryTimelineScale", true, false) as Control
	var scroll := board._timeline_scroll
	var original := board.shot.duplicate(true)
	await _settle()
	_check(bar.size.x == 20 and bar._thumb().size.x == 12, "20pxの中に12pxのつまみ")
	_check(bar.get_global_rect().end.y == scale_bar.get_global_rect().end.y, "下矢印が拡縮列と並ぶ")
	_check(bar.global_position.x == line.get_global_rect().end.x, "時間軸との間に隙間がない")
	var top: float = bar._thumb().position.y
	_drag(bar.size.y - 10, bar.size.y - 10)
	await _settle()
	_check(scroll.scroll_vertical == 32 and bar._thumb().position.y > top, "下矢印で一段下へ")
	var pixels := root.get_texture().get_image()
	var pos := Vector2i(bar.global_position + bar._thumb().get_center())
	_check(pixels.get_pixelv(pos) == Color("606060") and pixels.get_pixelv(pos - Vector2i(8, 0)) == Color("202020"), "実機のつまみと地の色")
	var path := OS.get_environment("VAHREN_BAND_CAPTURE")
	if not path.is_empty():
		pixels.save_png(path)
	_drag(10, 10)
	_check(scroll.scroll_vertical == 0, "上矢印で先頭へ")
	_drag(bar._thumb().get_center().y, bar.size.y - 20)
	await _settle()
	_check(scroll.scroll_vertical > 0 and scroll.scroll_vertical == roundi(bar._limit()), "つまみを下端へ")
	_check(line.get_global_rect().end.y <= scroll.get_global_rect().end.y + 1, "最終段まで見える")
	_drag(bar._thumb().get_center().y, 20)
	_check(scroll.scroll_vertical == 0, "つまみを上端へ")
	_button(50, true, MOUSE_BUTTON_WHEEL_DOWN)
	_button(50, false, MOUSE_BUTTON_WHEEL_DOWN)
	_check(scroll.scroll_vertical == 32, "ホイールと同期")
	_drag(80, 80)
	_check(scroll.scroll_vertical > 32, "空白でページ送り")
	scroll.scroll_vertical = 47
	var center: float = bar._thumb().get_center().y
	_drag(center, center)
	_check(scroll.scroll_vertical == 47, "端数のある位置でクリックしても動かない")
	board._select_display(2)
	_check(not bar.is_visible_in_tree() and not scale_bar.is_visible_in_tree(), "コマ表では縦横とも隠す")
	board._select_display(0)
	_check(board.shot == original and bar.is_visible_in_tree(), "作品を変えずに帯へ戻る")
	print("縦スクロールバー 成功%d 失敗%d" % [passed, failed])
	quit(int(failed > 0))
