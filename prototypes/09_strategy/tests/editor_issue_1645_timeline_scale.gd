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


var board: Board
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
	board = Board.new()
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
	_button(bar.size.x - 10, true)
	await create_timer(0.1).timeout
	_button(bar.size.x - 10, false)
	_check(is_equal_approx(line._view_start, 100.0 / 60), "右矢印で100コマ")
	_drag(104, 104)
	_check(is_zero_approx(line._view_start), "左矢印で先頭へ")
	_button(bar.size.x - 10, true)
	await create_timer(0.8).timeout
	_button(bar.size.x - 10, false)
	var stopped: float = line._view_start
	_check(stopped > 100.0 / 60, "右矢印を押している間は送り続ける")
	await create_timer(0.15).timeout
	_check(line._view_start == stopped, "ボタンを離すと停止")
	line.scroll_to_time(0.0)
	var thumb: Rect2 = bar._thumb()
	_drag(thumb.get_center().x, bar.size.x - 22)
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
	board.free()
	await _arrow_follow_regression()
	await _scale_tooltip_regression()
	print("時間軸下端 成功%d 失敗%d" % [passed, failed])
	quit(int(failed > 0))


# ホイール対照と同じ窓に矢印を入力し、追従は横位置を実際に変えた操作だけで止まるか確認。
func _arrow_follow_regression() -> void:
	for extent in [Vector2i(1920, 1080), Vector2i(1366, 768)]:
		root.size = extent
		await _settle()
		board = Board.new()
		root.add_child(board)
		board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		board.edit_shot({"duration": 20.0, "layer_order": "free", "tracks": [
			{"id": "caption", "kind": "text", "layer": 1, "start": 0.0, "end": 20.0, "properties": {"text": "再生追従"}}]})
		line = board._timeline
		bar = board.find_child("StoryTimelineScale", true, false)
		await _settle()
		for kind: String in ["無入力", "左端の左矢印", "右端の右矢印", "右矢印で100コマ",
				"左矢印で100コマ", "右端直前の右矢印", "左端のホイール", "右端のホイール", "移動するホイール"]:
			_arrow_follow_case(kind, str(extent))
		board.free()
		await _settle()


# 実移動あり・なしと、右端直前の1px未満の実移動を区別。
func _arrow_follow_case(kind: String, extent: String) -> void:
	board.pause()
	line.set_scale_level(27)
	var span: float = line._visible_duration()
	var last: float = line.scroll_length() - span
	var start := 0.0
	var delta := 0.0
	match kind:
		"右端の右矢印", "右端のホイール":
			start = last
		"右端直前の右矢印":
			delta = 0.000025
			start = last - delta
		"左矢印で100コマ":
			start = 5.0
			delta = -100.0 / line.FPS
		"右矢印で100コマ":
			delta = 100.0 / line.FPS
		"移動するホイール":
			delta = 5.0 / line.FPS
	var before := board.shot.duplicate(true)
	var history := board.get_edit_history()
	var follow := board.find_child("StoryFollowPlayhead", true, false) as CheckBox
	follow.button_pressed = true
	board.seek(start + span * 0.25)
	line.scroll_to_time(start)
	board._toggle()
	# 入力後の時刻はタイマーを待たず、下の一定ステップだけで進める。
	board.set_process(false)
	var label := extent + " " + kind
	_check(board._playing and not board.follow_suspended and span < 3.0, label + " 再生追従を有効にして開始")
	if kind.contains("矢印"):
		var x := 104.0 if kind.begins_with("左") else bar.size.x - 10.0
		_button(x, true)
		if delta == 0.0:
			_check(bar._repeat.is_stopped(), label + " 無移動では連続送りを始めない")
		_button(x, false)
	elif kind.contains("ホイール"):
		_follow_wheel(kind == "左端のホイール")
	var after: float = line._view_start
	_check(absf(after - (start + delta)) < 0.000001 and (delta == 0.0 or after != start),
		label + " 表示位置は想定の移動量")
	_check(board.follow_suspended == (delta != 0.0), label + " 実移動した場合だけ追従を止める")
	if start == 0.0:
		for i in 300:
			board._process(1.0 / 60.0)
		var seen: bool = board.time >= line._view_start and board.time <= line._view_start + span
		_check(board._playing and seen == (delta == 0.0), label + " 5秒後の再生線")
		if delta != 0.0:
			_check(is_equal_approx(line._view_start, after), label + " 手動で送った表示を維持")
	_check(board.shot == before and board.get_edit_history() == history, label + " 作品と履歴は変わらない")
	board.pause()


# 横移動のホイールが既存の #2079 の動作を保つことも同じ入口で確認する。
func _follow_wheel(up: bool) -> void:
	for down in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_WHEEL_UP if up else MOUSE_BUTTON_WHEEL_DOWN
		event.pressed = down
		event.factor = 1.0
		event.position = line.get_global_transform_with_canvas() * Vector2(line.LABELS + 160.0, line.HEADER + 10.0)
		event.global_position = event.position
		root.push_input(event, true)


# 青い倍率部品の説明と、同じバーの横移動部品の境界を確認する。
func _scale_tooltip_regression() -> void:
	for extent in [Vector2i(1920, 1080), Vector2i(1366, 768)]:
		root.size = extent
		await _settle()
		board = Board.new()
		root.add_child(board)
		board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		board.edit_shot({"duration": 45.0, "layer_order": "free", "tracks": [
			{"id": "tooltip", "kind": "text", "layer": 1, "start": 0.0, "end": 45.0}]})
		line = board._timeline
		bar = board.find_child("StoryTimelineScale", true, false)
		await _settle()
		for separate: bool in [false, true]:
			if separate:
				board._panel_layout._detach("timeline")
				await _settle()
				bar.get_window().size = Vector2i(1000, 420)
				await _settle()
			var label := "%dx%d / %s " % [extent.x, extent.y, "分離" if separate else "統合"]
			_scale_tooltip_case(label, separate)
		board._panel_layout._integrate("timeline")
		await _settle()
		board.free()
		await _settle()


# 説明を取得しても作品や横位置は変えず、操作そのものはこれまで通り。
func _scale_tooltip_case(label: String, separate: bool) -> void:
	const EXPECTED := "レイヤー表示の拡大率を変更"
	var win := bar.get_window()
	var blue := Vector2(66.5, 9)
	var boundary := Vector2(line.LABELS - 0.25, 9)
	var original := board.shot.duplicate(true)
	var history := board.get_edit_history()
	var at := board.time
	line.set_scale_level(27)
	line.scroll_to_time(6.0)
	var before: float = line._view_start
	var thumb: Rect2 = bar._thumb()
	_check((win != root) == separate and bar.is_visible_in_tree(), label + " 倍率部品の窓")
	_check(bar.get_tooltip(blue) == EXPECTED, label + " 青い倍率部品の中央の案内")
	_check(bar.get_tooltip(Vector2(7, 9)) == EXPECTED and bar.get_tooltip(boundary) == EXPECTED,
		label + " 同じ倍率操作の左右端の案内")
	_check(bar.get_tooltip(Vector2(line.LABELS, 9)).is_empty() and bar.get_tooltip(Vector2(104, 9)).is_empty()
		and bar.get_tooltip(Vector2(bar.size.x - 10, 9)).is_empty(), label + " 横移動の左右矢印は対象外")
	_check(bar.get_tooltip(thumb.get_center()).is_empty() and bar.get_tooltip(Vector2(bar.size.x - 31, 9)).is_empty(),
		label + " つまみとトラックは対象外")
	_check(bar.get_tooltip(Vector2(-1, 9)).is_empty() and bar.get_tooltip(Vector2(bar.size.x, 9)).is_empty()
		and bar.get_tooltip(Vector2(66, -1)).is_empty() and bar.get_tooltip(Vector2(66, bar.size.y)).is_empty(),
		label + " 部品外は対象外")
	_check(line.get_tooltip(Vector2(line.LABELS + 10, 4)) != EXPECTED, label + " 目盛りの案内は対象外")
	_check(absf(line._view_start - before) < 0.000001, label + " 説明だけでは横位置を変えない")
	_tooltip_press(win, blue.x, true)
	_check(bar._drag != 0 and line.scale_level() == 20 and bar.get_tooltip(blue).is_empty(),
		label + " 青い部品で倍率を選べるが押下中は案内しない")
	_tooltip_press(win, 69.5, false)
	_check(bar._drag == 0 and line.scale_level() == 21 and bar.get_tooltip(blue) == EXPECTED,
		label + " 同じ拡縮操作を解除すると案内が戻る")
	line.set_scale_level(27)
	line.scroll_to_time(6.0)
	before = line._view_start
	_tooltip_press(win, 104, true)
	_check(bar._arrow == -1 and absf(line._view_start - (before - 100.0 / line.FPS)) < 0.000001
		and bar.get_tooltip(blue).is_empty(), label + " 横矢印は100コマ送り、押下中は案内しない")
	_tooltip_press(win, 104, false)
	thumb = bar._thumb()
	_tooltip_press(win, thumb.get_center().x, true)
	_check(bar._drag != 0 and bar.get_tooltip(blue).is_empty(), label + " つまみのドラッグ中は案内しない")
	_tooltip_press(win, thumb.get_center().x, false)
	# 右ボタンは窓による外側の配信差を切り分け、倍率部品に届いた場合だけを確認。
	var right := InputEventMouseButton.new()
	right.button_index = MOUSE_BUTTON_RIGHT
	right.pressed = true
	right.position = blue
	bar._gui_input(right)
	_check(bar._context and bar.get_tooltip(blue).is_empty(), label + " 右メニュー待ち中は案内しない")
	right.pressed = false
	right.position.x = 104
	bar._gui_input(right)
	_check(not bar._context and board.shot == original and board.get_edit_history() == history and board.time == at,
		label + " 操作を終えても作品・再生位置・履歴は不変")


# 窓の切り離し後も倍率部品が実際に所属する窓に送る。
func _tooltip_press(win: Window, x: float, down: bool) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = down
	event.position = bar.get_global_transform_with_canvas() * Vector2(x, 9)
	event.global_position = event.position
	win.push_input(event, true)
