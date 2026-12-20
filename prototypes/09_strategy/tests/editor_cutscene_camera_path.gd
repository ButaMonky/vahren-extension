# カメラの目印・画角・定規を動かし、保存した舞台を通常再生にも通す。
extends "res://tests/editor_cutscene_camera_shake.gd"

const GATE := Vector2(1410, 480)
const PERSON := Vector2(1740, 545)
const SCENE_TIME := 2.0
const CURSOR_CHECK := "camera-cursor"


func _run() -> void:
	root.size = Vector2i(1920, 1080)
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("receive="):
			var profile := OS.get_environment("VAHREN_CAMERA_PATH_PROFILE").replace("\\", "/").to_lower()
			_check(not profile.is_empty() and OS.get_user_data_dir().replace("\\", "/").to_lower().begins_with(profile + "/"),
				"別の新しいユーザーデータで再生")
			await _play(Marshalls.base64_to_utf8(argument.trim_prefix("receive=")), true)
			print("camera_path_receiver=%s runtime=%d/%d" % ["pass" if bad == 0 else "fail", good, bad])
			_print_counts()
			return
	var folder := OS.get_temp_dir().path_join("camera-path-%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()])
	DirAccess.make_dir_recursive_absolute(folder)
	var corrected := await _author(folder)
	if not corrected.is_empty() and CURSOR_CHECK not in OS.get_cmdline_user_args():
		_receive_in_new_profile(corrected)
	_remove_fixture(folder)
	_print_counts()


func _print_counts() -> void:
	print("editor_cutscene_camera_path: 成功 %d、失敗 %d" % [good, bad])
	quit(int(bad > 0))


func _author(folder: String) -> String:
	var source := folder.path_join("元の素材")
	DirAccess.make_dir_absolute(source)
	var gate := source.path_join("門.png")
	var person := source.path_join("人物.png")
	var city := source.path_join("街.png")
	var bell := source.path_join("鐘.wav")
	var background := Image.create_empty(128, 72, false, Image.FORMAT_RGBA8)
	background.fill(Color("#26394f"))
	background.fill_rect(Rect2i(48, 6, 36, 12), Color("#304b65"))
	if not _check(_image(gate, Color("#36dc53")) and _image(person, Color("#f76571"))
			and background.save_png(city) == OK and _write_bell(bell), "街、門、人物、鐘の素材を用意する"):
		return ""
	var shot := _shot(gate, person)
	shot.tracks[0].keys = {"x": [[0.0, 960.0], [SCENE_TIME, 1230.0, "out"], [3.5, 1700.0]],
		"y": [[0.0, 540.0], [SCENE_TIME, 510.0], [3.5, 550.0]],
		"zoom": [[0.0, 1.0], [SCENE_TIME, 1.2], [3.5, 1.6]]}
	shot.tracks[1].properties.x = GATE.x
	shot.tracks[1].properties.y = GATE.y
	shot.tracks[2].properties.x = PERSON.x
	shot.tracks[2].properties.y = PERSON.y
	shot.tracks[2].erase("mask")
	shot.tracks.append({"id": "city", "kind": "background", "start": 0.0, "end": 4.0,
		"source": city, "properties": {"scale": 1.5}})
	shot.tracks.append({"id": "shake", "kind": Cuts.CAMERA_SHAKE, "start": 0.8, "end": 1.8,
		"shake": {"strength": 36.0, "frequency": 5.0, "decay": 5.0}})
	if CURSOR_CHECK not in OS.get_cmdline_user_args():
		shot.tracks.append({"id": "bell", "kind": "audio", "start": 0.0, "end": 4.0, "source": bell,
			"properties": {"volume": 0.2, "pan": -40.0}})
	var editor := Workbench.new()
	root.add_child(editor)
	editor.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	editor.edit_shot(shot)
	editor.select_track(0)
	await process_frame
	if not _check(_press_named(editor, "StoryCameraPathMode"), "カメラを固定の全体下見で編集する切替"):
		editor.queue_free()
		return ""
	await process_frame
	var guide := editor.find_child("StoryCameraPathGuide", true, false) as Control
	if not _check(guide != null and guide.visible, "経路・画角・注目点のガイドを画面に表示"):
		editor.queue_free()
		return ""
	_seek(editor, SCENE_TIME)
	var screen_space := guide.get_global_transform_with_canvas()
	var world: Transform2D = guide.world
	var camera: Dictionary = Cuts.sample(shot, editor.time).camera
	var old_center := Vector2(camera.x, camera.y)
	if CURSOR_CHECK in OS.get_cmdline_user_args():
		await _check_camera_cursors(editor, guide, shot)
		editor.queue_free()
		return ""
	var before_drag: Dictionary = shot.tracks[0].keys.duplicate(true)
	var moved := GATE
	_drag_camera(screen_space * (world * old_center), screen_space * (world * moved))
	var after: Dictionary = Cuts.sample(shot, editor.time).camera
	var field := editor.find_child("StoryCameraKey_x", true, false) as SpinBox
	_check(absf(editor.time - SCENE_TIME) < 0.02 and Vector2(after.x, after.y).distance_to(moved) < 2.5
		and field != null and absf(field.value - moved.x) < 2.5 and guide.world == world,
		"注目点の実ドラッグでX/Yキーと数値が揃い、下見の背景は固定")
	_check(shot.tracks[0].keys.x[1][2] == "out", "既存のイージングを保つ")
	var rewound := editor.undo_edit()
	_check(rewound and shot.tracks[0].keys == before_drag, "注目点の1ドラッグを一度の履歴で戻せる")
	_check(editor.redo_edit() and guide.frame.get_center().distance_to(GATE) < 2.5, "やり直しで注目点も戻る")
	var frame: Rect2 = guide.frame
	var corner := frame.end
	var dragged := frame.get_center() + (corner - frame.get_center()) * 0.78
	_drag_camera(screen_space * (world * corner), screen_space * (world * dragged))
	var zoom: float = Cuts.sample(shot, SCENE_TIME).camera.zoom
	var zoom_number := editor.find_child("StoryCameraKey_zoom", true, false) as SpinBox
	_check(absf(zoom - 1.2 / 0.78) < 0.03 and zoom_number != null
		and absf(zoom_number.value - zoom) < 0.02, "画角の角をドラッグすると注目点を保ってズームと数値が変わる")
	if zoom_number != null:
		zoom_number.value = 1.7
		_check(absf(guide.frame.size.x - 1920.0 / 1.7) < 1.0, "数値からも画角が直ちに更新される")
	_seek(editor, 0.0)
	_click_camera(screen_space * (world * Vector2(1700, 550)))
	_check(absf(editor.time - 3.5) < 0.02 and editor._key_selection.size() == 1,
		"経路上のキーをクリックすると定規の再生位置とキー選択も移る")
	_drag_camera(screen_space * (world * Vector2(1700, 550)), screen_space * (world * PERSON))
	_check(Vector2(Cuts.sample(shot, 3.5).camera.x, Cuts.sample(shot, 3.5).camera.y).distance_to(PERSON) < 2.5,
		"二つ目の注目点を人物へ移す")
	_seek(editor, 0.0)
	_drag_camera(screen_space * (world * Vector2(960, 540)), screen_space * (world * Vector2(-230, 540)))
	_check(guide.exposed, "背景の外が画角に入ると、全体下見で印が付く")
	_check(editor.undo_edit() and not guide.exposed, "背景の外に出した編集を戻せる")
	editor.seek(1.0)
	var between: Rect2 = guide.frame
	_drag_camera(screen_space * (world * between.get_center()),
		screen_space * (world * (between.get_center() + Vector2(40, -30))))
	var camera_keys: Dictionary = shot.tracks[0].keys
	_check(camera_keys.x.size() == 4 and camera_keys.y.size() == 4 and camera_keys.zoom.size() == 3
		and camera_keys.x[1][0] == 1.0 and camera_keys.y[1][0] == 1.0,
		"キーの間で注目点を動かすと、その時刻のXとYのキーだけを作る")
	_check(editor.undo_edit(), "追加した座標キー二つも一回で戻せる")
	editor.seek(0.0)
	var state_at_start: Dictionary = shot.duplicate(true)
	var target_ui: Vector2 = screen_space * (guide.world * Vector2(860, 470))
	_view_pan(target_ui, target_ui + Vector2(28, 19))
	var translated: Transform2D = guide.world
	_check(translated.origin.distance_to(world.origin + Vector2(28, 19)) < 2.0
		and shot == state_at_start, "中ドラッグは広い舞台の見回しだけを動かす")
	_view_zoom(target_ui)
	_check(guide.world.x.x > translated.x.x and shot == state_at_start,
		"ホイールはキーを変えず、下見の倍率だけを上げる")
	_press_named(editor, "StoryCameraPathReset")
	_check(guide.world.is_equal_approx(world), "下見を初期の位置と倍率へ戻せる")
	editor.seek(3.5)
	if DisplayServer.get_name() != "headless":
		var output := OS.get_environment("VAHREN_CAMERA_PATH_CAPTURE")
		if not output.is_empty():
			_check((await _screen()).save_png(output) == OK, "1920×1080の経路を記録する")
	editor._play.pressed.emit()
	editor.set_process(false)
	_check(not guide.visible and is_equal_approx(editor._canvas._camera_pose().x.x, 1.6),
		"再生すると通常の画角に戻る %.3f" % editor._canvas._camera_pose().x.x)
	editor.pause()
	_check(guide.visible, "停止で同じ全体下見と経路に戻る")
	var portable := _save(folder, shot)
	editor.queue_free()
	await process_frame
	if not portable.is_empty():
		_check(DirAccess.rename_absolute(source, folder.path_join("元の素材を隔離")) == OK,
			"元のPNGとWAVを移し、作品に同梱した素材だけを使う")
	return portable



func _check_camera_cursors(editor: Control, guide: Control, shot: Dictionary) -> void:
	var screen := guide.get_global_transform_with_canvas()
	var frame: Rect2 = guide.world * guide.frame
	var center := screen * frame.get_center()
	var corner := screen * frame.end
	var opposite := screen * Vector2(frame.end.x, frame.position.y)
	var side := screen * Vector2(frame.get_center().x, frame.end.y)
	var before: Dictionary = shot.tracks[0].keys.duplicate(true)
	_cursor_at(center, Input.CURSOR_MOVE, "center")
	_cursor_at(corner, Input.CURSOR_FDIAGSIZE, "down-right corner")
	_cursor_at(opposite, Input.CURSOR_BDIAGSIZE, "up-right corner")
	_cursor_at(side, Input.CURSOR_ARROW, "horizontal edge")
	_cursor_at(screen * Vector2(frame.end.x, frame.get_center().y), Input.CURSOR_ARROW, "vertical edge")
	_cursor_at(side + Vector2(0, 18), Input.CURSOR_ARROW, "outside the camera frame")
	_check(shot.tracks[0].keys == before, "hover does not edit camera keys")
	_mouse(center, true)
	_cursor_at(center + Vector2(24, -16), Input.CURSOR_DRAG, "held center", MOUSE_BUTTON_MASK_LEFT)
	_mouse(center + Vector2(24, -16), false)
	var after: Dictionary = shot.tracks[0].keys.duplicate(true)
	_check(after != before and editor.undo_edit() and shot.tracks[0].keys == before,
		"drag and single undo still work")
	_check(editor.redo_edit() and shot.tracks[0].keys == after, "redo restores the same camera keys")
	frame = guide.world * guide.frame
	var last := screen * frame.get_center()
	_cursor_at(last, Input.CURSOR_MOVE, "released center")
	var settled: Dictionary = shot.tracks[0].keys.duplicate(true)
	editor._play.pressed.emit()
	for attempt in 12:
		if not guide.visible:
			break
		await process_frame
	_check(not guide.visible and shot.tracks[0].keys == settled, "preview hides the guide without editing")
	_cursor_at(last, Input.CURSOR_ARROW, "guide hidden in preview")
	editor._play.pressed.emit()


func _cursor_at(at: Vector2, expected: Input.CursorShape, label: String, mask := 0) -> void:
	var motion := InputEventMouseMotion.new()
	motion.position = at
	motion.global_position = at
	motion.button_mask = mask
	root.push_input(motion, true)
	var seen := Input.get_current_cursor_shape()
	_check(seen == expected, "%s: cursor %s (expected %s)" % [label, seen, expected])


func _click_camera(point: Vector2) -> void:
	_mouse(point, true)
	_mouse(point, false)


func _drag_camera(first: Vector2, last: Vector2) -> void:
	_mouse(first, true)
	var motion := InputEventMouseMotion.new()
	motion.button_mask = MOUSE_BUTTON_MASK_LEFT
	motion.position = last
	motion.global_position = last
	motion.relative = last - first
	root.push_input(motion, true)
	_mouse(last, false)


# 画面中央の色付きの門と人物を、通常再生に使われる画角と実画素から照合する。
func _picture(canvas: Canvas, footer: Control, label: String, _output: String) -> void:
	var stage := canvas.get_global_transform_with_canvas() * canvas._stage_view()
	var middle := stage * Vector2(960, 540)
	var framing := Rect2i(Rect2(stage * CAPTION.position, stage.basis_xform(CAPTION.size)))
	canvas.seek(TARGET, true)
	_check(canvas._audio_panners.has("bell") and canvas._pose.has(Cuts.CAMERA_SHAKE),
		label + "でカメラと既存の揺れ・左右の音を同時に使える")
	canvas.seek(0.0)
	var wide := await _screen()
	var wide_gate := _centroid(wide, stage * (GATE - Vector2(0, 16)), true)
	_check(canvas._camera_pose().is_equal_approx(Transform2D.IDENTITY) and wide_gate != Vector2.ZERO
		and wide_gate.distance_to(middle) > 60.0, label + "の開始時は街を広く表示")
	canvas.seek(SCENE_TIME)
	var gate_image := await _screen()
	var gate_px := _centroid(gate_image, middle, true)
	var gate_zoom: float = canvas._camera_pose().x.x
	_check(gate_px != Vector2.ZERO and gate_px.distance_to(middle) < 30.0 and absf(gate_zoom - 1.7) < 0.001,
		label + "で編集した最初の画角から門を拡大")
	canvas.seek(3.5)
	var person_image := await _screen()
	var person_px := _centroid(person_image, middle, false)
	_check(person_px != Vector2.ZERO and person_px.distance_to(middle) < 30.0
		and absf(canvas._camera_pose().x.x - 1.6) < 0.001, label + "の次の画角から人物を拡大")
	var caption := _ink(wide, framing)
	_check(not caption.is_empty() and caption == _ink(gate_image, framing) and caption == _ink(person_image, framing),
		label + "の字幕は見えていて同じ位置のまま")
	canvas.seek(SCENE_TIME)
	var rewind := await _screen()
	_check(_centroid(rewind, middle, true) == gate_px and caption == _ink(rewind, framing),
		label + "で逆シークすると門と固定の字幕が同じ画素に戻る")
	if footer != null:
		_check(footer.visible, "通常戦略では操作欄も表示したまま")
	var path := OS.get_environment("VAHREN_CAMERA_PATH_BATTLE_CAPTURE" if label == "戦闘" else "VAHREN_CAMERA_PATH_STRATEGY_CAPTURE")
	if not path.is_empty():
		_check(rewind.save_png(path) == OK, label + "の通常再生を記録")


func _ink(image: Image, area: Rect2i) -> PackedVector2Array:
	var points := PackedVector2Array()
	for y: int in range(area.position.y, area.end.y):
		for x: int in range(area.position.x, area.end.x):
			var p := image.get_pixel(x, y)
			if minf(p.r, minf(p.g, p.b)) > 0.9:
				points.append(Vector2(x, y))
	return points


func _receive_in_new_profile(portable: String) -> void:
	var profile := OS.get_temp_dir().path_join("camera-path-recv-%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()])
	DirAccess.make_dir_absolute(profile)
	var previous := OS.get_environment("APPDATA")
	OS.set_environment("APPDATA", profile)
	OS.set_environment("VAHREN_CAMERA_PATH_PROFILE", profile)
	var args := PackedStringArray(["--path", ProjectSettings.globalize_path("res://"), "--script",
		"res://tests/editor_cutscene_camera_path.gd", "--quit-after", "1800", "--",
		"receive=" + Marshalls.utf8_to_base64(portable)])
	if DisplayServer.get_name() == "headless":
		args.insert(0, "--headless")
	var output := []
	var status := OS.execute(OS.get_executable_path(), args, output, true)
	OS.set_environment("APPDATA", previous)
	OS.unset_environment("VAHREN_CAMERA_PATH_PROFILE")
	var log := "".join(output)
	for line: String in log.split("\n"):
		if status != 0 or line.contains("camera_path_receiver") or line.contains("ERROR:") or line.contains("WARNING:"):
			print(line)
	_check(status == 0 and log.contains("camera_path_receiver=pass") and not log.contains("SCRIPT ERROR:"),
		"別のユーザーデータで移した戦略・戦闘の作品を再生できる")
	_remove_fixture(profile)


func _remove_fixture(path: String) -> void:
	var dir := DirAccess.open(path)
	if dir == null:
		return
	for name in dir.get_files():
		dir.remove(name)
	for name in dir.get_directories():
		_remove_fixture(path.path_join(name))
	DirAccess.remove_absolute(path)


func _write_bell(path: String) -> bool:
	var audio := AudioStreamWAV.new()
	audio.format = AudioStreamWAV.FORMAT_16_BITS
	audio.mix_rate = 8000
	var bytes := PackedByteArray()
	bytes.resize(audio.mix_rate * 10)
	for i in bytes.size() / 2:
		bytes.encode_s16(i * 2, roundi(sin(TAU * float(i) * 330.0 / audio.mix_rate) * 350.0))
	audio.data = bytes
	return audio.save_to_wav(path) == OK


func _view_pan(first: Vector2, last: Vector2) -> void:
	_view_button(first, MOUSE_BUTTON_MIDDLE, true)
	var motion := InputEventMouseMotion.new()
	motion.position = last
	motion.global_position = last
	motion.relative = last - first
	motion.button_mask = MOUSE_BUTTON_MASK_MIDDLE
	root.push_input(motion, true)
	_view_button(last, MOUSE_BUTTON_MIDDLE, false)


func _view_zoom(at: Vector2) -> void:
	_view_button(at, MOUSE_BUTTON_WHEEL_UP, true)


func _view_button(at: Vector2, button: MouseButton, down: bool) -> void:
	var event := InputEventMouseButton.new()
	event.position = at
	event.global_position = at
	event.button_index = button
	event.pressed = down
	root.push_input(event, true)
