extends "res://tests/editor_issue_1645_layer_snap.gd"


# 保存された実機の frame と同じく最終表示コマを含めて比較する。
func _frames(track: Dictionary) -> Array:
	return [roundi(track.start * 60), roundi((Board.Cuts.key_origin(track) + track.midpoints[0]) * 60), roundi(track.end * 60) - 1]


func run() -> void:
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(1920, 1080)
	await _settle()
	var board := Board.new()
	root.add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	board.edit_shot({"duration": 40.0, "layer_order": "free", "tracks": [
		{"id":"a", "kind":"text", "layer":1, "start":100.0/60, "end":140.0/60,
		"midpoints":[20.0/60], "properties":{"text":"渡し場"}}]})
	board.select_track(0)
	board.seek(22.0/60)
	await _settle()
	var line := board._timeline
	line.set_scale_level(18)
	line.scroll_to_time(0.0)
	await _settle()
	var path := OS.get_environment("VAHREN_BAND_CAPTURE")
	var cases := []
	for offset in [-2, 0, 2]:
		for shift in [false, true]:
			for dx in [2, 3, 4, 5, -5]:
				var frames := 0 if dx < 4 and dx > 0 else 1
				if dx < 0:
					frames = -2 if offset == 0 else -1
				cases.append([offset, shift, dx, 0, dx, frames])
	for sample in [[100,0,100,18], [-100,0,-100,-19], [4,0,-1,-1], [0,4,-1,-1], [3,3,-1,0], [3,3,3,0], [4,0,0,0]]:
		cases.append([0, false] + sample)
	for data in cases:
		line._drag_scale = 4.0
		var start := Vector2(line.LABELS + 480 + data[0], row_y(board,"a"))
		var goal := start + Vector2(data[4],0)
		var change: int = data[5]
		var expected := [100 + (change if data[1] and data[0] < 0 else 0), 120 + change,
			139 + (change if data[1] and data[0] >= 0 else 0)]
		button(line,start,true)
		move(line,start + Vector2(data[2],data[3]),data[1])
		move(line,goal,data[1])
		check(_frames(line._points.shown(board._current())) == expected, "予告 " + str(data))
		if path and data == [0,true,-5,0,-5,-2]:
			await _settle()
			root.get_texture().get_image().save_png(path)
		button(line,goal,false,data[1])
		check(_frames(board._current()) == expected, "確定 " + str(data) + str(_frames(board._current())))
		if change:
			check(board.undo_edit(), "取消")
			await _settle()
		else:
			check(not board.can_undo_edit(), "微動は履歴なし")
	# 設定欄の時間バー経由でも、中間点を最終表示のコマに重ねない。
	var panel := board._inspector
	var transform: Transform2D = panel.strip.get_global_transform_with_canvas()
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.position = transform * Vector2(6 + panel._time_width() / 2, 15)
	press.global_position = press.position
	press.pressed = true
	root.push_input(press, true)
	var motion := InputEventMouseMotion.new()
	motion.position = transform * Vector2(6 + panel._time_width(), 15)
	motion.global_position = motion.position
	motion.button_mask = MOUSE_BUTTON_MASK_LEFT
	root.push_input(motion, true)
	press.position = motion.position
	press.global_position = press.position
	press.pressed = false
	root.push_input(press, true)
	check(_frames(board._current()) == [100,138,139], "設定欄からの移動上限 " + str(_frames(board._current())))
	board.free()
	print("中間点の倍率 成功 ",passed," 失敗 ",failed)
	quit(int(failed>0))
