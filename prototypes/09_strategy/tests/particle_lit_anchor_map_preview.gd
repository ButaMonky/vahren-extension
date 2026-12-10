# 地図下見の時間目盛りを操作し、同じ地点に結んだ粒子を真上・斜めの両方で調べる。
extends RefCounted

const RIVER := Vector2(12.5, 9.5)
const TIMES := [0.35, 0.75, 1.30, 0.35]
const Cuts := preload("res://scripts/strategy/cutscene_sample.gd")


static func verify(tree: SceneTree, shot: Dictionary, check: Callable) -> void:
	var editor = load("res://scenes/editor.tscn").instantiate()
	tree.root.add_child(editor)
	await tree.process_frame
	editor.new_tab(24, 18)
	editor.map.points["river"] = RIVER
	editor.set_mode("gimmick")
	var tool = editor.tools[editor._tool_numbers.tool_gimmick]
	editor.new_gimmick_doc("", {"format": "vahren-gimmick", "version": 1, "name": "河原の灯",
			"start": {"type": "time", "t": 0.0}, "tracks": [{"type": "cutscene", "at": 0.0, "shot": shot.duplicate(true)}]})
	tool.select_event(editor.gimmick_docs.size() - 1)
	tool.select(0)
	var split = editor.split_view
	split.set_enabled(true)
	split.set_linked(false)
	for kind: String in ["top", "iso"]:
		split.activate_kind(kind)
		split.look_at(RIVER)
	tool._timeline.px_per_sec = 120.0
	tool._timeline.scroll = 0.0
	await tree.process_frame
	await tree.process_frame
	await _exercise(tree, editor, tool, check)
	tool.stop()
	editor.queue_free()
	await tree.process_frame


static func _exercise(tree: SceneTree, editor: Node, tool, check: Callable) -> void:
	var expected: Array[Vector2] = []
	for kind: String in ["top", "iso"]:
		var pane = editor.split_view.pane(kind)
		expected.append(pane.get_global_transform_with_canvas() * pane.project_ground(RIVER))
	check.call(expected[0].distance_to(expected[1]) > 100, "真上・斜めで河原を異なる画面位置に投影")
	var initial: Array[Image] = []
	var active: Array[Vector2i] = []
	var start_points := PackedVector3Array()
	for i in TIMES.size():
		var at := float(TIMES[i])
		await _scrub(tree, tool, at)
		var canvas = tool._gv._cutscene if tool._gv != null else null
		var valid := canvas != null and absf(tool.time - at) < 0.016 and absf(canvas.seconds - at) < 0.045
		check.call(valid, "地図下見の目盛りを%.2f秒へドラッグ" % at)
		if not valid: return
		if i != 0 and i != TIMES.size() - 1: continue
		var views: Array = canvas._particle_map_views.get("world_smoke", [])
		var matches := views.size() == 2
		if matches:
			for index in 2:
				matches = matches and views[index].at.distance_to(expected[index]) < 0.6 \
						and views[index].clip.has_point(expected[index])
		check.call(matches, "河原の煙が両ペインの地面と一致（%s）" % ("初回" if i == 0 else "巻き戻し後"))
		if not matches: return
		var points := PackedVector3Array()
		for frame: Dictionary in canvas._pose.get("particles", []):
			if frame.id == "world_smoke":
				points = Cuts.particle_points(frame)
				break
		check.call(not points.is_empty(), "河原の煙が0.35秒に生存")
		if points.is_empty(): return
		if i == 0:
			start_points = points
			var offset := Vector2(points[0].x - Cuts.CHANNELS.particle.x, points[0].y - Cuts.CHANNELS.particle.y)
			for index in 2:
				active.append(Vector2i((expected[index] + offset * float(views[index].zoom)).round()))
			if DisplayServer.get_name() != "headless": initial = await _patches(tree, active)
		else:
			check.call(points == start_points, "衝突と消滅を越えて戻ると地図の粒子の位置・透明度が復元")
			if DisplayServer.get_name() != "headless":
				var restored := await _patches(tree, active)
				var capture := OS.get_environment("VAHREN_ANCHOR_MAP_CAPTURE")
				if not capture.is_empty():
					check.call(tree.root.get_texture().get_image().save_png(capture) == OK, "河原の粒子と光を映す真上・斜めの画面を記録")
				check.call(_match(initial, restored), "真上・斜めの両方で、元の煙と光の画素に戻る")
				# 同じ時刻でこの粒子帯だけ非表示にし、背景が同じだけの画像比較を避ける。
				canvas.set_preview_tracks({"world_smoke": true}, {}, "")
				canvas.seek(canvas.seconds)
				var without := await _patches(tree, active)
				for index in 2:
					check.call(_changed(restored[index], without[index]), "%sの実画面に河原の煙が描かれた" % ["真上", "斜め"][index])


static func _scrub(tree: SceneTree, tool, at: float) -> void:
	var line = tool._timeline
	var transform: Transform2D = line.get_global_transform_with_canvas()
	var start := transform * Vector2(line.t_to_x(maxf(0.1, tool.time)), 10.0)
	var finish := transform * Vector2(line.t_to_x(at), 10.0)
	var hover := InputEventMouseMotion.new()
	hover.position = start
	hover.global_position = start
	tree.root.push_input(hover, true)
	for down in [true, false]:
		var button := InputEventMouseButton.new()
		button.button_index = MOUSE_BUTTON_LEFT
		button.pressed = down
		button.position = start if down else finish
		button.global_position = button.position
		tree.root.push_input(button, true)
		if down:
			var drag := InputEventMouseMotion.new()
			drag.button_mask = MOUSE_BUTTON_MASK_LEFT
			drag.position = finish
			drag.global_position = finish
			drag.relative = finish - start
			tree.root.push_input(drag, true)
	await tree.process_frame
	await tree.process_frame


static func _patches(tree: SceneTree, centers: Array[Vector2i]) -> Array[Image]:
	await tree.process_frame
	await RenderingServer.frame_post_draw
	var image: Image = tree.root.get_texture().get_image()
	var result: Array[Image] = []
	for center in centers:
		var area := Rect2i(center - Vector2i(14, 14), Vector2i(29, 29))
		result.append(image.get_region(area.intersection(Rect2i(Vector2i.ZERO, image.get_size()))))
	return result


static func _match(before: Array[Image], after: Array[Image]) -> bool:
	return before.size() == 2 and after.size() == 2 and not _changed(before[0], after[0]) and not _changed(before[1], after[1])


static func _changed(first: Image, second: Image) -> bool:
	if first.get_size() != second.get_size(): return true
	var changed := 0
	for y in first.get_height():
		for x in first.get_width():
			var a := first.get_pixel(x, y)
			var b := second.get_pixel(x, y)
			if maxf(absf(a.r - b.r), maxf(absf(a.g - b.g), absf(a.b - b.b))) > 0.04:
				changed += 1
	return changed >= 4
