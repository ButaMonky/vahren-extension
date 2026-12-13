# プレビュー下端の操作列と映像が同じ窓を移動することを確認する。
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


# 映像と再生操作列の位置と連動を確認する。
func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(1920, 1080)
	await _settle()
	var board := Board.new()
	root.add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	board.edit_shot({"duration": 8.0, "layer_order": "free", "tracks": []})
	board.add_short_text()
	var row := board._preview_row
	var layout := board._panel_layout
	await _settle()
	for extent in [Vector2i(1366, 768), Vector2i(1920, 1080)]:
		root.size = extent
		await _settle()
		var panel: Control = layout._panels.preview
		_check(row.get_global_rect().position.y >= board._canvas.get_global_rect().end.y, "映像の下")
		_check(panel.get_global_rect().encloses(row.get_global_rect()), "枠内に収まる")
		_check(row.scrub.size.x > 100, "シーク領域")
	row.scrub.value = 1.25
	_check(is_equal_approx(board.time, 1.25) and row.clock.text.strip_edges() == "00:00:01.25", "時刻を同期")
	row.play.pressed.emit()
	_check(board._playing, "再生")
	row.find_child("StoryPreviewStop", true, false).pressed.emit()
	_check(not board._playing and is_equal_approx(board.time, 1.25) and is_equal_approx(row.scrub.value, 1.25), "停止は再生開始位置へ")
	var width: float = row.play.size.x
	row.play.text = "続ける"
	await _settle()
	_check(is_equal_approx(width, row.play.size.x), "待機中も再生ボタンの幅を維持")
	row.play.text = "▶"
	row.find_child("StoryPreviewEnd", true, false).pressed.emit()
	_check(is_equal_approx(board.time, 8.0) and row.next.disabled, "末尾")
	board.seek(1.25)
	await _settle()
	var capture := OS.get_environment("VAHREN_BAND_CAPTURE")
	if not capture.is_empty():
		root.get_texture().get_image().save_png(capture)
	layout._detach("preview")
	await _settle()
	_check(row.get_window() != root and row.get_window() == board._canvas.get_window(), "別窓でも映像と一緒")
	row.next.pressed.emit()
	_check(is_equal_approx(board.time, 1.25 + 1.0 / 60.0), "別窓で1コマ")
	layout._integrate("preview")
	await _settle()
	_check(row.get_window() == root and is_equal_approx(row.scrub.value, board.time), "再統合")
	board.free()
	print("プレビュー操作列 成功 %d 失敗 %d" % [passed, failed])
	quit(int(failed > 0))
