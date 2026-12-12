# 時間目盛りと帯の実描画と当たり判定を確認する。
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


# 2解像度で帯の色と操作位置を照合する。
func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(1920, 1080)
	await _settle()
	var board := Board.new()
	root.add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	board.edit_shot({"duration": 8.0, "layer_order": "free", "tracks": []})
	board.add_short_text()
	board.seek(0.75)
	board.add_short_text()
	board.seek(1.25)
	var line := board._timeline
	_check(line.pixel(0) == 96.0 and is_zero_approx(line.time_at(96)), "見出しの幅と時刻0")
	for extent in [Vector2i(1366, 768), Vector2i(1920, 1080)]:
		root.size = extent
		await _settle()
		var origin := line.get_global_rect().position
		var pixels := root.get_texture().get_image()
		var scale := Vector2(pixels.get_size()) / root.get_visible_rect().size
		var y: float = line.HEADER + line.ROW / 2
		if extent.x == 1920:
			_check(pixels.get_pixelv(Vector2i(origin + Vector2(87, y))).is_equal_approx(Color("4a4a4a")), "見出しの地色")
			_check(pixels.get_pixelv(Vector2i(origin + Vector2(95, y))).is_equal_approx(Color("909090")), "右枠の色")
			_check(pixels.get_pixelv(Vector2i(origin + Vector2(94, y))).is_equal_approx(Color("6d6d6d")), "内枠の色")
		var text := false
		for x in range(4, 16):
			for dy in range(-6, 7):
				var color := pixels.get_pixelv(Vector2i((origin + Vector2(x, y + dy)) * scale))
				text = text or color.r > 0.7
		_check(text, "段名の左端")
		var left := pixels.get_pixelv(Vector2i((origin + Vector2(87, y)) * scale))
		var right := pixels.get_pixelv(Vector2i((origin + Vector2(105, y + 9)) * scale))
		_check(absf(left.r - left.b) < 0.12 and right.b > right.r + 0.3, "96pxの境界を挟んで見出しと帯")
		_check(line._band_hit(Vector2(95, y)) == line.BandHit.OUTSIDE, "見出しの末端で帯を動かさない")
		_check(line._band_hit(Vector2(96, y)) != line.BandHit.OUTSIDE, "帯の先端をつかめる")
		var capture := OS.get_environment("VAHREN_BAND_CAPTURE")
		if not capture.is_empty():
			pixels.save_png(capture if extent.x == 1920 else capture.get_basename() + "-small.png")
	board.edit_shot({"duration": 8.0, "layer_order": "free", "tracks": [
		{"id": "sound", "kind": "audio", "source": "res://assets/sounds/rain_loop.wav", "layer": 1, "start": 0.0, "end": 2.0, "locked": true, "properties": {}},
		{"id": "title", "kind": "text", "layer": 1, "start": 3.0, "end": 6.0, "locked": true, "properties": {"text": "題名"}}]})
	await _settle()
	for shown in [true, false]:
		var press := InputEventMouseButton.new()
		press.button_index = MOUSE_BUTTON_RIGHT
		press.position = Vector2(48, line.HEADER + 16)
		press.pressed = true
		line._gui_input(press)
		press.pressed = false
		line._gui_input(press)
		var popup := board._panel_layout.get_child(-1) as PopupMenu
		if popup == null:
			_check(false, "右クリックで開く")
			break
		var at := -1
		for i in popup.item_count:
			if popup.get_item_text(i) == "レイヤーの表示":
				at = i
		_check(at >= 0 and not popup.is_item_disabled(at) and popup.is_item_checked(at) == shown, "音声が先頭でも表示状態が一致")
		if at >= 0:
			popup.id_pressed.emit(popup.get_item_id(at))
		popup.hide()
		_check(board._preview_hidden_ids.has("title") == shown and not board._preview_hidden_ids.has("sound"), "映像のみ表示切替")
		await _settle()
	board.free()
	print("レイヤー見出し 成功 %d 失敗 %d" % [passed, failed])
	quit(int(failed > 0))
