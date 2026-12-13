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
		_check(panel.get_global_rect().encloses(row.get_global_rect()), "操作列の収まり")
		_check(row.size.y == 40 and row.scrub.size.y == 38, "再生列40とシーク背景38")
		_check(row.scrub.get_theme_icon("grabber").get_size() == Vector2(12, 32), "つまみ")
		var last := row.play.position.x - 34
		for i in range(2, 10):
			var button := row.get_child(i) as Button
			_check(button.size == Vector2(28, 28) and button.position.x == last + 34, "ボタン幅と間隔 %d" % i)
			last = button.position.x
		var pixels := root.get_texture().get_image()
		var scale := Vector2(pixels.get_size()) / root.get_visible_rect().size
		var center := row.play.get_global_rect().get_center()
		_check(pixels.get_pixelv(Vector2i(center * scale)).r > 0.9, "再生記号の白")
		var track := row.scrub.get_global_rect().get_center()
		var color := pixels.get_pixelv(Vector2i(track * scale))
		_check(absf(color.r * 255 - 72) < 3, "溝の色")
		var capture := OS.get_environment("VAHREN_BAND_CAPTURE")
		if not capture.is_empty():
			pixels.save_png(capture if extent.x == 1920 else capture.get_basename() + "-small.png")
	row.play.text = "続ける"
	await _settle()
	var waiting := root.get_texture().get_image()
	var left := Vector2i(row.play.get_global_rect().position)
	var visible := false
	for y in range(8, 20):
		for x in range(2, 8):
			visible = visible or waiting.get_pixelv(left + Vector2i(x, y)).r > 0.6
	_check(visible and row.play.size.x == 28, "三角形の左にも待機文字が出る")
	board.free()
	print("再生列の実寸 成功 %d 失敗 %d" % [passed, failed])
	quit(int(failed > 0))
