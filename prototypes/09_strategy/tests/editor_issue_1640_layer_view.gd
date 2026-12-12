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
	var top: float = line.HEADER
	_check(line._stamp(7.1666) == "00:00:07.16" and line._stamp(3601.25) == "01:00:01.25", "時分秒と百分の一秒")
	_check(line._subdivisions(4.0 / 60.0, 1800.0) == 4, "1コマ30pxのとき4コマを4分割")
	for extent in [Vector2i(1366, 768), Vector2i(1920, 1080)]:
		root.size = extent
		await _settle()
		var origin := line.get_global_rect().position
		var pixels := root.get_texture().get_image()
		var scale := Vector2(pixels.get_size()) / root.get_visible_rect().size
		var x := line.pixel(1.5)
		var y := top + 0.5 * line.ROW
		var first := pixels.get_pixelv(Vector2i((origin + Vector2(x, y)) * scale))
		var second := pixels.get_pixelv(Vector2i((origin + Vector2(x, y + 32)) * scale))
		_check(first.b > first.r + 0.3 and second.b > second.r + 0.3, "実描画の段間隔32論理px")
		var at := Vector2i((origin + Vector2(line.pixel(board.time), y)) * scale)
		var red := false
		for offset in range(-1, 2):
			var ink := pixels.get_pixelv(at + Vector2i(offset, 0))
			red = red or ink.r > ink.b + 0.2
		_check(red, "時刻位置に赤い再生線")
		for slot in 2:
			var point := Vector2(x, y + slot * 32)
			_check(line._band_hit(point) == line.BandHit.BODY and line._hit_track == slot, "表示と操作の一致")
		_check(line._band_hit(Vector2(x, top + 32)) == line.BandHit.OUTSIDE, "段の境界で帯をつかまない")
	var capture := OS.get_environment("VAHREN_BAND_CAPTURE")
	if not capture.is_empty():
		root.get_texture().get_image().save_png(capture)
	board.free()
	print("レイヤー表示 成功 %d 失敗 %d" % [passed, failed])
	quit(int(failed > 0))
