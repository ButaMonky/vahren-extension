# 実画面で粒の絵を取り込み、移した作品の戦略・戦闘・技から同じコマを読む。
extends SceneTree

const Workbench := preload("res://scripts/strategy/cutscene_editor.gd")
const Canvas := preload("res://scripts/strategy/cutscene_canvas.gd")
const Cuts := preload("res://scripts/strategy/cutscene_sample.gd")
const Presets := preload("res://scripts/strategy/cutscene_particle_presets.gd")
const Editor := preload("res://scripts/strategy/strategy_map_editor.gd")
const Loader := preload("res://scripts/data_loader.gd")
const Strategy := preload("res://scripts/strategy/strategy_data.gd")
const Battle := preload("res://scripts/strategy/strategy_battle.gd")
const Map := preload("res://scripts/battle_map.gd")
const EventView := preload("res://scripts/strategy/scenario_event_view.gd")
const EVENT := "sprite_sample"
const SCRIPT_PATH := "res://tests/editor_cutscene_particle_sprites.gd"
const FIRE := Vector2(480, 420)
const BUBBLE := Vector2(1120, 420)
const FRAME := Vector2i(12, 8)
const SIZE := 144.0

var passed := 0
var failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.size = Vector2i(1920, 1080)
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("receive="):
			var folder := Marshalls.base64_to_utf8(argument.trim_prefix("receive="))
			await _receive(folder)
			_finish()
			return
	var folder := OS.get_temp_dir().path_join("vahren-sprite-particles-%d" % OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(folder)
	if await _author(folder):
		await _play_package(folder.path_join("moved/シナリオ.json"), true)
		_fresh_profile(folder)
	_finish()


func _author(folder: String) -> bool:
	var png := folder.path_join("ember2.png")
	var next_png := folder.path_join("ember10.png")
	var sheet_path := folder.path_join("bubble.png")
	var first := _image(Color("#eb5519"),
		["............", "......##....", ".....####...", "....#####...", "..#######...",
		"...#####....", "....##......", "............"])
	var second := _image(Color("#e81eb5"),
		["......##....", ".....####...", "....#####...", "...######...", "..#######...",
		"..######....", "...###......", "............"])
	var ring := ["....####....", "...##..##...", "..##....##..", "..##....##..", "..###...##..",
		"...##..##...", "....####....", "............"]
	var sheet := Image.create_empty(FRAME.x * 2, FRAME.y, false, Image.FORMAT_RGBA8)
	sheet.blit_rect(_image(Color("#13e5ff"), ring), Rect2i(Vector2i.ZERO, FRAME), Vector2i.ZERO)
	sheet.blit_rect(_image(Color("#315fff"), ring), Rect2i(Vector2i.ZERO, FRAME), Vector2i(FRAME.x, 0))
	if not _check(first.save_png(png) == OK and second.save_png(next_png) == OK and sheet.save_png(sheet_path) == OK,
			"透過箇所とコマごとに色の違う試験素材"):
		return false
	var editor := Workbench.new()
	root.add_child(editor)
	editor.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	await process_frame
	var fire := _shot("embers", FIRE)
	fire.tracks[0].emitter.bursts.append([6, 1])
	fire.tracks[0].keys = {"x": [[0.0, FIRE.x], [0.2, FIRE.x + 250.0]]}
	editor.edit_shot(fire)
	_open_settings(editor)
	var baseline: Image
	var baseline_point: Vector2
	if DisplayServer.get_name() != "headless":
		editor.seek(0.03)
		baseline_point = _stage_point(editor._canvas, FIRE)
		baseline = await _capture()
	if not _check(_press(editor, "StoryParticleImage") and _image_file(editor, [png]), "粒子帯からPNG一枚を取り込む"):
		editor.queue_free()
		return false
	await process_frame
	var emitter: Dictionary = fire.tracks[0].emitter
	_check(emitter.get("sprite", {}).get("frames") == 1, "PNG一枚は静止画")
	_press(editor, "StoryParticleRemoveImage")
	await process_frame
	if baseline != null:
		var returned := await _capture()
		_check(_pixel(baseline, baseline_point).is_equal_approx(_pixel(returned, baseline_point))
			and _orange(_pixel(returned, baseline_point)), "丸い粒に戻すと画像設定前の画素に戻る")
	if not _check(_press(editor, "StoryParticleSequence") and _image_file(editor, [next_png, png], true),
			"連番PNGを複数選ぶ"):
		editor.queue_free()
		return false
	await process_frame
	_configure_image(editor)
	var fire_sprite: Dictionary = emitter.get("sprite", {})
	_check(fire_sprite.get("frames") == 2 and fire_sprite.get("fps") == 4.0
		and fire_sprite.get("pivot") == [0.0, 1.0], "連番、速さ、支点を画面から保存")
	editor.seek(0.03)
	var before: Dictionary = editor._canvas._sprite_tracks.get("embers", {}).get("art", {})
	editor.seek(0.27)
	var after: Dictionary = editor._canvas._sprite_tracks.get("embers", {}).get("art", {})
	_check(not before.is_empty() and is_same(before, after), "シーク中は同じ描画用画像を使う")
	if DisplayServer.get_name() != "headless":
		var start_image := await _capture()
		var point := _stage_point(editor._canvas, FIRE + Vector2(54, -42))
		_check(_magenta(_pixel(start_image, point)), "作者画面でも2コマ目を原画の色で表示")
		var younger := _stage_point(editor._canvas, FIRE + Vector2(304, -42))
		_check(_orange(_pixel(start_image, younger)), "同じ時刻でも後から生まれた火の粉は1コマ目")
		editor.seek(0.03)
		var rewound := await _capture()
		_check(_orange(_pixel(rewound, point)), "逆向きに戻すと最初の火の粉を表示")
		editor.seek(0.27)
		var tint := editor.find_child("StoryParticleTint", true, false) as CheckButton
		tint.button_pressed = true
		var recolored := await _capture()
		_check(_pixel(start_image, point).b - _pixel(recolored, point).b > 0.18
			and absf(_pixel(start_image, point).r - _pixel(recolored, point).r) < 0.04,
			"オンにすると粒子色を同じ再生位置の画像に掛ける")
		tint.button_pressed = false
		var path := OS.get_environment("VAHREN_PARTICLE_SPRITE_AUTHOR_CAPTURE")
		if not path.is_empty():
			editor.seek(0.03)
			var control := editor.find_child("StoryParticleImageStatus", true, false) as Control
			var ancestor: Node = control.get_parent()
			while ancestor != null and not ancestor is ScrollContainer:
				ancestor = ancestor.get_parent()
			if ancestor is ScrollContainer:
				ancestor.ensure_control_visible(control)
			var editor_capture := await _capture()
			_check(editor_capture.save_png(path) == OK, "作者画面の画像を保存")
	await process_frame
	var bubble := _shot("bubble", BUBBLE)
	editor.edit_shot(bubble)
	_check(editor._canvas._sprite_bank._entries.is_empty(), "別の場面を開いたら前の描画用画像を解放する")
	_open_settings(editor)
	if not _check(_press(editor, "StoryParticleSheet"), "格子の設定を開く"):
		editor.queue_free()
		return false
	var layout := editor.find_child("StoryParticleSheetSettings", true, false) as ConfirmationDialog
	layout.hide()
	layout.confirmed.emit()
	var pending := editor.find_child("StoryParticleImageFile", true, false) as FileDialog
	if pending != null:
		pending.canceled.emit()
	await process_frame
	_check(not bubble.tracks[0].emitter.has("sprite"), "ファイル選択を取り消すと丸い粒のまま")
	_press(editor, "StoryParticleSheet")
	layout = editor.find_child("StoryParticleSheetSettings", true, false) as ConfirmationDialog
	layout.hide()
	layout.confirmed.emit()
	if not _check(_image_file(editor, [sheet_path]), "格子から泡のコマを取り込む"):
		editor.queue_free()
		return false
	await process_frame
	_configure_image(editor)
	# 失敗が元絵を上書きしないことを、同じ入力欄で確認する。
	_press(editor, "StoryParticleSheet")
	layout = editor.find_child("StoryParticleSheetSettings", true, false) as ConfirmationDialog
	(layout.find_child("StoryParticleSheetColumns", true, false) as SpinBox).value = 5
	layout.hide()
	layout.confirmed.emit()
	_image_file(editor, [sheet_path])
	await process_frame
	var status := editor.find_child("StoryParticleImageStatus", true, false) as Label
	_check(status.text.contains("割り切れ") and int(bubble.tracks[0].emitter.sprite.frames) == 2,
		"不正なシートは理由を出し以前の絵を保持")
	var title := "毒沼の泡 %d" % OS.get_process_id()
	var preset_path := folder.path_join("泡のプリセット.json")
	if not _check(_save_preset(editor, title, preset_path), "絵付きプリセットを保存してJSONへ書き出す"):
		editor.queue_free()
		return false
	editor.queue_free()
	await process_frame
	var authored: Dictionary = await _assign_and_save(folder, title, fire, bubble)
	if authored.is_empty():
		return false
	var preset_entry := Presets.DIRECTORY.path_join(title.to_lower().sha256_text() + ".json")
	for original: String in [png, next_png, sheet_path, authored.map, authored.draft, preset_entry]:
		if not _check(DirAccess.remove_absolute(original) == OK, "元の素材を外す " + original.get_file()):
			return false
	return true


func _assign_and_save(folder: String, title: String, fire: Dictionary, bubble: Dictionary) -> Dictionary:
	var scene := {"duration": 2.0, "tracks": [fire.tracks[0],
		{"kind": Cuts.COMPOSITION, "id": "bubble_in_window", "start": 0.0, "end": 2.0, "shot": bubble}]}
	var map_path := folder.path_join("元の戦闘地図.json")
	var raw := Map.blank_dict(24, 18)
	raw.terrain_palette.g = "dirt"
	raw.gimmicks = ["sprite_fixture"]
	raw.gimmick_scripts = {"sprite_fixture": {"format": "vahren-gimmick", "version": 1, "name": "火の粉と泡",
		"start": {"type": "time", "t": 0.0},
		"tracks": [{"type": "cutscene", "at": 1.5, "shot_name": "火の粉と泡", "shot": scene}]}}
	if not _check(_write(map_path, Map.dict_to_text(raw)), "同じ場面を戦闘地図へ保存"):
		return {}
	var editor := Editor.new()
	editor.initial_data = Loader.load_json("res://data/strategy/city_workshop.json")
	root.add_child(editor)
	await process_frame
	if not _check(_press_text(editor, "技を作る…"), "戦略の技を作る画面を開く"):
		editor.queue_free()
		return {}
	await process_frame
	var skills := editor.get_child(editor.get_child_count() - 1) as Window
	var selected := _press_text(skills, "範囲技を追加") and _choose(
		skills.find_child("AreaActivateParticles", true, false) as OptionButton, title)
	if not _check(selected and _press_text(skills, "選んだ人材に割り当てる"),
			"画像プリセットを範囲技の発動に選び人材へ割り当てる"):
		editor.queue_free()
		return {}
	(skills.find_child("SkillWindup", true, false) as SpinBox).value = 0.2
	editor.doc.data.events.append({"id": EVENT, "name": "火の粉と泡", "start": "show",
		"nodes": [{"id": "show", "kind": "shot", "shot": scene, "next": "end"},
			{"id": "end", "kind": "end", "text": ""}]})
	editor.doc.data.bases[1].maps = {"default": map_path}
	editor.doc.data.bases[1].battle_gimmicks = []
	var draft := folder.path_join("draft.json")
	editor._save(draft)
	var doc := Editor.Document.new()
	var saved := doc.open(draft) == OK
	if not saved:
		print(doc.problem)
	var export := folder.path_join("export")
	var portable := saved and doc.export_portable(export) == OK
	if not portable:
		print(doc.problem)
	var moved := portable and DirAccess.rename_absolute(export, folder.path_join("moved")) == OK
	_check(moved, "保存・再読込し、作品フォルダーを移動")
	editor.queue_free()
	await process_frame
	return {"draft": draft, "map": map_path} if moved else {}


func _play_package(path: String, captures: bool) -> void:
	var received := Editor.Document.new()
	if not _check(received.open(path) == OK, "元素材を外した作品を移した場所で開く"):
		print(received.problem)
		return
	var entries: Array = received.data.events.filter(func(event: Dictionary) -> bool: return event.id == EVENT)
	if not _check(entries.size() == 1, "移した作品に戦略の演出がある"):
		return
	var scene := EventView.new()
	scene.project = received.data
	root.add_child(scene)
	scene.begin(entries[0], {})
	scene.set_process(false)
	var painter: Canvas = scene._canvas
	painter.seek(0.03)
	var child: SubViewport = painter._compositions.get("bubble_in_window")
	_check(child != null and not painter._sprite_tracks.get("embers", {}).get("art", {}).is_empty(),
		"戦略イベントの本番画面で直接の粒と入れ子の粒を準備")
	if DisplayServer.get_name() != "headless":
		await _check_scene_pixels(painter, captures)
	scene.queue_free()
	await process_frame
	await _battle(received.data, captures)


func _battle(data: Dictionary, captures: bool) -> void:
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
	if not _check(skill.get("area_burst_particles", {}).get("activate", {}).get("emitter", {}).has("sprite"),
			"実際の戦略編成が画像付きの技を戦闘に渡す"):
		return
	var soldier: Dictionary = Loader.load_json("res://data/units.json").soldier
	var idle := soldier.duplicate(true)
	idle.speed = 0.01
	stage.unit_defs = {"sprite_idle": idle}
	stage.squads = [
		{"team": 0, "leader": "soldier", "x": 7.5, "y": 7.5, "facing": [1, 0], "troops": [],
			"leader_skill": skill, "hold": true},
		{"team": 1, "leader": "sprite_idle", "x": 12.5, "y": 7.5, "facing": [-1, 0], "troops": [], "hold": true}]
	var bridge := root.get_node("Bridge")
	bridge.battle_request = {"stage": stage}
	var game: Node = load("res://scenes/main.tscn").instantiate()
	game.paused = true
	root.add_child(game)
	game.set_process(false)
	bridge.battle_request.clear()
	var sim = game.sim
	if not _check(sim != null, "持ち運んだ地図で通常戦闘を開く"):
		game.queue_free()
		await process_frame
		return
	sim.set_auto(0, false)
	sim.set_auto(1, false)
	var layer = game.view._area_burst_particles
	var play := {}
	for index in 44:
		sim.step()
		game.view.on_step()
		if layer != null and not layer.plays.is_empty():
			play = layer.plays[0]
			break
	if _check(not play.get("art", {}).get("textures", []).is_empty(), "実発動した技に用意した泡の画像がある"):
		_check(play.art.textures.size() == 2 and play.phase == "activate", "技で同じ2コマを再生")
		if DisplayServer.get_name() != "headless":
			var origin: Vector2 = game.view.get_global_transform_with_canvas() * play.anchor
			var scale: Vector2 = game.view.get_global_transform_with_canvas().get_scale()
			var point := origin + Vector2(54, -42) * scale
			var snapshot := await _capture()
			_check(_cyan(_pixel(snapshot, point)), "技で発動点を支点に最初の泡の原画が出る")
			for step in 8:
				sim.step()
				game.view.on_step()
			layer.advance(0.03)
			snapshot = await _capture()
			_check(_blue(_pixel(snapshot, point)), "技でも生まれてからの時刻で泡が2コマ目に変わる")
			var shot_path := OS.get_environment("VAHREN_PARTICLE_SPRITE_BATTLE_CAPTURE")
			if captures and not shot_path.is_empty():
				_check(snapshot.save_png(shot_path) == OK, "泡が出た通常戦闘の画像を保存")
	for step in range(sim.tick, 47):
		sim.step()
		game.view.on_step()
	game._process(0.0)
	var battle_scene: Canvas
	var layer_node := game.gimmick_view.get("_cutscene_layer") as CanvasLayer
	if layer_node != null:
		for control: Node in layer_node.get_children():
			if control is Canvas and control.visible:
				battle_scene = control
				break
	_check(battle_scene != null, "持ち運んだ地図の演出が通常戦闘の実時間で始まる")
	if battle_scene != null and DisplayServer.get_name() != "headless":
		await _check_scene_pixels(battle_scene, false)
	game.queue_free()
	await process_frame


func _check_scene_pixels(painter: Canvas, captures: bool) -> void:
	painter.seek(0.03)
	var fire_point := _stage_point(painter, FIRE + Vector2(54, -42))
	var bubble_point := _stage_point(painter, BUBBLE + Vector2(54, -42))
	var hole := _stage_point(painter, FIRE + Vector2(4, -42))
	var early := await _capture()
	_check(_orange(_pixel(early, fire_point)) and _cyan(_pixel(early, bubble_point)),
		"再生画面の火の粉と泡は別の原画の色で、指定支点から描く")
	_check(not _orange(_pixel(early, hole)), "支点近くの透過部分から下の画面が見える")
	painter.seek(0.27)
	var late := await _capture()
	_check(_magenta(_pixel(late, fire_point)) and _blue(_pixel(late, bubble_point)), "再生中に両方が次のコマに切り替わる")
	painter.seek(0.03)
	var rewind := await _capture()
	_check(_pixel(rewind, fire_point).is_equal_approx(_pixel(early, fire_point))
		and _pixel(rewind, bubble_point).is_equal_approx(_pixel(early, bubble_point)), "逆シークでも粒の画像と透過が一致")
	var path := OS.get_environment("VAHREN_PARTICLE_SPRITE_STRATEGY_CAPTURE")
	if captures and not path.is_empty():
		_check(late.save_png(path) == OK, "再生画面の画像を保存")


func _fresh_profile(folder: String) -> void:
	var path := folder.path_join("fresh")
	DirAccess.make_dir_recursive_absolute(path)
	var before := OS.get_environment("APPDATA")
	OS.set_environment("APPDATA", path)
	OS.set_environment("VAHREN_PARTICLE_SPRITE_PROFILE", path)
	var output := []
	var arguments := PackedStringArray(["--path", ProjectSettings.globalize_path("res://"), "--script", SCRIPT_PATH,
		"--quit-after", "700", "--", "receive=" + Marshalls.utf8_to_base64(folder)])
	if DisplayServer.get_name() == "headless":
		arguments.insert(0, "--headless")
	var code := OS.execute(OS.get_executable_path(), arguments, output, true)
	OS.set_environment("APPDATA", before)
	OS.unset_environment("VAHREN_PARTICLE_SPRITE_PROFILE")
	if code != 0:
		print(output)
	_check(code == 0 and "".join(output).contains("sprite_receiver=pass"), "空のユーザーデータの別プロセスで連携を再試験")


func _receive(folder: String) -> void:
	var expected := OS.get_environment("VAHREN_PARTICLE_SPRITE_PROFILE").replace("\\", "/").to_lower()
	var actual := OS.get_user_data_dir().replace("\\", "/").to_lower()
	_check(not expected.is_empty() and actual.begins_with(expected + "/") and Presets.library().presets.is_empty(),
		"元のプリセットが登録されていない別のユーザーデータ")
	var preset := folder.path_join("泡のプリセット.json")
	var loaded := Presets.read_file(preset)
	_check(loaded.problem.is_empty() and loaded.preset.emitter.sprite.frames == 2, "移した単体プリセットにも画像が残る")
	var editor := Workbench.new()
	root.add_child(editor)
	await process_frame
	var blank := _shot("new_bubble", BUBBLE)
	editor.edit_shot(blank)
	_open_settings(editor)
	if _check(_press(editor, "ParticlePresets"), "新プロフィールでも持参したプリセットを開ける"):
		var panel := editor.find_child("ParticlePresetWindow", true, false) as Window
		(panel.find_child("ParticlePresetFiles", true, false) as MenuButton).get_popup().id_pressed.emit(0)
		var dialog := panel.find_child("ParticlePresetFile", true, false) as FileDialog
		if dialog != null:
			dialog.hide()
			dialog.file_selected.emit(preset)
		_check(dialog != null and _press(panel, "ParticlePresetApply")
			and blank.tracks[0].emitter.get("sprite", {}) == loaded.preset.emitter.sprite,
			"持参した単体プリセットを画面で選び、同じ画像を新しい帯へ適用する")
	editor.queue_free()
	await process_frame
	await _play_package(folder.path_join("moved/シナリオ.json"), false)
	print("sprite_receiver=" + ("pass" if failed == 0 else "fail"))


func _shot(id: String, at: Vector2) -> Dictionary:
	var emitter := Cuts.EMITTER_DEFAULT.duplicate(true)
	emitter.merge({"continuous": false, "bursts": [[0, 1]], "lifetime": 1.0, "speed": 0.0, "gravity": 0.0}, true)
	return {"duration": 2.0, "tracks": [{"id": id, "kind": Cuts.PARTICLE, "start": 0.0, "end": 2.0,
		"emitter": emitter, "properties": {"x": at.x, "y": at.y, "size": SIZE, "color": "#ffb540", "opacity": 1.0}}]}


func _image(color: Color, shape: Array) -> Image:
	var image := Image.create_empty(FRAME.x, FRAME.y, false, Image.FORMAT_RGBA8)
	image.fill(Color.TRANSPARENT)
	for y in FRAME.y:
		for x in FRAME.x:
			if shape[y][x] == "#":
				image.set_pixel(x, y, color)
	return image


func _stage_point(painter: Canvas, point: Vector2) -> Vector2:
	return painter.get_global_transform_with_canvas() * painter._stage_view() * point


func _capture() -> Image:
	await process_frame
	await RenderingServer.frame_post_draw
	return root.get_texture().get_image()


func _pixel(image: Image, at: Vector2) -> Color:
	if Rect2i(Vector2i.ZERO, image.get_size()).has_point(Vector2i(at)):
		return image.get_pixelv(Vector2i(at))
	return Color.TRANSPARENT


func _orange(color: Color) -> bool:
	return color.r > 0.48 and color.r > color.g * 1.3 and color.g > color.b + 0.07


func _magenta(color: Color) -> bool:
	return color.r > 0.45 and color.b > color.g + 0.16 and color.r > color.g + 0.22


func _cyan(color: Color) -> bool:
	return color.b > 0.55 and color.g > color.r + 0.17 and color.b > color.r + 0.18


func _blue(color: Color) -> bool:
	return color.b > 0.53 and color.b > color.g + 0.22 and color.b > color.r + 0.22


func _open_settings(editor: Workbench) -> void:
	if editor.find_child("StoryParticleImage", true, false) == null:
		_press_text(editor._fields, "▸ 素材と時間")


func _configure_image(editor: Workbench) -> void:
	(editor.find_child("StoryParticleFps", true, false) as SpinBox).value = 4.0
	(editor.find_child("StoryParticlePivotX", true, false) as SpinBox).value = 0.0
	(editor.find_child("StoryParticlePivotY", true, false) as SpinBox).value = 100.0


func _save_preset(editor: Workbench, title: String, path: String) -> bool:
	if not _press(editor, "ParticlePresets"):
		return false
	var panel := editor.find_child("ParticlePresetWindow", true, false) as Window
	_press(panel, "ParticlePresetSave")
	var naming := panel.find_child("ParticlePresetNameDialog", true, false) as ConfirmationDialog
	if naming == null:
		return false
	(naming.find_child("ParticlePresetName", true, false) as LineEdit).text = title
	naming.confirmed.emit()
	var menu := panel.find_child("ParticlePresetFiles", true, false) as MenuButton
	menu.get_popup().id_pressed.emit(1)
	var dialog := panel.find_child("ParticlePresetFile", true, false) as FileDialog
	if dialog == null:
		return false
	dialog.hide()
	dialog.file_selected.emit(path)
	panel.close_requested.emit()
	return FileAccess.file_exists(path)


func _image_file(node: Node, paths: Array, sequence := false) -> bool:
	var picker := node.find_child("StoryParticleImageFile", true, false) as FileDialog
	if picker == null:
		return false
	picker.hide()
	if sequence:
		picker.files_selected.emit(PackedStringArray(paths))
	else:
		picker.file_selected.emit(paths[0])
	return true


func _choose(control: OptionButton, title: String) -> bool:
	for index in control.item_count:
		if control.get_item_text(index) == title:
			control.select(index)
			control.item_selected.emit(index)
			return true
	return false


func _press(node: Node, target: String) -> bool:
	var button := node.find_child(target, true, false) as Button
	if button == null or button.disabled:
		return false
	button.pressed.emit()
	return true


func _press_text(node: Node, label: String) -> bool:
	for control: Button in node.find_children("*", "Button", true, false):
		if control.text == label and not control.disabled:
			control.pressed.emit()
			return true
	return preload("res://tests/strategy_menu_test_input.gd").press_item(node, label)


func _write(path: String, data: String) -> bool:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(data)
	file.close()
	return true


func _check(ok: bool, label: String) -> bool:
	if ok:
		passed += 1
		print("OK " + label)
	else:
		failed += 1
		printerr("NG " + label)
	return ok


func _finish() -> void:
	print("editor_cutscene_particle_sprites: 成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed > 0))
