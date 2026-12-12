# 編集時の背景色と作品枠を通常再生と比較する。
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


# 作品と編集枠の内外を実描画で照合する。
func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(1920, 1080)
	await _settle()
	var board := Board.new()
	root.add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	board.edit_shot({"duration": 8.0, "layer_order": "free", "tracks": []})
	board.add_short_text()
	for extent in [Vector2i(1366, 768), Vector2i(1920, 1080)]:
		root.size = extent
		await _settle()
		var area := board._canvas.get_global_rect()
		var pixels := root.get_texture().get_image()
		var scale := Vector2(pixels.get_size()) / root.get_visible_rect().size
		_check(pixels.get_pixelv(Vector2i(area.get_center() * scale)) == Color.BLACK, "作品内は黒")
		var edge := area.position + Vector2(4, 4)
		_check(pixels.get_pixelv(Vector2i(edge * scale)).is_equal_approx(Color("404040")), "作品外は灰色")
		var capture := OS.get_environment("VAHREN_BAND_CAPTURE")
		if not capture.is_empty():
			pixels.save_png(capture if extent.x == 1920 else capture.get_basename() + "-small.png")
	var menu := (board.find_child("StoryPanelView", true, false) as MenuButton).get_popup()
	for i in menu.item_count:
		if menu.get_item_text(i) == "ヒストグラム":
			menu.id_pressed.emit(menu.get_item_id(i))
	await create_timer(0.35).timeout
	await _settle()
	var channels: Array = board._histogram.channels
	_check(channels.size() == 4 and channels[0][0] > 14000 and channels[1][0] > 14000 and channels[2][0] > 14000, "ヒストグラムでも背景は黒")
	var expanded := OS.get_environment("VAHREN_BAND_CAPTURE")
	if not expanded.is_empty():
		root.get_texture().get_image().save_png(expanded.get_basename() + "-expanded.png")
	board.free()
	var canvas := preload("res://scripts/strategy/cutscene_canvas.gd").new()
	root.add_child(canvas)
	canvas.size = Vector2(480, 480)
	await _settle()
	_check(root.get_texture().get_image().get_pixel(20, 20).is_equal_approx(Color("10171f")), "通常再生は従来色")
	canvas.editor_backdrop = true
	canvas.queue_redraw()
	for bounds in [Vector2(480, 480), Vector2(640, 180)]:
		canvas.size = bounds
		await _settle()
		var rendered := root.get_texture().get_image()
		var margin := Vector2i(0, 105) if bounds.x == 480 else Vector2i(160, 0)
		var inset := Vector2i(0, 2) if margin.y else Vector2i(2, 0)
		var corner := margin + Vector2i(10, 10) - inset * 5
		_check(rendered.get_pixelv(corner - inset).is_equal_approx(Color("404040")), "余白側")
		_check(rendered.get_pixelv(corner + inset) == Color.BLACK, "映像側")
	canvas.free()
	print("プレビュー背景 成功 %d 失敗 %d" % [passed, failed])
	quit(int(failed > 0))
