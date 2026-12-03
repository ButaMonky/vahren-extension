# 粒子の用途別の下見、既存の保存設定、通常戦闘への持ち運びを確認する。
extends "res://tests/editor_cutscene_particle_presets.gd"

const Map := preload("res://scripts/battle_map.gd")
const Canvas := preload("res://scripts/strategy/cutscene_canvas.gd")
const PROFILE := "VAHREN_PARTICLE_BROWSER_PROFILE"
const SCRIPT_PATH := "res://tests/editor_cutscene_particle_browser.gd"


func _run() -> void:
	root.size = Vector2i(1920, 1080)
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("receive="):
			await _battle_package(Marshalls.base64_to_utf8(argument.trim_prefix("receive=")))
			print("particle_browser_receiver=%s runtime=%d/%d" % ["pass" if failed == 0 else "fail", passed, failed])
			_finish_browser()
			return
	var folder := OS.get_temp_dir().path_join("particle-browser-%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()])
	DirAccess.make_dir_absolute(folder)
	var example := await _browse()
	if not example.is_empty():
		var portable := _portable_battle(example, folder)
		if not portable.is_empty():
			_receive_in_new_profile(portable)
	_remove_browser_fixture(folder)
	_finish_browser()


func _finish_browser() -> void:
	print("editor_cutscene_particle_browser: 成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed != 0))


func _browse() -> Dictionary:
	var workbench := Workbench.new()
	root.add_child(workbench)
	workbench.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var shot := _shot("trial", 0.0, 960.0, true)
	shot.tracks[0].properties.y = 530.0
	workbench.edit_shot(shot)
	workbench.seek(1.37)
	var original := shot.duplicate(true)
	var personal := _personal_image()
	_check(Presets.save_new(Presets.DIRECTORY, personal).is_empty(),
		"画像を込めた既存形式の個人設定を登録")
	await process_frame
	var panel := _open_presets(workbench)
	if not _check(panel != null, "粒子のプリセットの画面を開く"):
		return {}
	await process_frame
	var tabs := panel.find_child("ParticlePresetSource", true, false) as TabBar
	var list := panel.find_child("ParticlePresetList", true, false) as ItemList
	var purpose := panel.find_child("ParticlePresetPurpose", true, false) as OptionButton
	var preview := panel.find_child("ParticlePresetPreview", true, false)
	var canvas := panel.find_child("ParticlePresetPreviewCanvas", true, false) as Canvas
	if not _check(tabs != null and preview != null and purpose != null and canvas != null,
			"見本と保存した設定の切替・独立した下見を表示"):
		return {}
	_check(list.item_count == 1 and list.get_item_text(0) == personal.name
		and canvas._sprite_tracks.has("preset_preview"), "初期の一覧に個人用設定だけが出て、画像も下見に使える")
	_tab_by_mouse(panel, tabs, 1)
	await process_frame
	_check(tabs.current_tab == 1 and list.item_count == 4
		and Presets.examples().all(func(p: Dictionary) -> bool: return Presets.validate(p).is_empty()),
		"見本に用途と設定の違う有効な四件だけが並ぶ")
	_pick_purpose(purpose, "fire")
	_check(list.item_count == 1 and _preview_particles(canvas) > 3
		and float(canvas.shot.tracks[0].emitter.wind_strength) > 0.0, "火の粉の見本は風に流れる粒を出す")
	_pick_purpose(purpose, "water")
	var water: Dictionary = list.get_item_metadata(0) if list.item_count > 0 else {}
	_check(list.item_count == 1 and water.get("purpose") == "water", "用途の水だけに絞る")
	var search := panel.find_child("ParticlePresetSearch", true, false) as LineEdit
	search.text = "該当なし"
	search.text_changed.emit(search.text)
	_check(list.item_count == 0 and canvas.shot.is_empty(), "名前と用途を重ね、該当しなければ下見を空にする")
	search.text = "しぶき"
	search.text_changed.emit(search.text)
	_check(list.item_count == 1 and list.get_item_metadata(0) == water, "部分名と用途を同時に指定できる")
	_check(_press(panel, "ParticlePresetPlayOnce"), "一回再生を選べる")
	preview.set_process(false)
	preview._process(0.24)
	var first := _preview_particles(canvas)
	_check(first > 10 and is_equal_approx(preview._time, 0.24), "独立の時刻で水しぶきの粒を描く")
	preview._process(3.0)
	_check(not preview.is_processing() and is_equal_approx(preview._time, float(water.get("span", 0.0)))
		and _preview_particles(canvas) == 0, "一回再生は終端に停止する")
	_press(panel, "ParticlePresetPlayLoop")
	preview.set_process(false)
	preview._process(float(water.get("span", 0.0)) + 0.24)
	_check(is_equal_approx(preview._time, 0.24) and _preview_particles(canvas) == first,
		"ループして同じ時刻の粒へ戻る")
	_press(panel, "ParticlePresetStop")
	var cursor := panel.find_child("ParticlePresetPreviewTime", true, false) as HSlider
	cursor.value = 0.53
	_check(absf(preview._time - 0.53) < 0.002 and preview._mode == 0,
		"停止したまま好きな時刻を選べる")
	search.clear()
	search.text_changed.emit(search.text)
	_pick_purpose(purpose, "buff")
	_check(list.item_count == 1 and _preview_particles(canvas) > 1 and canvas.shot.tracks[0].emitter.has("emission"),
		"強化へ切り替えると光の輪を下見する")
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		var frame := root.get_texture().get_image()
		var pixels := Rect2i(Vector2(panel.position) + canvas.get_global_rect().position, canvas.size)
		var ink := _bright_particle_pixels(frame, pixels)
		_check(ink > 25, "見本の下見に自作の明るい粒が実際に映る")
		var capture := OS.get_environment("VAHREN_PARTICLE_BROWSER_CAPTURE")
		if not capture.is_empty():
			_check(frame.save_png(capture) == OK, "制作画面を1920×1080で記録")
	_pick_purpose(purpose, "hit")
	var hit: Dictionary = list.get_item_metadata(0) if list.item_count > 0 else {}
	_check(list.item_count == 1 and hit.get("purpose") == "hit" and hit.emitter.bursts.size() == 1,
		"命中には一斉発生が入った別の見本が出る")
	_check(shot == original and workbench.time == 1.37 and not workbench.can_undo_edit(),
		"選択・下見・定規は作品の内容も再生位置も履歴も変えない")
	_check(_press(panel, "ParticlePresetCopyExample") and tabs.current_tab == 0 and list.item_count == 2
		and Presets.library().presets.any(func(p: Dictionary) -> bool: return p.get("purpose") == "hit"),
		"既存の技の選択欄でも使える個人用設定へ見本を追加する")
	_check(shot == original and not workbench.can_undo_edit(), "個人用設定への追加は作品を編集しない")
	_check(_press(panel, "ParticlePresetApply"), "選択した見本の明示的な適用")
	await process_frame
	var authored: Dictionary = shot.duplicate(true)
	_check(workbench.get_edit_history().position == 1 and _same(authored.tracks[0].emitter, hit.emitter)
		and authored.tracks[0].keys.x == original.tracks[0].keys.x,
		"既存の位置キーを保ち、見本だけが一回の履歴として適用される")
	_check(workbench.undo_edit() and shot == original, "一回の取り消しで元の帯へ戻る")
	var persisted: Array = Presets.library().presets.filter(func(p: Dictionary) -> bool: return p.name == personal.name)
	_check(persisted.size() == 1 and _same(persisted[0].emitter.sprite, personal.emitter.sprite),
		"元の画像付きの個人設定は同じ内容で残る")
	# 戦闘の画面では中央に置き、旧形式の粒子も同時に再生する。
	var previous: Dictionary = _shot("legacy", 0.0, 750.0, false).tracks[0]
	previous.properties.color = "#34f9da"
	authored.tracks.append(previous)
	workbench.queue_free()
	await process_frame
	return authored


func _personal_image() -> Dictionary:
	var image := Image.create_empty(12, 12, false, Image.FORMAT_RGBA8)
	image.fill(Color.TRANSPARENT)
	image.fill_rect(Rect2i(3, 2, 6, 8), Color("#40e2ff"))
	var preset: Dictionary = Presets.capture("保存済みの青い粒", _shot("personal", 0.0, 390.0, false).tracks[0]).preset
	preset.emitter.sprite = Cuts.ParticleSprites.pack_png(image.save_png_to_buffer()).sprite
	return preset


func _tab_by_mouse(panel: Window, tabs: TabBar, index: int) -> void:
	var point := tabs.get_global_position() + tabs.get_tab_rect(index).get_center()
	for pressed: bool in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.position = point
		event.global_position = point
		event.pressed = pressed
		panel.push_input(event, true)


func _pick_purpose(picker: OptionButton, value: String) -> void:
	for index: int in picker.item_count:
		if picker.get_item_metadata(index) == value:
			picker.select(index)
			picker.item_selected.emit(index)
			return


func _preview_particles(canvas: Canvas) -> int:
	if canvas._pose.get("particles", []).is_empty():
		return 0
	return Cuts.particle_points(canvas._pose.particles[0]).size()


func _bright_particle_pixels(image: Image, pixels: Rect2i) -> int:
	var count := 0
	var region := pixels.intersection(Rect2i(Vector2i.ZERO, image.get_size()))
	for y: int in range(region.position.y, region.end.y):
		for x: int in range(region.position.x, region.end.x):
			var color := image.get_pixel(x, y)
			if color.r > 0.38 and color.b > 0.50 and color.b - color.g > 0.12:
				count += 1
	return count


func _portable_battle(shot: Dictionary, folder: String) -> String:
	var map_path := folder.path_join("原本地図.json")
	var raw := Map.blank_dict(24, 18)
	raw.gimmicks = ["preset_demo"]
	raw.gimmick_scripts = {"preset_demo": {"format": "vahren-gimmick", "version": 1, "name": "閃光の試験",
		"start": {"type": "time", "t": 0.0}, "tracks": [{"type": "cutscene", "at": 0.0, "shot": shot}]}}
	var file := FileAccess.open(map_path, FileAccess.WRITE)
	if not _check(file != null, "選んだ見本を通常戦闘の地図に保存"):
		return ""
	file.store_string(Map.dict_to_text(raw))
	file.close()
	var doc := Document.new()
	if not _check(doc.open("res://data/strategy/city_workshop.json") == OK, "通常戦略で使う作品を開く"):
		return ""
	doc.data.bases[1].maps.default = map_path
	var draft := folder.path_join("draft.json")
	var launch := folder.path_join("exported")
	var moved := folder.path_join("持ち運び先")
	var reopen := Document.new()
	var saved := doc.save(draft) == OK and reopen.open(draft) == OK and reopen.export_portable(launch) == OK
	_check(saved, "保存し直した地図を通常戦闘用に持ち運ぶ")
	if not saved:
		return ""
	return moved.path_join(Assets.FILE_NAME) if _check(DirAccess.rename_absolute(launch, moved) == OK
		and DirAccess.rename_absolute(map_path, folder.path_join("原本は隔離.json")) == OK, "原本を隔離して別フォルダーへ移動") else ""


func _receive_in_new_profile(path: String) -> void:
	var profile := OS.get_temp_dir().path_join("particle-recv-%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()])
	DirAccess.make_dir_absolute(profile)
	var previous := OS.get_environment("APPDATA")
	OS.set_environment("APPDATA", profile)
	OS.set_environment(PROFILE, profile)
	var args := PackedStringArray(["--path", ProjectSettings.globalize_path("res://"), "--script", SCRIPT_PATH, "--quit-after", "1200",
		"--", "receive=" + Marshalls.utf8_to_base64(path)])
	if DisplayServer.get_name() == "headless":
		args.insert(0, "--headless")
	var output := []
	var status := OS.execute(OS.get_executable_path(), args, output, true)
	OS.set_environment("APPDATA", previous)
	OS.unset_environment(PROFILE)
	var log := "".join(output)
	for line: String in log.split("\n"):
		if status != 0 or line.contains("particle_browser_receiver") or line.contains("ERROR:"):
			print(line)
	_check(status == 0 and log.contains("particle_browser_receiver=pass") and not log.contains("SCRIPT ERROR:"),
		"受け取った作品と通常戦闘を独立環境で確認")
	_remove_browser_fixture(profile)


func _battle_package(path: String) -> void:
	var profile := OS.get_environment(PROFILE).replace("\\", "/").to_lower()
	_check(not profile.is_empty() and OS.get_user_data_dir().replace("\\", "/").to_lower().begins_with(profile + "/")
		and Presets.library().presets.is_empty(), "作者の個人用設定の無い別環境を使う")
	var doc := Document.new()
	if not _check(doc.open(path) == OK, "元地図を隔離した作品を別環境で開き直す"):
		return
	var bridge := root.get_node("Bridge")
	bridge.battle_request = {"stage": {"map": doc.data.bases[1].maps.default, "_attack_team": 0, "_seed": 425,
		"weather": "clear", "sides": {"0": {"role": "attack", "dir": "west"}, "1": {"role": "defend"}},
		"squads": [{"team": 0, "leader": "soldier", "x": 2, "y": 4, "facing": [1, 0], "troops": []},
			{"team": 1, "leader": "soldier", "x": 20, "y": 14, "facing": [-1, 0], "troops": []}]}}
	change_scene_to_file("res://scenes/main.tscn")
	await scene_changed
	var battle := current_scene
	battle.set_process(false)
	battle.paused = false
	for i in 8:
		battle.sim.step()
		battle.view.on_step()
	battle._process(0.0)
	var canvas: Canvas = battle.gimmick_view._cutscene
	if _check(canvas != null and canvas.visible and canvas._pose.particles.size() == 2,
			"通常戦闘の地図で見本と既存の粒子が同時に再生される"):
		var frames: Array = canvas._pose.particles
		_check(not frames[0].track.emitter.get("continuous", true) and frames[1].track.emitter.get("continuous", true)
			and Cuts.particle_points(frames[0]).size() > 15 and not Cuts.particle_points(frames[1]).is_empty(),
			"見本の一斉発生と従来の連続発生で粒が出る")
		if DisplayServer.get_name() != "headless":
			await RenderingServer.frame_post_draw
			var image := root.get_texture().get_image()
			var warm := 0
			var cool := 0
			for y: int in range(300, 780, 2):
				for x: int in range(500, 1330, 2):
					var p := image.get_pixel(x, y)
					if p.r - p.b > 0.23 and p.r > 0.55:
						warm += 1
					if p.g - p.r > 0.18 and p.b - p.r > 0.16:
						cool += 1
			_check(warm > 25 and cool > 25, "通常戦闘の実画素で閃光と従来の青い粒を区別 %d / %d" % [warm, cool])
			var capture := OS.get_environment("VAHREN_PARTICLE_BROWSER_BATTLE_CAPTURE")
			if not capture.is_empty():
				_check(image.save_png(capture) == OK, "持ち運び後の通常戦闘を画面に記録")
	battle.queue_free()
	await process_frame


func _remove_browser_fixture(path: String) -> void:
	var dir := DirAccess.open(path)
	if dir == null:
		return
	for name: String in dir.get_files():
		dir.remove(name)
	for name: String in dir.get_directories():
		_remove_browser_fixture(path.path_join(name))
	DirAccess.remove_absolute(path)
