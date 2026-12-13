extends "res://tests/editor_issue_1645_layer_snap.gd"


func run() -> void:
	root.mode = Window.MODE_WINDOWED
	var path := OS.get_environment("VAHREN_BAND_CAPTURE")
	for extent in [Vector2i(1920, 1080), Vector2i(1366, 768)]:
		root.size = extent
		await _settle()
		var board := Board.new()
		root.add_child(board)
		board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		board.edit_shot({"duration": 40.0, "layer_order": "free", "tracks": [
			{"id": "a", "kind": "text", "layer": 1, "start": 100.0 / 60, "end": 140.0 / 60, "properties": {"text": "船着き場"}}]})
		board.select_track(0)
		await _settle()
		var line := board._timeline
		line.set_scale_level(18)
		line.scroll_to_time(0.0)
		await _settle()
		var y := row_y(board, "a")
		for frame in [100, 120, 139]:
			var start := Vector2(line.pixel(frame / 60.0), y)
			for direction in [-1, 1]:
				board.seek(22.0 / 60)
				button(line, start, true)
				move(line, start + Vector2(3 * direction, 3))
				check(not line._band_moved, "3×3は押下のまま")
				button(line, start + Vector2(3 * direction, 3), false)
				check(not board.can_undo_edit() and is_equal_approx(band(board, "a").start, 100.0 / 60), "3pxで離しても履歴なし")
				board.seek(22.0 / 60)
				button(line, start, true)
				move(line, start + Vector2(4, 0) if direction > 0 else start + Vector2(0, -4))
				check(line._band_moved, "4pxで開始")
				var near := start + Vector2(direction, 0)
				move(line, near)
				button(line, near, false)
				var track := band(board, "a")
				var first: int = 100 if frame == 139 else 100 + direction
				var last: int = 140 if frame == 100 else 140 + direction
				check(is_equal_approx(track.start, first / 60.0) and is_equal_approx(track.end, last / 60.0), "戻して1px " + str([frame, direction]))
				check(board.undo_edit(), "1回で戻す")
				await _settle()
		var shot := board.shot.duplicate(true)
		shot.tracks.append({"id": "b", "kind": "text", "layer": 3, "start": 145.0 / 60, "end": 200.0 / 60, "properties": {"text": "到着"}})
		board.edit_shot(shot)
		board.select_track(0)
		board.seek(22.0 / 60)
		await _settle()
		line.set_scale_level(18)
		line.scroll_to_time(0.0)
		await _settle()
		var body := Vector2(line.pixel(2.0), row_y(board, "a"))
		var below := body + Vector2(0, line.row_height)
		button(line, body, true)
		move(line, below)
		await _settle()
		if path:
			root.get_texture().get_image().save_png(path if extent.x == 1920 else path.get_basename() + "-small.png")
		button(line, below, false)
		check(band(board, "a").layer == 2 and is_equal_approx(band(board, "a").start, 105.0 / 60), "真下の段でも右端を吸着")
		board.free()
	print("帯ドラッグ開始 成功 %d 失敗 %d" % [passed, failed])
	quit(int(failed > 0))
