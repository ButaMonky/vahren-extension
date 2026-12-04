# マウスで再生位置を動かし、揺れを編集して持ち運んだ作品を通常画面で確かめる。
extends SceneTree

const Cuts := preload("res://scripts/strategy/cutscene_sample.gd")
const Workbench := preload("res://scripts/strategy/cutscene_editor.gd")
const Canvas := preload("res://scripts/strategy/cutscene_canvas.gd")
const Editor := preload("res://scripts/strategy/strategy_map_editor.gd")
const Map := preload("res://scripts/battle_map.gd")
const SCRIPT_PATH := "res://tests/editor_cutscene_camera_shake.gd"
const EVENT := "camera_shake_trial"
const TARGET := 1.42
const GREEN := Vector2(520, 440)
const PINK := Vector2(1100, 620)
const CAPTION := Rect2(600, 747, 720, 100)

var good := 0
var bad := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.size = Vector2i(1920, 1080)
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("receive="):
			var received := Marshalls.base64_to_utf8(argument.trim_prefix("receive="))
			await _receive(received)
			_finish()
			return
	var folder := OS.get_temp_dir().path_join("vahren-camera-shake-%d" % OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(folder)
	var portable := await _author(folder)
	if not portable.is_empty():
		await _play(portable, true)
		_fresh_profile(portable, folder)
	_finish()


func _author(folder: String) -> String:
	var green := folder.path_join("緑の目印.png")
	var pink := folder.path_join("桃色の目印.png")
	if not _check(_image(green, Color("#28dc8e")) and _image(pink, Color("#de446e")), "演出用の透過PNGを用意"):
		return ""
	var scene := _shot(green, pink)
	var editor := Workbench.new()
	root.add_child(editor)
	editor.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	await process_frame
	editor.edit_shot(scene)
	_seek(editor, TARGET)
	var fixed_canvas := editor._canvas
	var unshaken := {}
	if DisplayServer.get_name() != "headless":
		unshaken = await _measure(fixed_canvas)
	var camera: Dictionary = scene.tracks[0].duplicate(true)
	if not _check(_add_shake(editor, 0.5, 2.5, 95.0, 6.0, 25.0), "作者画面で区間・強さ・速さ・減衰を入力"):
		editor.queue_free()
		return ""
	if not _check(_add_shake(editor, 0.8, 2.8, 55.0, 4.5, 40.0), "同じ場面にもう一つ揺れの帯を追加"):
		editor.queue_free()
		return ""
	_seek(editor, 0.25)
	_seek(editor, TARGET)
	var after: Dictionary = fixed_canvas._pose
	var expected: Vector2 = after.get(Cuts.CAMERA_SHAKE, Vector2.ZERO)
	_check(absf(editor.time - TARGET) < 0.006 and expected.length() > 8 and scene.tracks[0] == camera,
		"定規をマウスでドラッグし、元のカメラ経路に複数の揺れを表示")
	if DisplayServer.get_name() != "headless":
		var photographed := await _measure(fixed_canvas)
		_assert_moved(unshaken, photographed, fixed_canvas, expected, "作者の下見")
		var timeline: Rect2 = editor._timeline.get_global_rect()
		_seek(editor, 3.3)
		_seek(editor, TARGET)
		var returned := await _measure(fixed_canvas)
		_check(_same_pixels(photographed, returned) and editor._timeline.get_global_rect() == timeline,
			"逆シークした同じ時刻の舞台の画素が一致し、タイムラインの位置も固定")
		var capture := OS.get_environment("VAHREN_CAMERA_SHAKE_AUTHOR_CAPTURE")
		if not capture.is_empty():
			_check((await _screen()).save_png(capture) == OK, "作者画面を記録")
	editor.queue_free()
	await process_frame
	var path := _save(folder, scene)
	if not path.is_empty():
		_check(DirAccess.remove_absolute(green) == OK and DirAccess.remove_absolute(pink) == OK,
			"元のPNGを外してから再生する")
	return path


func _add_shake(editor: Workbench, begin: float, end: float, strength: float, rate: float, decay: float) -> bool:
	var menu := editor._kinds
	var index := -1
	for i in menu.item_count:
		if menu.get_item_metadata(i) == Cuts.CAMERA_SHAKE:
			index = i
			break
	if index < 0:
		return false
	menu.select(index)
	if not _press_named(editor, "StoryTrackAdd"):
		return false
	if not (_value(editor, "StoryTrackStart", begin) and _value(editor, "StoryTrackEnd", end)
		and _value(editor, "StoryShakeStrength", strength) and _value(editor, "StoryShakeFrequency", rate)
		and _value(editor, "StoryShakeDecay", decay)):
		return false
	var track: Dictionary = editor._current()
	return track.start == begin and track.end == end and track.shake == {
		"strength": strength, "frequency": rate, "decay": decay}


func _save(folder: String, scene: Dictionary) -> String:
	var map_path := folder.path_join("元の戦闘地図.json")
	var raw := Map.blank_dict(24, 18)
	raw.terrain_palette.g = "dirt"
	raw.gimmicks = ["shake_cue"]
	raw.gimmick_scripts = {"shake_cue": {"format": "vahren-gimmick", "version": 1, "name": "地鳴りの演出",
		"start": {"type": "time", "t": 0.0}, "tracks": [
			{"type": "shake", "keys": [[0.0, 0.0], [1.8, 9.0], [3.2, 9.0], [4.0, 0.0]]},
			{"type": "cutscene", "at": 1.0, "shot_name": "地鳴り", "shot": scene}]}}
	var file := FileAccess.open(map_path, FileAccess.WRITE)
	if not _check(file != null, "揺れの場面を通常戦闘の地図にも保存"):
		return ""
	file.store_string(Map.dict_to_text(raw))
	file.close()
	var doc := Editor.Document.new()
	if not _check(doc.open("res://data/strategy/city_workshop.json") == OK, "既存の作品を開く"):
		return ""
	doc.data.events.append({"id": EVENT, "name": "石橋で地鳴り", "start": "show",
		"nodes": [{"id": "show", "kind": "shot", "shot": scene, "next": "end"}, {"id": "end", "kind": "end", "text": ""}]})
	doc.data.intro_events["blue"] = EVENT
	doc.data.factions[0].initiative = 400
	doc.data.factions[1].initiative = 1
	doc.data.bases[1].maps = {"default": map_path}
	var draft := folder.path_join("draft.json")
	var export := folder.path_join("export")
	var moved := folder.path_join("作品を移動")
	var check := Editor.Document.new()
	var saved := doc.save(draft) == OK and check.open(draft) == OK and check.export_portable(export) == OK 		and DirAccess.rename_absolute(export, moved) == OK and DirAccess.remove_absolute(map_path) == OK
	if not _check(saved, "保存して開き直し、素材込みの作品を別のフォルダーへ移す"):
		print(doc.problem, check.problem)
		return ""
	return moved.path_join("シナリオ.json")


func _play(path: String, captures: bool) -> void:
	var doc := Editor.Document.new()
	if not _check(doc.open(path) == OK, "元の地図とPNGなしで移した作品を開く"):
		print(doc.problem)
		return
	var bridge := root.get_node("Bridge")
	bridge.core = null
	change_scene_to_file("res://scenes/strategy.tscn")
	await scene_changed
	var game := current_scene
	if not _check(_press_text(game.dialog, "戦略地図を作る"), "通常のタイトルから作品の入口を開く"):
		return
	var editor := game.get_child(game.get_child_count() - 1)
	_press_text(editor, "開く…")
	var picker: FileDialog
	for child: Node in editor.find_children("*", "FileDialog", true, false):
		if child.visible:
			picker = child
	if not _check(picker != null, "移した作品の選択欄を開く"):
		return
	picker.hide()
	picker.file_selected.emit(path)
	await process_frame
	if not _check(_press_text(editor, "試遊"), "移した作品を通常の試遊で始める"):
		return
	var selected := false
	for button: Button in game.dialog.find_children("*", "Button", true, false):
		if button.text.begins_with("渡し場の評議会　（"):
			button.pressed.emit()
			selected = true
			break
	var cinema = game._story_view
	if _check(selected and cinema != null and cinema._shot_active, "勢力を選び戦略の開始演出が実際に再生"):
		var deadline := Time.get_ticks_msec() + 10000
		while cinema._clock < TARGET and cinema._shot_active and Time.get_ticks_msec() < deadline:
			await process_frame
		cinema.set_process(false)
		_check(cinema._clock >= TARGET and cinema._canvas._pose.has(Cuts.CAMERA_SHAKE),
			"通常再生で揺れの区間まで進む")
		if DisplayServer.get_name() != "headless":
			await _picture(cinema._canvas, cinema._footer, "戦略", OS.get_environment("VAHREN_CAMERA_SHAKE_STRATEGY_CAPTURE") if captures else "")
	var map_path: String = doc.data.bases[1].maps.default
	await _battle(map_path, captures)


func _battle(path: String, captures: bool) -> void:
	var bridge := root.get_node("Bridge")
	bridge.battle_request = {"stage": {"map": path, "_attack_team": 0, "_seed": 721,
		"weather": "clear", "sides": {"0": {"role": "attack", "dir": "west"}, "1": {"role": "defend"}},
		"squads": [{"team": 0, "leader": "soldier", "x": 4, "y": 5, "facing": [1, 0], "troops": []},
			{"team": 1, "leader": "soldier", "x": 18, "y": 11, "facing": [-1, 0], "troops": []}]}}
	change_scene_to_file("res://scenes/main.tscn")
	await scene_changed
	var battle := current_scene
	bridge.battle_request.clear()
	battle.set_process(false)
	battle.paused = true
	var sim = battle.sim
	if not _check(sim != null, "通常戦闘の画面で持ち運んだ地図を読む"):
		return
	for index in roundi((1.0 + TARGET) / sim.dt):
		sim.step()
		battle.view.on_step()
	battle._process(0.0)
	var display := battle.gimmick_view.get("_cutscene_layer") as CanvasLayer
	var painter: Canvas
	if display != null:
		for child: Node in display.get_children():
			if child is Canvas and child.visible:
				painter = child
				break
	if _check(painter != null and painter._pose.has(Cuts.CAMERA_SHAKE), "通常戦闘の時計から同じ揺れが発動"):
		var checksum: String = sim.checksum()
		var battle_offset: Vector2 = battle.camera.offset
		_check(battle_offset.length() > 0.01, "同じ時刻に地図側のギミックの揺れも動く")
		var tick: int = sim.tick
		if DisplayServer.get_name() != "headless":
			await _picture(painter, null, "戦闘", OS.get_environment("VAHREN_CAMERA_SHAKE_BATTLE_CAPTURE") if captures else "")
		_check(battle.camera.offset == battle_offset and sim.tick == tick and sim.checksum() == checksum,
			"演出をシークしても戦場カメラと戦闘の状態・刻みは固定")


func _picture(canvas: Canvas, footer: Control, label: String, output: String) -> void:
	var scene := canvas.shot
	var old := scene.duplicate()
	old.tracks = scene.tracks.filter(func(track: Dictionary) -> bool: return track.kind != Cuts.CAMERA_SHAKE)
	canvas.present(old)
	canvas.seek(TARGET)
	var before := await _measure(canvas)
	var footer_rect := Rect2i()
	if footer != null:
		footer_rect = Rect2i(footer.get_global_rect())
		footer_rect = footer_rect.intersection(Rect2i(Vector2i.ZERO, Vector2i(1920, 1080)))
	canvas.present(scene)
	canvas.seek(TARGET)
	var during := await _measure(canvas)
	var offset: Vector2 = canvas._pose.get(Cuts.CAMERA_SHAKE, Vector2.ZERO)
	_assert_moved(before, during, canvas, offset, label)
	if footer_rect.has_area():
		_check(before.screen.get_region(footer_rect).get_data() == during.screen.get_region(footer_rect).get_data(),
			"戦略の操作欄の位置と画素が一致")
	canvas.seek(2.97)
	var after := await _measure(canvas)
	canvas.present(old)
	canvas.seek(2.97)
	var control := await _measure(canvas)
	_check(_same_pixels(after, control), label + "で揺れが終わると元の経路と画素が一致")
	canvas.present(scene)
	canvas.seek(3.8)
	canvas.seek(TARGET)
	var rewind := await _measure(canvas)
	_check(_same_pixels(during, rewind), label + "の逆シークで同じ画素に戻る")
	if not output.is_empty():
		_check(rewind.screen.save_png(output) == OK, label + "の再生画面を記録")


func _assert_moved(before: Dictionary, during: Dictionary, canvas: Canvas, offset: Vector2, context: String) -> void:
	var expected: Vector2 = canvas._stage_view().basis_xform(offset)
	_check(offset.length() > 8 and before.green.distance_to(during.green - expected) < 2.5
		and before.pink.distance_to(during.pink - expected) < 2.5 and before.green != Vector2.ZERO and before.pink != Vector2.ZERO,
		context + "で通常・マスク付きの絵が設定した変位だけ動く")
	_check(before.caption == during.caption and before.ink, context + "で字幕の全画素が固定")


func _measure(canvas: Canvas) -> Dictionary:
	var image := await _screen()
	var projection := canvas.get_global_transform_with_canvas() * canvas._stage_view()
	var camera := canvas._camera_pose()
	var zone := Rect2i(Rect2(projection * CAPTION.position, projection.basis_xform(CAPTION.size)))
	var caption := image.get_region(zone)
	var ink := false
	for y in range(0, caption.get_height(), 3):
		for x in range(0, caption.get_width(), 3):
			if caption.get_pixel(x, y).r > 0.9:
				ink = true
				break
		if ink:
			break
	return {"green": _centroid(image, projection * (camera * (GREEN - Vector2(0, 16))), true),
		"pink": _centroid(image, projection * (camera * (PINK - Vector2(0, 16))), false),
		"caption": caption.get_data(), "ink": ink, "screen": image}


func _centroid(image: Image, center: Vector2, green: bool) -> Vector2:
	var sum := Vector2.ZERO
	var count := 0
	var radius := Vector2i(37, 37)
	var area := Rect2i(Vector2i(center) - radius, radius * 2).intersection(Rect2i(Vector2i.ZERO, image.get_size()))
	for y in range(area.position.y, area.end.y):
		for x in range(area.position.x, area.end.x):
			var pixel := image.get_pixel(x, y)
			var match_color := pixel.g > 0.55 and pixel.g > pixel.r + 0.25 if green 				else pixel.r > 0.55 and pixel.r > pixel.g + 0.25
			if match_color:
				sum += Vector2(x, y)
				count += 1
	return sum / count if count > 0 else Vector2.ZERO


func _same_pixels(a: Dictionary, b: Dictionary) -> bool:
	return a.screen.get_data() == b.screen.get_data()


func _fresh_profile(portable: String, folder: String) -> void:
	var profile := folder.path_join("fresh")
	DirAccess.make_dir_recursive_absolute(profile)
	var old := OS.get_environment("APPDATA")
	OS.set_environment("APPDATA", profile)
	OS.set_environment("VAHREN_CAMERA_SHAKE_PROFILE", profile)
	var args := PackedStringArray(["--path", ProjectSettings.globalize_path("res://"), "--script", SCRIPT_PATH,
		"--quit-after", "1400", "--", "receive=" + Marshalls.utf8_to_base64(portable)])
	if DisplayServer.get_name() == "headless":
		args.insert(0, "--headless")
	var output := []
	var code := OS.execute(OS.get_executable_path(), args, output, true)
	OS.set_environment("APPDATA", old)
	OS.unset_environment("VAHREN_CAMERA_SHAKE_PROFILE")
	if code != 0:
		print(output)
	_check(code == 0 and "".join(output).contains("shake_receiver=pass"), "空のユーザーデータで戦略と通常戦闘を再生")


func _receive(path: String) -> void:
	var prefix := OS.get_environment("VAHREN_CAMERA_SHAKE_PROFILE").replace("\\", "/").to_lower()
	_check(not prefix.is_empty() and OS.get_user_data_dir().replace("\\", "/").to_lower().begins_with(prefix + "/"),
		"別の新しいユーザーデータの場所を使う")
	await _play(path, false)
	print("shake_receiver=" + ("pass" if bad == 0 else "fail"))


func _shot(green: String, pink: String) -> Dictionary:
	return {"duration": 4.0, "tracks": [
		{"id": "camera", "kind": "camera", "start": 0.0, "end": 4.0, "keys": {
			"x": [[0.0, 960.0], [0.4, 1010.0], [2.6, 1010.0], [4.0, 1060.0]],
			"zoom": [[0.0, 1.0], [0.4, 1.12], [2.6, 1.12], [4.0, 1.2]]}},
		{"id": "green", "kind": "portrait", "start": 0.0, "end": 4.0, "source": green,
			"properties": {"x": GREEN.x, "y": GREEN.y, "scale": 1.0}},
		{"id": "pink", "kind": "portrait", "start": 0.0, "end": 4.0, "source": pink,
			"properties": {"x": PINK.x, "y": PINK.y, "scale": 1.0},
			"mask": {"kind": "rectangle", "x": 780.0, "y": 406.0, "width": 620.0, "height": 310.0}},
		{"id": "subtitle", "kind": "caption", "start": 0.0, "end": 4.0,
			"properties": {"text": "石橋の向こうへ", "x": 960.0, "y": 813.0}},
	]}


func _image(path: String, color: Color) -> bool:
	var data := Image.create_empty(40, 32, false, Image.FORMAT_RGBA8)
	data.fill(Color.TRANSPARENT)
	data.fill_rect(Rect2i(3, 3, 34, 26), color)
	return data.save_png(path) == OK


func _seek(editor: Workbench, at: float) -> void:
	var timeline := editor._timeline
	var space := timeline.get_global_transform_with_canvas()
	var before := space * Vector2(timeline.pixel(editor.time + 0.001), 10)
	var after := space * Vector2(timeline.pixel(at + 0.001), 10)
	_mouse(before, true)
	var motion := InputEventMouseMotion.new()
	motion.button_mask = MOUSE_BUTTON_MASK_LEFT
	motion.position = after
	motion.global_position = after
	motion.relative = after - before
	root.push_input(motion, true)
	_mouse(after, false)


func _mouse(pos: Vector2, pressed: bool) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = pressed
	event.position = pos
	event.global_position = pos
	root.push_input(event, true)


func _screen() -> Image:
	await process_frame
	await RenderingServer.frame_post_draw
	return root.get_texture().get_image()


func _value(parent: Node, node_name: String, value: float) -> bool:
	var field := parent.find_child(node_name, true, false) as SpinBox
	if field == null:
		return false
	field.value = value
	return is_equal_approx(field.value, value)


func _press_named(parent: Node, node_name: String) -> bool:
	var button := parent.find_child(node_name, true, false) as Button
	if button == null or button.disabled:
		return false
	button.pressed.emit()
	return true


func _press_text(parent: Node, label: String) -> bool:
	if parent == null:
		return false
	for button: Button in parent.find_children("*", "Button", true, false):
		if button.text == label and not button.disabled:
			button.pressed.emit()
			return true
	return preload("res://tests/strategy_menu_test_input.gd").press_item(parent, label)


func _check(ok: bool, text: String) -> bool:
	if ok:
		good += 1
		print("OK " + text)
	else:
		bad += 1
		printerr("NG " + text)
	return ok


func _finish() -> void:
	print("editor_cutscene_camera_shake: 成功 %d、失敗 %d" % [good, bad])
	quit(int(bad > 0))
