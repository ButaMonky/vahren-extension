# 時間軸の倍率と横位置を実画面で確認する。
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


# 下端の実座標へ送る。
func _button(x: float, down: bool) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = down
	event.position = bar.get_global_transform_with_canvas() * Vector2(x, 9)
	event.global_position = event.position
	root.push_input(event, true)


func _drag(a: float, b: float) -> void:
	_button(a, true)
	var move := InputEventMouseMotion.new()
	move.button_mask = MOUSE_BUTTON_MASK_LEFT
	move.position = bar.get_global_transform_with_canvas() * Vector2(b, 9)
	move.global_position = move.position
	root.push_input(move, true)
	_button(b, false)


func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(1920, 1080)
	await _settle()
	root.add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	board.edit_shot({"duration": 45.0, "layer_order": "free", "tracks": [
		{"id": "intro", "kind": "text", "layer": 1, "start": 0.0, "end": 10.0, "properties": {"text": "霧の渡し場"}},
		{"id": "voice", "kind": "text", "layer": 2, "start": 3.0, "end": 8.0, "properties": {"text": "舟が来た。"}}]})
	line = board._timeline
	bar = board.find_child("StoryTimelineScale", true, false)
	board.seek(0.0)
	await _settle()
	var original := board.shot.duplicate(true)
	var initial: int = board.get_edit_history().position
	var widths := [1.8, 2.4, 3, 4.5, 6, 9, 12, 18, 24, 30, 45, 60, 90, 120, 180, 240, 300, 450, 600, 900, 1200, 1800, 2400, 3000, 4500, 6000, 9000, 12000]
	for i in 28:
		var x := 6.0 + i * 3
		_button(x, true)
		_button(x, false)
		_check(is_equal_approx(line.pixel(10) - line.pixel(0), widths[i]), "10秒の幅 %d段階" % (i + 1))
	_drag(81, 60)
	await _settle()
	_check(line.scale_level() == 18, "ドラッグで19段目へ")
	var pixels := root.get_texture().get_image()
	var origin := Vector2i(bar.get_global_transform_with_canvas().origin)
	_check(pixels.get_pixelv(origin + Vector2i(60, 9)) == Color("60a0ff") and pixels.get_pixelv(origin + Vector2i(63, 9)) == Color("204080"), "19段目と20段目の色")
	line.fit_view()
	_drag(60, 60)
	await _settle()
	var path := OS.get_environment("VAHREN_BAND_CAPTURE")
	if not path.is_empty():
		root.get_texture().get_image().save_png(path)
	_button(bar.size.x - 27, true)
	await create_timer(0.1).timeout
	_button(bar.size.x - 27, false)
	_check(is_equal_approx(line._view_start, 100.0 / 60), "右矢印で100コマ")
	_drag(104, 104)
	_check(is_zero_approx(line._view_start), "左矢印で先頭へ")
	_button(bar.size.x - 27, true)
	await create_timer(0.8).timeout
	_button(bar.size.x - 27, false)
	var stopped: float = line._view_start
	_check(stopped > 100.0 / 60, "右矢印を押している間は送り続ける")
	await create_timer(0.15).timeout
	_check(line._view_start == stopped, "ボタンを離すと停止")
	line.scroll_to_time(0.0)
	var thumb: Rect2 = bar._thumb()
	_drag(thumb.get_center().x, bar.size.x - 42)
	_check(is_equal_approx(line._view_start + line._visible_duration(), 45.0), "つまみで最後へ")
	_drag(130, 130)
	_check(is_zero_approx(line._view_start), "空き部分で一画面戻る")
	board.seek(8.0)
	var before: float = line.pixel(8.0)
	_drag(60, 87)
	_check(is_equal_approx(line.pixel(8.0), before), "再生位置を基準に拡大")
	var menu := board.find_child("StoryMainMenu", true, false)
	menu._zoom(1.0 / 1.5)
	_check(line.scale_level() == 26, "メニューから一段縮小")
	root.size = Vector2i(1366, 768)
	await _settle()
	await _settle()
	var view := root.get_visible_rect()
	var physical := root.get_texture().get_image()
	print("小窓 ", root.size, " 表示域 ", view, " 下端 ", bar.get_global_rect(), " 描画 ", physical.get_size())
	if not path.is_empty():
		physical.save_png(path.get_basename() + "-small.png")
	_check(is_equal_approx(line.pixel(1) - line.pixel(0), 900.0), "小窓で倍率を維持")
	_check(view.encloses(bar.get_global_rect()) and root.size == Vector2i(1366, 768), "小窓で下端を維持")
	board._select_display(2)
	_check(not bar.is_visible_in_tree(), "コマ表では隠れる")
	board._select_display(0)
	line.fit_view()
	_check(bar.is_visible_in_tree() and is_equal_approx(line._visible_duration(), 45.0), "帯の全体表示に戻す")
	_check(board.shot == original and board.time == 8.0 and board.get_edit_history().position == initial, "表示変更で作品や再生位置や履歴は変わらない")
	print("時間軸下端 成功%d 失敗%d" % [passed, failed])
	quit(int(failed > 0))
