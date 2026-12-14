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
	await _check_gap(board)
	await _check_wrap(board)
	board.free()
	print("再生列の実寸 成功 %d 失敗 %d" % [passed, failed])
	quit(int(failed > 0))


# 既存の画面拡縮での比較とは別に、等倍で溝と再生の間の実画素を数える。
func _check_gap(board: Board) -> void:
	var fit := root.get_node("ScreenFit")
	if root.size_changed.is_connected(fit.fit):
		root.size_changed.disconnect(fit.fit)
	var row := board._preview_row
	row.play.text = "▶"
	board.seek(1.25)
	for extent in [Vector2i(1366, 768), Vector2i(1920, 1080)]:
		root.size = extent
		root.content_scale_size = extent
		await _settle()
		var pixels := root.get_texture().get_image()
		var edge := Vector2i(row.play.get_global_rect().position.x, row.play.get_global_rect().get_center().y)
		var gap := 0
		while gap < 24 and pixels.get_pixel(edge.x - gap - 1, edge.y) == Color("202020"):
			gap += 1
		print(extent, " 等倍 再生左端 ", edge, " 余白 ", gap, "px")
		_check(pixels.get_size() == extent and root.get_visible_rect().size == Vector2(extent), "等倍の映像")
		_check(gap == 12 and pixels.get_pixel(edge.x - 13, edge.y) == Color("484848")
			and pixels.get_pixelv(edge) == Color("909090"), "溝の右から再生の枠まで12px")
		_check(row.play.position.x - row.scrub.get_rect().end.x == 12, "シークの入力も12px手前まで")
		_check(row.scrub.position.x - row.clock.get_rect().end.x == 6, "時計側は6px")
		_check(row.stop.position.x - row.play.get_rect().end.x == 6 and row.play.size.x == 28, "再生幅28と次の余白6px")


# 拡張分のない最小幅、折り返し、広げ直しで入力域を確認する。
func _check_wrap(board: Board) -> void:
	var row := preload("res://scripts/strategy/cutscene_preview_row.gd").new()
	row.setup(board)
	root.add_child(row)
	for width in [526, 520, 523, 519, 220, 526]:
		row.size = Vector2(width, 100)
		await _settle()
		_check(row.scrub.size.x >= 90 and (row.get_line_count() == 1) == (width >= 520), "最小幅と折り返し %d" % width)
		if width == 220:
			_check(row.play.position.y > row.scrub.get_rect().end.y and row.scrub.get_rect().end.x == width, "次段に再生があれば空けない")
		elif width >= 520:
			var gap := row.play.position.x - row.scrub.get_rect().end.x
			_check(gap == mini(12, 6 + width - 520), "余った分だけ空ける %d" % width)
	row.free()
