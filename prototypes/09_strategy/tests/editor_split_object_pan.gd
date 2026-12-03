# #428 と同じ二画面で、手置き物がゼロと三千の場合の中ドラッグを分けて計測する。
extends "res://tests/editor_authoring_scale_baseline.gd"


func _initialize() -> void:
	await settle()
	root.mode = Window.MODE_WINDOWED
	root.borderless = true
	root.size = Vector2i(1920, 1080)
	var pointer := root.get_mouse_position()
	temp_dir = OS.get_temp_dir().path_join("split-pan-430-%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()])
	DirAccess.make_dir_recursive_absolute(temp_dir)
	await start_editor()
	split = ed.split_view
	print("pan environment %s | %s | vsync=%d | fps=%d" % [root.size, RenderingServer.get_video_adapter_name(),
		DisplayServer.window_get_vsync_mode(), Engine.max_fps])
	if OS.get_environment("VAHREN_SPLIT_PAN_ONLY_VISUALS").is_empty():
		for count: int in [0, OBJECT_LIMIT]:
			await _measure_pan(count)
	await _check_objects()
	ed.free()
	await settle()
	root.warp_mouse(pointer)
	for file: String in DirAccess.get_files_at(temp_dir):
		DirAccess.remove_absolute(temp_dir.path_join(file))
	DirAccess.remove_absolute(temp_dir)
	print("editor_split_object_pan: 成功 %d、失敗 %d" % [ok, ng])
	quit(int(ng != 0))


# 比較する地図の大きさ、物の種類、配置間隔は #428 と同じ。
func _pan_map(count: int) -> Dictionary:
	var raw := SampleMap.blank_dict(128, 108)
	raw.objects = []
	for y in range(2, 106, 2):
		for x in range(2, 126, 2):
			if raw.objects.size() < count:
				raw.objects.append({"id": "tree_round" if (x + y) % 6 else "street_lamp", "x": x, "y": y})
	return raw


func _measure_pan(count: int) -> void:
	ed.replace_map(_pan_map(count), false)
	ed.set_mode("object")
	split.set_enabled(true)
	check("手置き物が%d個の二画面" % count, ed.map.objects.size() == count)
	var scenery: int = ed.map.objects.filter(func(ob: Dictionary) -> bool: return ob.def.get("scenery", false)).size()
	print("pan objects=%d regular=%d scenery=%d diagnostics=%s" % [count, count - scenery, scenery,
		OS.get_environment("VAHREN_SPLIT_PAN_DIAGNOSTICS")])
	for side: String in SIDES:
		await fit_side(side)
		split.activate_kind(side)
		ed.look_at_cell(Vector2(64, 54))
		ed.camera.force_update_scroll()
		await settle()
		var p: Vector2 = section_rect(side).get_center() + Vector2(-75, 50)
		await motion(p, root.get_mouse_position())
		var pane = split.pane(side)
		var before: Vector2 = pane.map_center
		mouse(p, true, false, false, false, MOUSE_BUTTON_MIDDLE)
		var input := PackedFloat64Array()
		var frame := PackedFloat64Array()
		var top_build := PackedFloat64Array()
		var iso_build := PackedFloat64Array()
		for step in WARM + SAMPLES:
			var next := p + Vector2(3, 1)
			var event := InputEventMouseMotion.new()
			event.position = next
			event.global_position = next
			event.relative = next - p
			event.button_mask = MOUSE_BUTTON_MASK_MIDDLE
			await RenderingServer.frame_post_draw
			var cpu_before := _draw_cpu()
			var started := Time.get_ticks_usec()
			root.push_input(event, true)
			var returned := Time.get_ticks_usec()
			await RenderingServer.frame_post_draw
			var finished := Time.get_ticks_usec()
			var cpu_after := _draw_cpu()
			if step >= WARM:
				input.append((returned - started) / 1000.0)
				frame.append((finished - started) / 1000.0)
				top_build.append((cpu_after.x - cpu_before.x) / 1000.0)
				iso_build.append((cpu_after.y - cpu_before.y) / 1000.0)
			p = next
		var moved: Vector2 = pane.map_center
		check("%d個・%sの中ドラッグで位置が変わる" % [count, side], moved.distance_to(before) > 1.0)
		var label := "pan %d %s" % [count, side]
		_report(label + " input", input)
		_report(label + " presented", frame)
		if not OS.get_environment("VAHREN_SPLIT_PAN_DIAGNOSTICS").is_empty():
			_report(label + " build top", top_build)
			_report(label + " build iso", iso_build)
		if count == OBJECT_LIMIT:
			# 掴んだまま同じ刻みで逆方向に動かす。ボタンを押し直す試験とは分ける。
			for reverse in SAMPLES:
				var next := p - Vector2(3, 1)
				_middle_step(p, next)
				await RenderingServer.frame_post_draw
				p = next
			check("%sで逆ドラッグすると地図が前の方へ戻る" % side,
				pane.map_center.distance_to(before) < moved.distance_to(before))
		mouse(p, false, false, false, false, MOUSE_BUTTON_MIDDLE)
		await settle()

	_capture(await rendered(), "objects-%d.png" % count)


func _middle_step(first: Vector2, last: Vector2) -> void:
	var event := InputEventMouseMotion.new()
	event.position = last
	event.global_position = last
	event.relative = last - first
	event.button_mask = MOUSE_BUTTON_MASK_MIDDLE
	root.push_input(event, true)


# 計測時だけ同じ箇所を計時した別コピーを使用する。
func _draw_cpu() -> Vector2i:
	return Vector2i(split.pane("top").get_meta("object_draw_usec", 0), split.pane("iso").get_meta("object_draw_usec", 0))


# 縦長の物が重なった画素、下見の最前面、変更に追随する足元を比べる。
func _check_objects() -> void:
	var far := {"id": "tree_round", "x": 14, "y": 11, "scale": 2.5}
	var near := {"id": "street_lamp", "x": 15, "y": 12, "scale": 2.5}
	var cell := Vector2i(15, 12)
	var frames: Array[Image] = []
	for objects: Array in [[], [far], [near], [near, far]]:
		await _object_fixture(objects, cell)
		frames.append(await rendered())
	var iso := local_patch("iso", cell, 200).grow(-3)
	check("斜めは前後二つの物が重なり、手前にある縦長の街灯が前に描かれる",
		_front_pixels(frames, iso) > 10)
	var top_probe := local_patch("top", cell, 26)
	check("真上の占有範囲が背景と別に描かれる", _outline_pixels(frames[3], top_probe) > 20)

	_capture(frames[3], "object-appearance.png")
	var tool = ed.tools[ed.tool_i]
	tool._choose_mode(tool.Mode.SELECT)
	await tap(screen_at("top", cell))
	var selected: bool = not tool.object_selection.selected.is_empty() \
		and ed.map.objects[tool.object_selection.selected[0]].id == "street_lamp"
	check("真上の実クリックで街灯を選べる", selected)
	var highlights := await rendered()
	for side: String in SIDES:
		check("%sでも選択が手置き物の上に表示される" % side,
			changed_pixels(frames[3], highlights, local_patch(side, cell, 45), 2) > 0)
	await _send_editor_key(KEY_RIGHT)
	check("画面から選んだ物が一マス動く", _has_object_at("street_lamp", cell + Vector2i.RIGHT))
	var moved := await rendered()
	for side: String in SIDES:
		check("%sで移動後の描画に更新される" % side,
			changed_pixels(highlights, moved, local_patch(side, cell, 135), 2) > 4)
	await _send_editor_key(KEY_Z, true)
	check("移動の取り消しで同じ足元へ戻る", _has_object_at("street_lamp", cell))
	tool._choose_mode(tool.Mode.REMOVE)
	await motion(section_rect("top").position + Vector2(-22, 45), root.get_mouse_position())
	var returned := await rendered()
	for side: String in SIDES:
		check("%sの物の画素が移動の取り消しで戻る" % side,
			changed_pixels(frames[3], returned, local_patch(side, cell, 120), 2) == 0)

	var target := cell + Vector2i(3, 2)
	await motion(screen_at("top", target), root.get_mouse_position())
	ed.set_process(false)
	for side: String in SIDES:
		split.pane(side)._marks.queue_redraw()
	var before := await rendered()
	tool.current = "street_lamp"
	tool._choose_mode(tool.Mode.PLACE)
	for side: String in SIDES:
		split.pane(side)._marks.queue_redraw()
	var preview := await rendered()
	for side: String in SIDES:
		check("%sで配置下見が見え、まだ確定した物は二個" % side,
			ed.map.objects.size() == 2 and changed_pixels(before, preview, local_patch(side, target, 70), 2) > 0)
	ed.set_process(true)
	await _ground_and_zoom(cell)
	await _edge_pan(cell)
	await _cancel_recorded_height(cell)


# 選択した物へのショートカットを、編集画面のキー処理へ渡す。
func _send_editor_key(code: Key, ctrl := false) -> void:
	var focus := root.gui_get_focus_owner()
	if focus != null:
		focus.release_focus()
	var event := InputEventKey.new()
	event.keycode = code
	event.ctrl_pressed = ctrl
	event.pressed = true
	ed._unhandled_input(event)
	await settle()


func _object_fixture(objects: Array, focus: Vector2i) -> void:
	var raw := SampleMap.blank_dict(32, 26)
	raw.objects = objects
	ed.replace_map(raw, false)
	ed.set_mode("object")
	split.set_enabled(true)
	ed.tools[ed.tool_i]._choose_mode(ed.tools[ed.tool_i].Mode.REMOVE)
	for side: String in SIDES:
		split.activate_kind(side)
		ed.set_zoom_scale(2.0)
		split.sync()
		ed.look_at_cell(Vector2(focus) + Vector2.ONE * 0.5)
		ed.camera.force_update_scroll()
		split.sync()
	await motion(section_rect("top").position + Vector2(-22, 45), root.get_mouse_position())


func _has_object_at(id: String, cell: Vector2i) -> bool:
	return ed.map.objects.any(func(ob: Dictionary) -> bool:
		return ob.id == id and Vector2i(ob.x, ob.y) == cell)


func _front_pixels(frames: Array[Image], region: Rect2) -> int:
	var count := 0
	var bounds := Rect2i(region).intersection(Rect2i(Vector2i.ZERO, frames[0].get_size()))
	for y in range(bounds.position.y, bounds.end.y):
		for x in range(bounds.position.x, bounds.end.x):
			var bg := frames[0].get_pixel(x, y)
			var far := frames[1].get_pixel(x, y)
			var near := frames[2].get_pixel(x, y)
			if far != bg and near != bg and near != far and frames[3].get_pixel(x, y) == near:
				count += 1
	return count


func _outline_pixels(image: Image, region: Rect2) -> int:
	var count := 0
	var bounds := Rect2i(region).intersection(Rect2i(Vector2i.ZERO, image.get_size()))
	for y in range(bounds.position.y, bounds.end.y):
		for x in range(bounds.position.x, bounds.end.x):
			var ink := image.get_pixel(x, y)
			if absf(ink.r - 0.90) < 0.02 and absf(ink.g - 0.88) < 0.02 and absf(ink.b - 0.79) < 0.02:
				count += 1
	return count


func _ground_and_zoom(cell: Vector2i) -> void:
	ed.set_mode("height")
	split.activate_kind("top")
	ed.look_at_cell(Vector2(cell - Vector2i(2, 1)) + Vector2.ONE * 0.5)
	split.sync()
	await key(KEY_P)
	await mode(0)
	await number("HeightBrushSize", 1)
	await number("PaintOpacity", 100)
	var old_height: int = ed.map.h_at(cell)
	ed._height_ui.set_paint_height(old_height + 3)
	var old_point := screen_at("iso", cell)
	await motion(section_rect("top").position + Vector2(-22, 45), root.get_mouse_position())
	var before := await rendered()
	await tap(screen_at("top", cell))
	await motion(section_rect("top").position + Vector2(-22, 45), root.get_mouse_position())
	var after := await rendered()
	check("真上の高さ筆で物の足場を上げられる", ed.map.h_at(cell) > old_height)
	var lamp_old := _lamp_centroid(before)
	var lamp_new := _lamp_centroid(after)
	var displacement := screen_at("iso", cell) - old_point
	check("斜めで街灯の灯りそのものが新しい足場へ移る", lamp_old != Vector2.ZERO and lamp_new != Vector2.ZERO
		and displacement.y < -5.0 and (lamp_new - lamp_old).distance_to(displacement) < 2.0)
	if (lamp_new - lamp_old).distance_to(displacement) >= 2.0:
		print("lamp movement %s; terrain %s; start %s; end %s" % [lamp_new - lamp_old, displacement, lamp_old, lamp_new])
	await _send_editor_key(KEY_Z, true)
	check("高さの取り消しで物の支点が元の高さに戻る",
		ed.map.h_at(cell) == old_height and screen_at("iso", cell).distance_to(old_point) < 0.1)
	ed.set_mode("object")
	var tool = ed.tools[ed.tool_i]
	tool._choose_mode(tool.Mode.REMOVE)
	for side: String in SIDES:
		split.activate_kind(side)
		var pane = split.pane(side)
		var base_zoom: float = pane.zoom_value
		var initial := await rendered()
		ed.set_zoom_scale(base_zoom * 1.3)
		split.sync()
		ed.look_at_cell(Vector2(cell) + Vector2.ONE * 0.5)
		split.sync()
		var scaled := await rendered()
		check("%sでズームを変えると物が描き直される" % side, pane.zoom_value > base_zoom
			and changed_pixels(initial, scaled, local_patch(side, cell, 90), 2) > 5)


# 街灯の固有の暖色だけを測り、地面や前にある木の画素を混ぜない。
func _lamp_centroid(image: Image) -> Vector2:
	var bounds := Rect2i(section_rect("iso").grow(-8)).intersection(Rect2i(Vector2i.ZERO, image.get_size()))
	var away := Vector2.ZERO
	var count := 0
	for y in range(bounds.position.y, bounds.end.y):
		for x in range(bounds.position.x, bounds.end.x):
			var pixel := image.get_pixel(x, y)
			if pixel.r > 0.91 and pixel.g > 0.78 and pixel.b > 0.42 and pixel.b < 0.79:
				away += Vector2(x, y)
				count += 1
	return away / count if count else Vector2.ZERO


func _edge_pan(cell: Vector2i) -> void:
	split.activate_kind("top")
	var pane = split.pane("top")
	ed.set_zoom_scale(3.0)
	split.sync()
	var pane_rect := section_rect("top")
	var cell_px: float = pane.zoom_value * ed.TOP_CELL
	var radius := pane_rect.size.x * 0.5 / cell_px
	ed.look_at_cell(Vector2(cell) + Vector2.ONE * 0.5 - Vector2(radius + 0.75, 0))
	split.sync()
	await settle()
	var offscreen := screen_at("top", cell)
	var pointer := pane_rect.get_center()
	await swipe(pointer, pointer - Vector2(cell_px * 1.4, 0), MOUSE_BUTTON_MIDDLE)
	var visible := screen_at("top", cell)
	var image := await rendered()
	check("端の外の物が中ドラッグで入ると真上の輪郭が現れる",
		offscreen.x > pane_rect.end.x and pane_rect.has_point(visible)
		and _outline_pixels(image, local_patch("top", cell, ceili(cell_px / 2.0 + 1.0))) > 10)


# ギミックの記録をやめると、高さの履歴番号を増やさず元の地盤へ戻る。
func _cancel_recorded_height(cell: Vector2i) -> void:
	await _object_fixture([{"id": "street_lamp", "x": cell.x, "y": cell.y, "scale": 2.0}],
		cell - Vector2i(2, 1))
	ed.set_mode("gimmick")
	var recorder = ed.tools[ed.tool_i]
	recorder.start_record(-1)
	split.activate_kind("top")
	await key(KEY_P)
	await mode(0)
	await number("HeightBrushSize", 1)
	await number("PaintOpacity", 100)
	var height: int = ed.map.h_at(cell)
	ed._height_ui.set_paint_height(height + 3)
	var base_frame := await rendered()
	var initial := _lamp_centroid(base_frame) - screen_at("iso", cell)
	await tap(screen_at("top", cell))
	await motion(section_rect("top").position + Vector2(-22, 44), root.get_mouse_position())
	var altered_frame := await rendered()
	var altered := _lamp_centroid(altered_frame) - screen_at("iso", cell)
	check("ギミック記録中の筆で足元と街灯が一緒に動く", ed.map.h_at(cell) > height
		and initial.distance_to(altered) < 3.0)
	var revision: int = ed.revision
	var cancel: Button
	for button: Button in ed._record_bar.find_children("*", "Button", true, false):
		if button.text == "やめる":
			cancel = button
			break
	var can_cancel := cancel != null and cancel.is_visible_in_tree()
	check("実際のギミック記録のやめるボタンを使う", can_cancel)
	if not can_cancel:
		return
	cancel.pressed.emit()
	await settle()
	var restored_frame := await rendered()
	var restored := _lamp_centroid(restored_frame) - screen_at("iso", cell)
	check("記録をやめると斜めの街灯も元の足元と一致する", ed.map.h_at(cell) == height
		and initial.distance_to(restored) < 3.0)
	print("record height result revision %d/%d; lamplight offsets %s/%s/%s" %
		[revision, ed.revision, initial, altered, restored])
