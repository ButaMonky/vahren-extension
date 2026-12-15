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
			{"id": "a", "kind": "text", "layer": 1, "start": 100.0 / 60, "end": 140.0 / 60, "properties": {"text": "渡し場"}}]})
		board.select_track(0)
		await _settle()
		var line := board._timeline
		for level in [18, 20]:
			line.set_scale_level(level)
			line.scroll_to_time(0.0)
			await _settle()
			var y := row_y(board, "a")
			for item in [[100, 100, 22], [120, 100, 22], [120, 140, 182], [140, 140, 182]]:
				board.seek(item[2] / 60.0)
				# 2px/コマでは、同じコマの左の画素を押すと+9pxまで、右なら−9pxまで吸着する。
				# 右端は終了境界に加え、実機で押した最終コマの両画素も確かめる。
				var offsets := [0, -2, -1] if item[0] == 140 else [0, 1]
				for offset in (offsets if level == 20 else [0]):
					var extra := 9 if offset in [0, -2] else -9
					var start := Vector2(line.pixel(item[0] / 60.0) + offset, y)
					var target := start + Vector2(line.pixel(board.time) - line.pixel(item[1] / 60.0), 0)
					button(line, start, true)
					for gap in [-10, -9, -8, 8, 9, 10]:
						move(line, target + Vector2(gap, 0))
						var snapped: bool = absi(gap) == 8 or (level == 20 and gap == extra)
						var tag := str([extent, level, item, offset, gap])
						check((line._band_snap.get("time", -1.0) == board.time) == snapped, tag)
						if level == 20:
							var edge := 0 if item[1] == 100 else 1
							var expected: int = item[2] + (0 if snapped else 5 * signi(gap))
							check(roundi(line._band_guide[edge] * 60) == expected, "実機の境界 " + tag)
					var near := target - Vector2(8, 0)
					move(line, near, false, true)
					check(line._band_snap.is_empty(), "Alt解除")
					move(line, near)
					if path and level == 20 and offset == 0 and item == [120, 140, 182]:
						await _settle()
						root.get_texture().get_image().save_png(path if extent.x == 1920 else path.get_basename() + "-small.png")
					button(line, near, false)
					var result := band(board, "a")
					check(is_equal_approx(result.start if item[1] == 100 else result.end, board.time), "確定 " + str(item))
					check(board.undo_edit(), "戻す")
					await _settle()
					if level == 20:
						for gap in [-9, 9]:
							var dest := target + Vector2(gap, 0)
							button(line, start, true)
							move(line, dest)
							button(line, dest, false)
							var released := band(board, "a")
							var at: float = released.start if item[1] == 100 else released.end
							var frame: int = item[2] + (0 if gap == extra else 5 * signi(gap))
							check(roundi(at * 60) == frame, "9pxで確定 " + str([extent, item, offset, gap, at * 60]))
							check(board.undo_edit(), "9pxでの確定を取り消す")
							await _settle()
		# 固定帯をトリムしても素材の起点から中間点を求める。
		var extended := board.shot.duplicate(true)
		extended.tracks.append({"id": "b", "layer": 2, "kind": "text", "start": 20.0 / 60, "end": 5.0,
			"key_start": 0.0, "midpoints": [0.1, 200.0 / 60, 5.5], "properties": {"text": "返事"}})
		board.edit_shot(extended)
		board.select_track(0)
		board.seek(203.0 / 60)
		await _settle()
		line.set_scale_level(18)
		line.scroll_to_time(0.0)
		await _settle()
		var body := Vector2(line.pixel(2.0), row_y(board, "a"))
		button(line, body, true)
		for dx in [52, 60, 61, 62, 63, 71]:
			move(line, body + Vector2(dx, 0))
			var end := (200.0 if dx <= 61 else 203.0) / 60
			check(is_equal_approx(line._band_guide[1], end), "中間点と再生線の競合 " + str(dx))
		check(not line._layer_snap.times.has(0.1) and not line._layer_snap.times.has(5.5), "トリム外の中間点を除外")
		button(line, body, false)
		board.free()
	print("再生線吸着 成功 %d 失敗 %d" % [passed, failed])
	quit(int(failed > 0))
