# 時間制御編集を AviUtl2 2.1.21a に合わせた所（マウスを載せた時の強調・Shift の動き・値の吸着・色）を確かめる。
# 本体の静的解析（aviutl2-ghidra の FUN_14006b610・FUN_14006c0f0・FUN_1400696b0・FUN_1400688c0・FUN_140069500）に合わせた。
extends "res://tests/editor_issue_1563_time_curve.gd"


func _run() -> void:
	root.gui_embed_subwindows = true
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(1920, 1080)
	await _settle()
	var board := Board.new()
	root.add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	board.edit_shot({"duration": 8.0, "layer_order": "free", "tracks": []})
	board.add_short_text()
	var data: Dictionary = board.shot.tracks[0]
	var length := float(data.end) - float(data.start)
	data.keys = {"x": [[0.0, 0.0, "linear_curve"], [length, 400.0, "linear"]]}
	data.time_curves = {"x": {"link": false, "points": [[0.0, 0.0, 0.1, 0.0], [0.5, 0.4, 0.1, 0.0], [1.0, 1.0, 0.1, 0.0]]}}
	board.edit_shot(board.shot.duplicate(true))
	board._panel_layout._set_open("curve", true)
	board.select_track(0)
	board.channel = "x"
	board.selected_key = 0
	board._rebuild()
	board.seek(float(data.start) + length * 0.25)
	await _settle()
	var panel := board._curve_panel
	var view: Variant = panel.graph._graph
	var origin: Vector2 = view.global_position
	_check(panel.curve_channel == "x" and view.is_visible_in_tree(), "物全体の曲線を編集")
	await _check_colors(view, origin)
	await _check_hover(view, origin)
	await _check_shift(board, view, origin)
	await _check_value_snap(board, view, origin)
	board.free()
	print("時間制御をAviUtl2に合わせる 成功 %d 失敗 %d" % [passed, failed])
	quit(int(failed > 0))


func _image() -> Image:
	await _settle()
	return root.get_texture().get_image()


func _close(a: Color, b: Color, limit := 0.05) -> bool:
	return absf(a.r - b.r) < limit and absf(a.g - b.g) < limit and absf(a.b - b.b) < limit


# 色：グラフの外は Background、中は Grouping。再生位置は FrameCursor の縦線で、上から下まで引く。
func _check_colors(view: Variant, origin: Vector2) -> void:
	var image: Image = await _image()
	var rect: Rect2 = view._plot_rect()
	_check(_close(image.get_pixelv(Vector2i(origin + Vector2(3, 3))), TimeControl.BACKGROUND), "グラフの外は Background（202020）")
	_check(_close(image.get_pixelv(Vector2i(origin + rect.position + Vector2(rect.size.x * 0.1, rect.size.y * 0.1))), TimeControl.GROUPING), "グラフの中は Grouping（383838）")
	var model: Dictionary = view.data()
	var x := int(origin.x + rect.position.x + rect.size.x * float(model.playhead))
	var red := 0
	for row in [int(origin.y + 2), int(origin.y + rect.size.y * 0.5), int(origin.y + view.size.y - 2)]:
		for dx in range(-1, 2):
			var pixel := image.get_pixel(x + dx, row)
			if pixel.r > pixel.g + 0.3:
				red += 1
				break
	_check(red == 3, "再生位置は縦線を上から下まで（FrameCursor）")


# 点の周りの明るい画素の数。
func _bright(image: Image, center: Vector2, limit: float, radius := 7) -> int:
	var count := 0
	for dx in range(-radius, radius + 1):
		for dy in range(-radius, radius + 1):
			var pixel := image.get_pixelv(Vector2i(center) + Vector2i(dx, dy))
			if pixel.get_luminance() > limit:
				count += 1
	return count


func _green(image: Image, center: Vector2, radius := 6) -> int:
	var count := 0
	for dx in range(-radius, radius + 1):
		for dy in range(-radius, radius + 1):
			var pixel := image.get_pixelv(Vector2i(center) + Vector2i(dx, dy))
			if pixel.g > 0.5 and pixel.g > pixel.r + 0.15:
				count += 1
	return count


# マウスを載せた点は AnchorSelect の大きめの丸で、載せた取っ手は同じ色の塗った丸で強調する。
func _check_hover(view: Variant, origin: Vector2) -> void:
	var points: Array = view.data().points
	var center: Vector2 = origin + view.plot_position(Vector2(points[1][0], points[1][1]))
	var handle: Vector2 = origin + view.plot_position(view.handle_position(points, 1, "out"))
	await _move(origin + view.plot_position(Vector2(0.9, 0.1)))
	var plain: Image = await _image()
	var plain_point := _bright(plain, center, 0.6)
	var plain_handle := _green(plain, handle)
	await _move(center + Vector2(1, 1))
	_check(view.hover_part == TimeControl.Part.POINT and view.hover_index == 1, "点の近く（12px 以内）で点に載る")
	var over: Image = await _image()
	_check(_bright(over, center, 0.6) > plain_point + 8, "載せた点は大きめの明るい丸になる %d→%d" % [plain_point, _bright(over, center, 0.6)])
	await _move(handle + Vector2(0, 1))
	_check(view.hover_part == TimeControl.Part.OUT and view.hover_index == 1, "取っ手に載る")
	var on_handle: Image = await _image()
	_check(_green(on_handle, handle) > plain_handle + 8, "載せた取っ手は AnchorIn の塗った丸 %d→%d" % [plain_handle, _green(on_handle, handle)])
	var start: Vector2 = origin + view.plot_position(Vector2.ZERO)
	await _move(start + Vector2(1, 0))
	_check(view.hover_part == TimeControl.Part.END and view.hover_index == 0, "始点にも載る")
	await _move(origin + view.plot_position(Vector2(0.9, 0.1)))
	_check(view.hover_part == TimeControl.Part.NONE, "離れると消える")


# Shift：点は縦か横の大きい方だけ、取っ手は水平か垂直にそろえる。
func _check_shift(board: Variant, view: Variant, origin: Vector2) -> void:
	var points: Array = view.data().points
	var center: Vector2 = origin + view.plot_position(Vector2(points[1][0], points[1][1]))
	await _shift_gesture(center, center + Vector2(6, -30))
	var moved: Array = view.data().points
	_check(_near(moved[1][0], points[1][0], 0.000001) and moved[1][1] > points[1][1] + 0.05, "Shift＋縦に大きく動かすと時間は変わらない")
	board.undo_edit()
	await _settle()
	points = view.data().points
	var handle: Vector2 = origin + view.plot_position(view.handle_position(points, 1, "out"))
	await _shift_gesture(handle, handle + Vector2(40, -8))
	moved = view.data().points
	_check(moved[1][3] == 0.0 and moved[1][2] > points[1][2], "Shift＋横に大きく動かすと取っ手は水平")
	board.undo_edit()
	await _settle()
	await _gesture(handle, handle + Vector2(40, -20), MOUSE_BUTTON_LEFT)
	moved = view.data().points
	_check(moved[1][3] > 0.0, "Shift なしは斜めにも動く")
	board.undo_edit()
	await _settle()


# 値は 0 か 1 の近い方と、ほかの点の値に吸着する。時間はほかの点の時間には吸着しない。
func _check_value_snap(board: Variant, view: Variant, origin: Vector2) -> void:
	var points: Array = view.data().points
	var center: Vector2 = origin + view.plot_position(Vector2(points[1][0], points[1][1]))
	var target: Vector2 = origin + view.plot_position(Vector2(points[1][0], 0.0)) + Vector2(0, -4)
	await _gesture(center, target, MOUSE_BUTTON_LEFT)
	_check(view.data().points[1][1] == 0.0, "値 0 の近く（8px 以内）で 0 に吸着")
	board.undo_edit()
	await _settle()
	var length_x: float = view._plot_rect().size.x
	await _gesture(center, center + Vector2(length_x * 0.5 - 4.0, 0), MOUSE_BUTTON_LEFT)
	var moved: Array = view.data().points
	_check(moved[1][0] < 1.0 - TimeCurve.MIN_GAP * 0.5, "終点の時間に吸着して重ならない")
	board.undo_edit()
	await _settle()


func _shift_gesture(start: Vector2, end: Vector2) -> void:
	for down in [true, false]:
		var point := start if down else end
		var motion := InputEventMouseMotion.new()
		motion.position = point
		motion.global_position = point
		motion.shift_pressed = true
		if not down:
			motion.button_mask = MOUSE_BUTTON_MASK_LEFT
			motion.relative = end - start
		root.push_input(motion, true)
		await process_frame
		var click := InputEventMouseButton.new()
		click.position = point
		click.global_position = point
		click.shift_pressed = true
		click.pressed = down
		click.button_index = MOUSE_BUTTON_LEFT
		if down:
			click.button_mask = MOUSE_BUTTON_MASK_LEFT
		root.push_input(click, true)
		await process_frame
	await _settle()
