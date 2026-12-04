# 発生範囲を下見で編集し、保存した滝と広場の煙を戦略と通常戦闘で再生する。
extends SceneTree

const Cuts := preload("res://scripts/strategy/cutscene_sample.gd")
const Workbench := preload("res://scripts/strategy/cutscene_editor.gd")
const Canvas := preload("res://scripts/strategy/cutscene_canvas.gd")
const Presets := preload("res://scripts/strategy/cutscene_particle_presets.gd")
const Editor := preload("res://scripts/strategy/strategy_map_editor.gd")
const EventView := preload("res://scripts/strategy/scenario_event_view.gd")
const Loader := preload("res://scripts/data_loader.gd")
const Strategy := preload("res://scripts/strategy/strategy_data.gd")
const Battle := preload("res://scripts/strategy/strategy_battle.gd")
const Map := preload("res://scripts/battle_map.gd")
const WATER := Vector2(490, 420)
const SMOKE := Vector2(1200, 520)
const AT := 0.67
const SCRIPT_PATH := "res://tests/editor_cutscene_emission_shapes.gd"
const SHOT_VIEW := Rect2i(180, 155, 1400, 670)

var good := 0
var bad := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.size = Vector2i(1920, 1080)
	for flag: String in OS.get_cmdline_user_args():
		if flag.begins_with("receive="):
			await _receive(Marshalls.base64_to_utf8(flag.trim_prefix("receive=")))
			_finish()
			return
	var folder := OS.get_temp_dir().path_join("vahren-emission-shapes-%d" % OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(folder)
	var scene := await _author(folder)
	if not scene.is_empty():
		var portable := await _save(folder, scene)
		if not portable.is_empty():
			var doc := Editor.Document.new()
			if _check(doc.open(portable) == OK, "元の地図とPNGを外した場所から作品を開き直す"):
				await _strategy(doc.data)
				await _battle(doc.data)
				_fresh_profile(portable, folder)
	_finish()


func _finish() -> void:
	print("editor_cutscene_emission_shapes: 成功 %d、失敗 %d" % [good, bad])
	quit(int(bad > 0))


func _fresh_profile(portable: String, folder: String) -> void:
	var path := folder.path_join("fresh")
	DirAccess.make_dir_recursive_absolute(path)
	var previous := OS.get_environment("APPDATA")
	OS.set_environment("APPDATA", path)
	OS.set_environment("VAHREN_EMISSION_PROFILE", path)
	var args := PackedStringArray(["--path", ProjectSettings.globalize_path("res://"), "--script", SCRIPT_PATH,
		"--quit-after", "800", "--", "receive=" + Marshalls.utf8_to_base64(portable)])
	if DisplayServer.get_name() == "headless":
		args.insert(0, "--headless")
	var output := []
	var code := OS.execute(OS.get_executable_path(), args, output, true)
	OS.set_environment("APPDATA", previous)
	OS.unset_environment("VAHREN_EMISSION_PROFILE")
	if code != 0:
		print(output)
	_check(code == 0 and "".join(output).contains("emission_receiver=pass"), "新しいプロフィールでも戦略と通常戦闘をやり直す")


func _receive(portable: String) -> void:
	var expected := OS.get_environment("VAHREN_EMISSION_PROFILE").replace("\\", "/").to_lower()
	var actual := OS.get_user_data_dir().replace("\\", "/").to_lower()
	_check(not expected.is_empty() and actual.begins_with(expected + "/") and Presets.library().presets.is_empty(),
		"プリセット未登録のプロフィール")
	var doc := Editor.Document.new()
	if _check(doc.open(portable) == OK, "移した作品を新しい環境で開く"):
		await _strategy(doc.data, false)
		await _battle(doc.data, false)
	print("emission_receiver=" + ("pass" if bad == 0 else "fail"))


func _author(folder: String) -> Dictionary:
	var shot := _shot()
	var editor := Workbench.new()
	root.add_child(editor)
	editor.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	await process_frame
	editor.edit_shot(shot)
	editor.seek(AT)
	_settings(editor)
	var baseline: Image
	var stage_rect: Rect2i
	if DisplayServer.get_name() != "headless":
		stage_rect = Rect2i(editor._canvas.get_global_rect())
		baseline = (await _capture()).get_region(stage_rect)
	if not _check(_choose(_shape_picker(editor), "線"), "素材と時間で線を選ぶ"):
		editor.queue_free()
		return {}
	await process_frame
	if baseline != null:
		_choose(_shape_picker(editor), "点")
		var returned := (await _capture()).get_region(stage_rect)
		_check(returned.get_data() == baseline.get_data() and not shot.tracks[0].emitter.has("emission"),
			"点に戻すと既存の舞台の画素と保存形式に一致する")
		_choose(_shape_picker(editor), "線")
		await process_frame
	var width := editor.find_child("StoryEmissionWidth", true, false) as SpinBox
	width.value = 480.0
	var guide := editor.find_child("StoryEmissionGuide", true, false) as Workbench.EmissionGuide
	var emitter: Dictionary = shot.tracks[0].emitter
	_check(guide.visible and guide._outline.size() == 2 and emitter.emission.width == 480.0,
		"数値で幅を変更し、同じ下見の線が伸びる")
	var at: int = editor.get_edit_history().position
	var pivot: Vector2 = guide._origin
	var turn := guide._world * (pivot + Vector2(0, -32).rotated(deg_to_rad(35.0)))
	_drag(guide, "rotation", turn)
	await process_frame
	_check(is_equal_approx(float(emitter.emission.rotation), 35.0) and editor.get_edit_history().position == at + 1,
		"下見の回転ハンドルで35度にし、一操作だけ履歴に積む")
	var right := guide._world * (pivot + Vector2(270.0, 0).rotated(deg_to_rad(35.0)))
	_drag(guide, "width", right)
	await process_frame
	_check(is_equal_approx(float(emitter.emission.width), 540.0) and width.value == 540.0,
		"下見の端を動かすと数値欄の幅も一致")
	var new_center := WATER + Vector2(38.0, 20.0)
	_drag(guide, "center", guide._world * new_center)
	await process_frame
	var x: Array = shot.tracks[0].keys.x
	_check(x.size() == 3 and is_equal_approx(float(x[1][0]), AT) and x[1][1] == new_center.x
		and guide._origin.is_equal_approx(new_center), "中心を動かすと位置キーの今の位置と下見が一致する")
	_check(editor.undo_edit() and editor.redo_edit(), "中心の操作は元に戻し、同じ位置へやり直せる")
	await process_frame
	editor.select_track(1)
	_settings(editor)
	_check(_choose(_shape_picker(editor), "円・楕円"), "円・楕円も同じ欄から選べる")
	await process_frame
	var height := editor.find_child("StoryEmissionHeight", true, false) as SpinBox
	height.value = 260.0
	var fill := editor.find_child("StoryEmissionFill", true, false) as OptionButton
	_check(_choose(fill, "輪郭だけ") and guide._outline.size() == 65 and not shot.tracks[1].emitter.emission.fill,
		"楕円を輪郭だけにするとガイドと設定が切り替わる")
	_check(_choose(_shape_picker(editor), "四角"), "四角へ切り替える")
	await process_frame
	fill = editor.find_child("StoryEmissionFill", true, false) as OptionButton
	_choose(fill, "面の中")
	(editor.find_child("StoryEmissionWidth", true, false) as SpinBox).value = 470.0
	(editor.find_child("StoryEmissionHeight", true, false) as SpinBox).value = 225.0
	_check(shot.tracks[1].emitter.emission.fill and guide._outline.size() == 5, "広場の四角の面に煙を置く")
	var image_path := folder.path_join("煙.png")
	var image := Image.create_empty(8, 8, false, Image.FORMAT_RGBA8)
	image.fill(Color.TRANSPARENT)
	image.fill_rect(Rect2i(1, 2, 6, 4), Color("#e6eaebd6"))
	image.fill_rect(Rect2i(2, 1, 4, 6), Color("#e6eaebd6"))
	image.save_png(image_path)
	var imported := _press(editor, "StoryParticleImage")
	var file := editor.find_child("StoryParticleImageFile", true, false) as FileDialog
	if file != null:
		file.hide()
		file.file_selected.emit(image_path)
	_check(imported and file != null and shot.tracks[1].emitter.has("sprite"),
		"同じ帯に透過PNGを取り込んでも発生範囲を保持する")
	await process_frame
	if DisplayServer.get_name() != "headless":
		await _author_picture(editor)
	var name := "滝の線 %d" % OS.get_process_id()
	var preset := Presets.capture(name, shot.tracks[0])
	_check(preset.problem.is_empty() and Presets.save_new(Presets.DIRECTORY, preset.preset).is_empty(),
		"滝の設定を既存プリセットとして登録")
	editor.queue_free()
	await process_frame
	return {"shot": shot, "skill_preset": name, "image": image_path}


func _author_picture(editor: Workbench) -> void:
	var field := editor.find_child("StoryEmissionShape", true, false) as Control
	var area: Node = field.get_parent()
	while area != null and not area is ScrollContainer:
		area = area.get_parent()
	if area is ScrollContainer:
		area.ensure_control_visible(field)
	var image := await _capture()
	var path := OS.get_environment("VAHREN_EMISSION_AUTHOR_CAPTURE")
	if not path.is_empty():
		_check(image.save_png(path) == OK, "下見の範囲と発生範囲の設定を画面に記録")


func _save(folder: String, scene: Dictionary) -> String:
	var map_path := folder.path_join("元の地図.json")
	var raw := Map.blank_dict(24, 18)
	raw.terrain_palette.g = "dirt"
	raw.gimmicks = ["emission"]
	raw.gimmick_scripts = {"emission": {"format": "vahren-gimmick", "version": 1, "name": "滝と広場",
		"start": {"type": "time", "t": 0.0},
		"tracks": [{"type": "cutscene", "at": 1.5, "shot_name": "滝と広場", "shot": scene.shot}]}}
	var file := FileAccess.open(map_path, FileAccess.WRITE)
	if not _check(file != null, "戦闘地図を書き出す"):
		return ""
	file.store_string(Map.dict_to_text(raw))
	file.close()
	var editor := Editor.new()
	editor.initial_data = Loader.load_json("res://data/strategy/city_workshop.json")
	root.add_child(editor)
	await process_frame
	if not _check(_press_text(editor, "技を作る…"), "既存の技の画面を開く"):
		editor.queue_free()
		return ""
	await process_frame
	var skill_window := editor.get_child(editor.get_child_count() - 1) as Window
	var selected := _press_text(skill_window, "範囲技を追加") and _choose(
		skill_window.find_child("AreaActivateParticles", true, false) as OptionButton, scene.skill_preset)
	if not _check(selected and _press_text(skill_window, "選んだ人材に割り当てる"),
			"範囲技の発動に滝のプリセットを割り当てる"):
		editor.queue_free()
		return ""
	(skill_window.find_child("SkillWindup", true, false) as SpinBox).value = 0.2
	editor.doc.data.events.append({"id": "shape_fixture", "name": "滝と広場", "start": "show",
		"nodes": [{"id": "show", "kind": "shot", "shot": scene.shot, "next": "end"},
			{"id": "end", "kind": "end", "text": ""}]})
	editor.doc.data.bases[1].maps = {"default": map_path}
	editor.doc.data.bases[1].battle_gimmicks = []
	var draft := folder.path_join("draft.json")
	editor._save(draft)
	var reopened := Editor.Document.new()
	var exported := folder.path_join("export")
	var moved := folder.path_join("作品を移動")
	var ok := reopened.open(draft) == OK and reopened.export_portable(exported) == OK
	if not ok:
		print(reopened.problem)
	ok = ok and DirAccess.rename_absolute(exported, moved) == OK
	editor.queue_free()
	await process_frame
	if not _check(ok, "実際に保存して持ち運び用フォルダーを移す"):
		return ""
	var preset_path := Presets.DIRECTORY.path_join(String(scene.skill_preset).to_lower().sha256_text() + ".json")
	_check(DirAccess.remove_absolute(preset_path) == OK and DirAccess.remove_absolute(map_path) == OK
		and DirAccess.remove_absolute(scene.image) == OK and DirAccess.remove_absolute(draft) == OK,
		"元の地図と素材、プリセットの登録を外す")
	return moved.path_join("シナリオ.json")


func _strategy(data: Dictionary, captures := true) -> void:
	var event: Array = data.events.filter(func(entry: Dictionary) -> bool: return entry.id == "shape_fixture")
	if not _check(event.size() == 1, "持ち運び用の作品に戦略演出がある"):
		return
	var view := EventView.new()
	view.project = data
	root.add_child(view)
	view.begin(event[0], {})
	view.set_process(false)
	var canvas: Canvas = view._canvas
	canvas.seek(AT)
	_check(canvas._pose.particles.size() == 2 and canvas._pose.particles[1].track.emitter.has("sprite"),
		"戦略イベントで線の滝と画像つきの四角い煙を読む")
	if DisplayServer.get_name() != "headless":
		await _picture(canvas, OS.get_environment("VAHREN_EMISSION_STRATEGY_CAPTURE") if captures else "")
	view.queue_free()
	await process_frame


func _battle(data: Dictionary, captures := true) -> void:
	var core = Strategy.make_core(data)
	for faction: Dictionary in core.scenario.factions:
		faction.player = faction.id == "blue"
	core.new_game(41902)
	var attack: Dictionary = core.make_attack(["pilot", "escort"], "workshop_city")
	var stage := Battle.build_stage(core, attack, "attack")
	stage._seed = 293
	stage.extra_gimmicks = []
	stage.weather = "clear"
	var skill: Dictionary = stage.squads[0].get("leader_skill", {})
	if not _check(skill.get("area_burst_particles", {}).get("activate", {}).get("emitter", {}).get("emission", {}).get("kind") == "line",
			"持ち運んだ技の設定を実際の編成に渡す"):
		return
	var idle: Dictionary = Loader.load_json("res://data/units.json").soldier
	idle.speed = 0.01
	stage.unit_defs = {"emission_idle": idle}
	stage.squads = [
		{"team": 0, "leader": "soldier", "x": 7.5, "y": 7.5, "facing": [1, 0], "troops": [],
			"leader_skill": skill, "hold": true},
		{"team": 1, "leader": "emission_idle", "x": 12.5, "y": 7.5, "facing": [-1, 0], "troops": [], "hold": true}]
	var bridge := root.get_node("Bridge")
	bridge.battle_request = {"stage": stage}
	var game: Node = load("res://scenes/main.tscn").instantiate()
	game.paused = true
	root.add_child(game)
	game.set_process(false)
	bridge.battle_request.clear()
	var sim = game.sim
	if not _check(sim != null, "保存した地図で通常戦闘を開く"):
		game.queue_free()
		return
	sim.set_auto(0, false)
	sim.set_auto(1, false)
	var view = game.view._area_burst_particles
	var activated := {}
	for index in 44:
		sim.step()
		game.view.on_step()
		if view != null and not view.plays.is_empty():
			activated = view.plays[0]
			break
	if _check(activated.get("phase") == "activate", "配置した技の発動を通常戦闘で受け取る"):
		var frame: Dictionary = Cuts.sample(activated.shot, AT).particles[0]
		var area: Dictionary = frame.track.emitter.emission
		var points := Cuts.particle_points(frame)
		var spread := Vector2(INF, -INF)
		var same_line := true
		for point: Vector3 in points:
			var local := Vector2(point.x, point.y).rotated(deg_to_rad(-float(area.rotation)))
			spread.x = minf(spread.x, local.x)
			spread.y = maxf(spread.y, local.x)
			same_line = same_line and absf(local.y) < 0.002
		_check(same_line and spread.y - spread.x > 400.0, "発動した場所を中心とする線の上から粒が出る")
		for index in 12:
			sim.step()
			game.view.on_step()
		view.advance(0.03)
		if DisplayServer.get_name() != "headless":
			var path := OS.get_environment("VAHREN_EMISSION_BATTLE_CAPTURE")
			if captures and not path.is_empty():
				_check((await _capture()).save_png(path) == OK, "通常戦闘の技を画面に記録")
	for step in range(sim.tick, 56):
		sim.step()
		game.view.on_step()
	game._process(0.0)
	var cinema: Canvas
	var layer := game.gimmick_view.get("_cutscene_layer") as CanvasLayer
	if layer != null:
		for visible_node: Node in layer.get_children():
			if visible_node is Canvas and visible_node.visible:
				cinema = visible_node
				break
	if _check(cinema != null, "地図の滝と広場の演出が通常戦闘の実時間で始まる"):
		if DisplayServer.get_name() != "headless":
			await _picture(cinema, "")
	game.queue_free()
	await process_frame


func _picture(canvas: Canvas, capture_path: String) -> void:
	canvas.seek(AT)
	var first := await _capture()
	var colors := _scene_colors(first)
	_check(colors.x > 220 and colors.y > 200, "画面に水色の滝と白い煙が両方見える")
	canvas.seek(0.14)
	var earlier := await _capture()
	canvas.seek(AT)
	var restored := await _capture()
	_check(first.get_region(SHOT_VIEW).get_data() == restored.get_region(SHOT_VIEW).get_data()
		and first.get_region(SHOT_VIEW).get_data() != earlier.get_region(SHOT_VIEW).get_data(), "巻き戻しで発生時刻を変え、戻すと画素が一致")
	if not capture_path.is_empty():
		_check(first.save_png(capture_path) == OK, "戦略演出の画面を記録")


func _scene_colors(image: Image) -> Vector2i:
	var counts := Vector2i.ZERO
	for y in range(200, 770, 3):
		for x in range(180, 1550, 3):
			var pixel := image.get_pixel(x, y)
			if x < 895 and pixel.b > 0.25 and pixel.b > pixel.r + 0.13 and pixel.g > pixel.r + 0.07:
				counts.x += 1
			if x > 895 and pixel.r > 0.29 and absf(pixel.r - pixel.b) < 0.09:
				counts.y += 1
	return counts


func _capture() -> Image:
	await process_frame
	await RenderingServer.frame_post_draw
	return root.get_texture().get_image()


func _shot() -> Dictionary:
	var water := _track("water", WATER, "#13ccffff")
	water.keys = {"x": [[0.0, WATER.x], [1.5, WATER.x]]}
	return {"duration": 2.0, "tracks": [water, _track("smoke", SMOKE, "#e6eaebff"),
		{"id": "camera", "kind": "camera", "start": 0.0, "end": 2.0, "properties": {"x": 922.0, "y": 511.0, "zoom": 1.08}}]}


func _track(id: String, pos: Vector2, color: String) -> Dictionary:
	var emitter := Cuts.EMITTER_DEFAULT.duplicate(true)
	emitter.merge({"rate": 60, "lifetime": 1.5, "speed": 0.0, "gravity": 0.0, "seed": 821}, true)
	return {"id": id, "kind": Cuts.PARTICLE, "start": 0.0, "end": 2.0, "emitter": emitter,
		"properties": {"x": pos.x, "y": pos.y, "color": color, "size": 18.0, "opacity": 1.0}}


func _shape_picker(editor: Workbench) -> OptionButton:
	return editor.find_child("StoryEmissionShape", true, false) as OptionButton


func _settings(editor: Workbench) -> void:
	if _shape_picker(editor) == null:
		_press_text(editor._fields, "▸ 素材と時間")


func _drag(control: Workbench.EmissionGuide, field: String, end: Vector2) -> void:
	var start: Vector2 = control._handles[field]
	var project := control.get_global_transform_with_canvas()
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	click.position = project * start
	click.global_position = click.position
	root.push_input(click, true)
	var slide := InputEventMouseMotion.new()
	slide.position = project * ((start + end) * 0.5)
	slide.global_position = slide.position
	slide.button_mask = MOUSE_BUTTON_MASK_LEFT
	root.push_input(slide, true)
	slide = slide.duplicate()
	slide.position = project * end
	slide.global_position = slide.position
	root.push_input(slide, true)
	var release := click.duplicate() as InputEventMouseButton
	release.position = project * end
	release.global_position = release.position
	release.pressed = false
	root.push_input(release, true)


func _choose(control: OptionButton, choice: String) -> bool:
	if control == null:
		return false
	for index in control.item_count:
		if control.get_item_text(index) == choice:
			control.select(index)
			control.item_selected.emit(index)
			return true
	return false


func _press(node: Node, button_name: String) -> bool:
	var button := node.find_child(button_name, true, false) as Button
	if button == null or button.disabled:
		return false
	button.pressed.emit()
	return true


func _press_text(node: Node, title: String) -> bool:
	for button: Button in node.find_children("*", "Button", true, false):
		if button.text == title and not button.disabled:
			button.pressed.emit()
			return true
	return preload("res://tests/strategy_menu_test_input.gd").press_item(node, title)


func _check(ok: bool, text: String) -> bool:
	if ok:
		good += 1
		print("OK " + text)
	else:
		bad += 1
		printerr("NG " + text)
	return ok
