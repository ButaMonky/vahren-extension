extends "res://tests/editor_issue_1645_ruler_clip.gd"


func _has_text(frame: Image, area: Rect2i) -> bool:
	for y in range(area.position.y, area.end.y):
		for x in range(area.position.x, area.end.x):
			var color := frame.get_pixel(x, y)
			if mini(color.r8, mini(color.g8, color.b8)) > 150:
				return true
	return false


func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	var fit := root.get_node("ScreenFit")
	if root.size_changed.is_connected(fit.fit):
		root.size_changed.disconnect(fit.fit)
	root.add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	board.edit_shot({"duration": 60.0, "layer_order": "free", "tracks": []})
	line = board._timeline
	var base := Face.regular()
	var path := OS.get_environment("VAHREN_BAND_CAPTURE")
	for extent in [Vector2i(1920, 1080), Vector2i(1366, 768)]:
		root.size = extent
		root.content_scale_size = extent
		await _settle()
		line.set_scale_level(16, 0.0)
		line.scroll_to_time(0.0)
		await _settle()
		var frame := _capture_clock()
		if path:
			frame.save_png(path if extent.x == 1920 else path.get_basename() + "-small.png")
		_check(Face.regular() == base, "共通の書体を保つ")
		_check(_has_text(frame, Rect2i(5, 4, 84, 21)), "見出しが読める")
		var width := Face.time_gauge().get_string_size("00:00:00.00", HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x
		var stride := maxi(1, ceili((width + 4) / 100))
		for tick in range(0, 6, stride):
			_check(_has_text(frame, Rect2i(98 + tick * 100, 1, 70, 15)), "時刻を描画 " + str(tick))
		if base is FontFile and base.get_font_name() == "Yu Gothic UI":
			# 実機のRootと最初の時刻。背景・外枠・再生線を除外。
			for sample in [[Rect2i(19, 5, 58, 18), 96, 14187, 58, 11], [Rect2i(98, 2, 66, 14), 32, 47770, 159, 5]]:
				var area: Rect2i = sample[0]
				var right := 0
				var top := area.end.y
				var total := 0.0
				for y in range(area.position.y, area.end.y):
					for x in range(area.position.x, area.end.x):
						var color := frame.get_pixel(x, y)
						var ink: float = (color.r8 + color.g8 + color.b8) / 3.0 - sample[1]
						total += ink
						if ink > 115:
							right = maxi(right, x)
							top = mini(top, y)
				print(extent, " ", area, " ", right, " ", top, " ", total)
				_check(right == sample[3] and top == sample[4], "右端と上端が実機と一致")
				_check(absf(total - sample[2]) < sample[2] * 0.16, "文字の濃さ")
		var wide := FontVariation.new()
		wide.base_font = base
		wide.spacing_glyph = 3
		Face._regular = wide
		line.queue_redraw()
		await _settle()
		var other := _capture_clock()
		_check(Face.time_gauge() == wide and _has_text(other, Rect2i(98, 1, 90, 15)), "代替書体を描画")
		var stamp := Rect2i(98, 1, 90, 15)
		_check(frame.get_region(stamp).get_data() != other.get_region(stamp).get_data(), "代替書体で時刻の字間が変わる")
		Face._regular = base
	board.free()
	print("目盛りの文字 成功 %d 失敗 %d" % [passed, failed])
	quit(int(failed > 0))
