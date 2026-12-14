# プレビュー下端の操作列と映像が同じ窓を移動することを確認する。
extends SceneTree

const Board := preload("res://scripts/strategy/cutscene_editor.gd")
const STOP_TIP := "プレビュー停止\n停止して再生開始位置へ"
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


# 映像と再生操作列の位置と連動を確認する。
func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	var fit := root.get_node("ScreenFit")
	if root.size_changed.is_connected(fit.fit):
		root.size_changed.disconnect(fit.fit)
	root.size = Vector2i(1920, 1080)
	await _settle()
	var board := Board.new()
	root.add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	board.edit_shot({"duration": 8.0, "layer_order": "free", "tracks": [
		{"id":"a", "kind":"text", "layer":1, "start":1.0, "end":5.0, "midpoints":[2.0], "properties":{"text":"渡し場"}},
		{"id":"b", "kind":"text", "layer":2, "start":2.0, "end":7.0, "properties":{"text":"灯り"}}]})
	board.select_track(0)
	var row := board._preview_row
	var layout := board._panel_layout
	await _settle()
	for extent in [Vector2i(1366, 768), Vector2i(1920, 1080)]:
		root.size = extent
		root.content_scale_size = extent
		await _settle()
		var shot_path := OS.get_environment("VAHREN_BAND_CAPTURE")
		if extent.x == 1366 and not shot_path.is_empty():
			root.get_texture().get_image().save_png(shot_path.get_basename()+"-small.png")
		var panel: Control = layout._panels.preview
		_check(row.get_global_rect().position.y >= board._canvas.get_global_rect().end.y, "映像の下")
		_check(panel.get_global_rect().encloses(row.get_global_rect()), "枠内に収まる")
		_check(row.scrub.size.x > 100, "シーク領域")
		_check_stop(board, row, extent)
	var width: float = row.play.size.x
	row.play.text = "続ける"
	await _settle()
	_check(is_equal_approx(width, row.play.size.x), "待機中も再生ボタンの幅を維持")
	row.play.text = "▶"
	var start := row.find_child("StoryRangeStart", true, false) as Button
	var end := row.find_child("StoryRangeEnd", true, false) as Button
	var line := board._timeline
	var frames = line.frame_range
	var history: int = board.get_edit_history().position
	_check(not row.back.disabled and not row.forward.disabled, "目印なしでセクションを移動可能")
	row.forward.pressed.emit()
	_check(board.time == 3.0, "他段の開始を通過して中間点へ")
	row.forward.pressed.emit()
	_check(is_equal_approx(board.time,299.0/60) and row.forward.disabled, "帯の最終表示コマ")
	end.pressed.emit()
	_check(frames.endpoint(line,true)==0 and frames.endpoint(line,false)==299 and is_equal_approx(board.time,299.0/60), "終端だけ指定")
	start.pressed.emit()
	_check(frames.endpoint(line,true)==299 and frames.endpoint(line,false)==299, "同一コマ")
	row.back.pressed.emit()
	_check(board.time==3.0 and not row.forward.disabled, "中間点へ戻る")
	end.pressed.emit()
	_check(frames.endpoint(line,true)==0 and frames.endpoint(line,false)==180 and board.time==3.0, "終了を開始より前に設定")
	row.forward.pressed.emit()
	start.pressed.emit()
	_check(frames.endpoint(line,true)==299 and frames.endpoint(line,false)==479 and is_equal_approx(board.time,299.0/60), "開始を終了より後に設定")
	_check(board.get_edit_history().position==history, "帯の履歴は変化しない")
	board.select_track(-1)
	_check(row.back.disabled and row.forward.disabled, "未選択")
	board.select_track(0)
	frames.clear()
	board.seek(1.25)
	await _settle()
	var capture := OS.get_environment("VAHREN_BAND_CAPTURE")
	if not capture.is_empty():
		root.get_texture().get_image().save_png(capture)
	layout._detach("preview")
	await _settle()
	_check(row.get_window() != root and row.get_window() == board._canvas.get_window(), "別窓でも映像と一緒")
	start.pressed.emit()
	_check(frames.endpoint(line,true)==75 and frames.endpoint(line,false)==479, "別窓でも開始を設定")
	row.next.pressed.emit()
	_check(is_equal_approx(board.time, 1.25 + 1.0 / 60.0), "別窓で1コマ")
	layout._integrate("preview")
	await _settle()
	_check(row.get_window() == root and is_equal_approx(row.scrub.value, board.time), "再統合")
	board.end_edit_session()
	_check(start.disabled and end.disabled and row.back.disabled and row.forward.disabled, "編集終了後は4ボタン無効")
	board.free()
	print("プレビュー操作列 成功 %d 失敗 %d" % [passed, failed])
	quit(int(failed > 0))


# 無効と再生中の両方で停止の案内を取得し、操作は従来の開始位置へ戻る。
func _check_stop(board: Board, row: Control, extent: Vector2i) -> void:
	var stop := row.find_child("StoryPreviewStop", true, false) as Button
	var before := board.shot.duplicate(true)
	var history := board.get_edit_history()
	var selected: int = board.selected
	row.scrub.value = 1.25
	_check(is_equal_approx(board.time, 1.25) and row.clock.text.strip_edges() == "00:00:01.25", "時刻を同期 %s" % extent)
	_check(stop.disabled and stop.text == "■", "再生前の停止は無効 %s" % extent)
	_check(stop.tooltip_text == STOP_TIP and stop.get_tooltip(stop.size * 0.5) == STOP_TIP,
		"無効時の停止ツールチップ文言 %s" % extent)
	row.play.pressed.emit()
	_check(board._playing and not stop.disabled, "再生で停止が有効 %s" % extent)
	board._process(0.375)
	_check(is_equal_approx(board.time, 1.625) and is_equal_approx(row.scrub.value, 1.625), "再生は開始位置から進む %s" % extent)
	_check(stop.tooltip_text == STOP_TIP and stop.get_tooltip(stop.size * 0.5) == STOP_TIP,
		"再生中の停止ツールチップ文言 %s" % extent)
	board.pause()
	_check(not board._playing and not stop.disabled and is_equal_approx(board.time, 1.625), "一時停止後も停止可能 %s" % extent)
	stop.pressed.emit()
	_check(not board._playing and stop.disabled and is_equal_approx(board.time, 1.25)
		and is_equal_approx(row.scrub.value, 1.25), "停止は再生開始位置へ %s" % extent)
	_check(board.shot == before and board.get_edit_history() == history and board.selected == selected,
		"停止操作で作品・履歴・選択は不変 %s" % extent)
