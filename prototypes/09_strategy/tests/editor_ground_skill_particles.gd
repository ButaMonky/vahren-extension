# 地面に残る技の設置と命中の粒子を、持ち運んだ作品と通常戦闘で確かめる。
extends SceneTree

const Editor := preload("res://scripts/strategy/strategy_map_editor.gd")
const Loader := preload("res://scripts/data_loader.gd")
const Presets := preload("res://scripts/strategy/cutscene_particle_presets.gd")
const Skill := preload("res://scripts/combat_skill.gd")
const Strategy := preload("res://scripts/strategy/strategy_data.gd")
const Battle := preload("res://scripts/strategy/strategy_battle.gd")
const Map := preload("res://scripts/battle_map.gd")
const SCRIPT := "res://tests/editor_ground_skill_particles.gd"
const START := Vector2(7.5, 7.5)
const TARGET := Vector2(12.5, 7.5)

var passed := 0
var failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("portable="):
			await _receiver(Marshalls.base64_to_utf8(argument.trim_prefix("portable=")))
			_finish()
			return
	root.size = Vector2i(1920, 1080)
	var folder := OS.get_temp_dir().path_join("vahren-ground-particles-%d" % OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(folder)
	var draft_map := folder.path_join("floor.json")
	var raw := Map.blank_dict(24, 18)
	raw.terrain_palette.g = "dirt"
	var file := FileAccess.open(draft_map, FileAccess.WRITE)
	file.store_string(Map.dict_to_text(raw))
	file.close()
	var both := {"place": _preset("設置 " + folder.get_file(), "#ff2400"),
		"hit": _preset("命中 " + folder.get_file(), "#ff14f5")}
	var id := await _author(folder, draft_map, both)
	if id.is_empty():
		_finish()
		return
	for phase: Dictionary in both.values():
		var path := Presets.DIRECTORY.path_join(String(phase.name).to_lower().sha256_text() + ".json")
		DirAccess.remove_absolute(path)
	DirAccess.remove_absolute(draft_map)
	DirAccess.remove_absolute(folder.path_join("draft.json"))
	var portable := folder.path_join("moved/シナリオ.json")
	var opened := Editor.Document.new()
	if _check(opened.open(portable) == OK, "元の地図とプリセットを外して移動先の作品を開く"):
		await _verify_battle(opened.data, id, both)
		_verify_fresh_profile(portable, folder)
	_finish()


func _author(folder: String, map_path: String, both: Dictionary) -> String:
	_check(Presets.save_new(Presets.DIRECTORY, both.place).is_empty()
		and Presets.save_new(Presets.DIRECTORY, both.hit).is_empty(), "設置用と命中用のプリセットを登録")
	var editor := Editor.new()
	editor.initial_data = Loader.load_json("res://data/strategy/city_workshop.json")
	root.add_child(editor)
	await process_frame
	if not _check(_press(editor, "技を作る…"), "戦略マップから技を作る画面を開く"):
		editor.queue_free()
		return ""
	await process_frame
	var dialog := editor.get_child(editor.get_child_count() - 1) as Window
	if not _check(_press(dialog, "地面に残る技を追加"), "地面に残る技を追加"):
		editor.queue_free()
		return ""
	var id: String = dialog._active
	var place := dialog.find_child("GroundPlaceParticles", true, false) as OptionButton
	var hit := dialog.find_child("GroundHitParticles", true, false) as OptionButton
	var skill: Dictionary = editor.doc.data.battle_skills[id]
	if not _check(_choose(place, both.place.name) and _choose(hit, both.hit.name)
			and skill.get("ground_particles") == both, "設置と命中のプリセットを別々に選べる"):
		editor.queue_free()
		return ""
	hit.select(0)
	hit.item_selected.emit(0)
	_check(skill.ground_particles == {"place": both.place} and _choose(hit, both.hit.name),
		"命中の設定だけを解除して選び直せる")
	(dialog.find_child("SkillGroundInterval", true, false) as SpinBox).value = 0.5
	(dialog.find_child("SkillGroundDuration", true, false) as SpinBox).value = 1.2
	_check(_press(dialog, "選んだ人材に割り当てる") and editor.doc.data.persons[0].battle_skill == id,
		"粒子付きの技を人材へ割り当てる")
	editor.doc.data.bases[1].maps = {"default": ProjectSettings.globalize_path(map_path)}
	editor.doc.data.bases[1].battle_gimmicks = []
	var draft := folder.path_join("draft.json")
	editor._save(draft)
	var stored := Editor.Document.new()
	var export := folder.path_join("export")
	if not _check(stored.open(draft) == OK and stored.export_portable(export) == OK
			and DirAccess.rename_absolute(export, folder.path_join("moved")) == OK, "保存して持ち運べる作品として移動"):
		id = ""
	editor.queue_free()
	await process_frame
	return id


func _verify_battle(data: Dictionary, id: String, both: Dictionary) -> void:
	var stage := _stage(data)
	var skill: Dictionary = data.battle_skills[id]
	_check(stage.squads[0].leader_skill == skill and skill.ground_particles == both and Skill.valid(skill),
		"保存した設定が戦略の編成から通常戦闘へ渡る")
	var second := TARGET + Vector2(0, 1.2)
	stage.squads = [_squad(0, START, skill), _squad(1, TARGET, {}, "ground_idle"), _squad(1, second, {}, "ground_idle")]
	var result := await _fight(stage, {"after": 15})
	var plain := stage.duplicate(true)
	plain.squads[0].leader_skill.erase("ground_particles")
	var baseline := await _fight(plain, {"after": 15})
	_check(result.placements.size() == 1 and result.plays.count("place") == 1 and result.anchors,
		"設置した刻みの地表の中心に一度だけ粒子が出る")
	_check(result.hits.size() == 4 and result.hits[0].target != result.hits[1].target
		and result.hits[2].tick - result.hits[0].tick == 15 and result.plays.count("hit") == 4,
		"2体の足元に最初と次の実命中の粒子が一度ずつ出る")
	_check(baseline.no_layer and result.history == baseline.history and result.hits == baseline.hits
		and result.hash == baseline.hash and result.winner == baseline.winner, "設定の有無で毎刻みのHP・命中・勝敗・照合値が一致")
	if DisplayServer.get_name() != "headless" and not result.placements.is_empty():
		var placement: Dictionary = result.placements[0]
		var image_trial := await _fight(stage, {"after": 0, "visual_placement": placement})
		_check(image_trial.placements.size() == 1 and image_trial.hits.size() == 2 and image_trial.anchors,
			"表示試験でも実設置の中心と実命中した両者の座標が一致")
	var empty := await _fight(stage, {"after": 15, "push": true})
	_check(empty.placements.size() == 1 and empty.empty_pulses == 1 and empty.hits.size() == 2
		and empty.plays.count("place") == 1 and empty.plays.count("hit") == 2, "全員が離れた周期は判定があっても命中粒子が出ない")
	var interrupted := await _fight(stage, {"interrupt": true, "after": 15})
	_check(interrupted.placements.is_empty() and interrupted.hits.is_empty() and interrupted.plays.is_empty()
		and interrupted.history.back()[0] == 0.0, "設置前に倒れた術者の粒子を表示しない")
	var simultaneous := stage.duplicate(true)
	var separation := Vector2(0, 5)
	var alternate := skill.duplicate(true)
	alternate.ground_particles.place.properties.color = "#11efd9"
	alternate.ground_particles.hit.properties.color = "#ffe05e"
	simultaneous.squads = [_squad(0, START, skill, "ground_fast"), _squad(0, START + separation, alternate, "ground_fast"),
		_squad(1, TARGET, {}, "ground_idle"), _squad(1, TARGET + separation, {}, "ground_idle")]
	var same_tick := await _fight(simultaneous, {"after": 0})
	_check(same_tick.placements.size() == 2 and same_tick.placements[0].tick == same_tick.placements[1].tick
		and same_tick.placements[0].source != same_tick.placements[1].source and same_tick.plays.count("place") == 2
		and same_tick.plays.count("hit") == 2 and same_tick.anchors
		and same_tick.styles[same_tick.placements[0].source] == {"place": both.place.properties.color, "hit": both.hit.properties.color}
		and same_tick.styles[same_tick.placements[1].source] == {"place": "#11efd9", "hit": "#ffe05e"},
		"同じ刻みの別の術者を、それぞれの実設置・相手・粒子の色に結び付ける")
	var invalid := skill.duplicate(true)
	invalid.ground_particles.place.emitter.rate = 400
	var other := Skill.homing_shot("別の技")
	other.ground_particles = both
	_check(not Skill.valid(invalid) and not Skill.valid(other), "壊れた値や対象外の技への設定を拒否")
	var prepared := Skill.apply({}, skill)
	_check(not Skill.apply(prepared, other).has("ground_particles"), "別の技で上書きしても前の設定が残らない")


func _fight(stage: Dictionary, options: Dictionary) -> Dictionary:
	var bridge := root.get_node("Bridge")
	bridge.battle_request = {"stage": stage}
	var game: Node = load("res://scenes/main.tscn").instantiate()
	game.paused = true
	root.add_child(game)
	bridge.battle_request.clear()
	var sim = game.sim
	sim.set_auto(0, false)
	sim.set_auto(1, false)
	var layer = game.view.get("_ground_skill_particles")
	var result := {"placements": [], "hits": [], "plays": [], "anchors": true, "no_layer": layer == null,
		"empty_pulses": 0, "history": [], "styles": {}}
	if options.get("interrupt", false):
		sim.native.add_hazard({"shape": "circle", "center": START, "radius": 0.2, "t0": 1, "t1": 2, "dps": 6000.0})
	if options.has("visual_placement"):
		# 設置の中心を戦闘が固定した後、その刻みの命中判定より先に最初の標的を押す。
		var placement: Dictionary = options.visual_placement
		sim.native.add_hazard({"shape": "circle", "center": placement.coord, "radius": 0.2,
			"t0": placement.tick, "t1": int(placement.tick) + 1, "push": Vector2(36, 0)})
	var first := -1
	for frame in 120:
		sim.step()
		game.view.on_step()
		result.history.append(sim.hp.duplicate())
		var fields: PackedFloat32Array = sim.native.get_ground_fields()
		for row in range(0, fields.size(), 7):
			if fields[row + 4] != 0.0:
				continue
			var center := Vector2(fields[row + 1], fields[row + 2])
			result.placements.append({"tick": sim.tick, "source": int(fields[row]), "coord": center,
				"point": game.view._ground_field_layer._ground(center)})
		var events: PackedFloat32Array = sim.native.get_events()
		var hit_count := 0
		for row in range(0, events.size(), 5):
			if int(events[row]) == 0 and (int(events[row + 3]) & 4) != 0:
				var target := int(events[row + 2])
				result.hits.append({"tick": sim.tick, "source": int(events[row + 1]), "target": target,
					"point": game.view.foot_of(target)})
				hit_count += 1
		if hit_count == 0 and not sim.native.get_area_impacts().is_empty():
			result.empty_pulses += 1
		if layer != null:
			for play: Dictionary in layer.plays:
				if play.tick != sim.tick:
					continue
				var matches: Array = result.placements if play.phase == "place" else result.hits
				result.anchors = result.anchors and matches.any(func(row: Dictionary) -> bool:
					return (row.tick == play.tick and row.source == play.source
						and (play.phase != "hit" or row.target == play.target)
						and row.point.is_equal_approx(play.anchor)))
				result.plays.append(play.phase)
				var style: Dictionary = result.styles.get(play.source, {})
				style[play.phase] = play.shot.tracks[0].properties.color
				result.styles[play.source] = style
		if first < 0 and not result.placements.is_empty():
			first = sim.tick
			if options.get("push", false):
				sim.native.add_hazard({"shape": "circle", "center": result.placements[0].coord,
					"radius": 2.0, "t0": sim.tick + 1, "t1": sim.tick + 2, "push": Vector2(180, 0)})
			if options.has("visual_placement") and layer != null and not result.hits.is_empty():
				await _verify_pixels(game, result.placements[0].point, result.hits.front().point)
		if (first >= 0 and sim.tick >= first + options.after) or sim.winner != -1:
			break
	result.winner = sim.winner
	result.hash = sim.native.checksum()
	game.set_process(false)
	for player: AudioStreamPlayer in game.find_children("*", "AudioStreamPlayer", true, false):
		player.stop()
		player.stream = null
	game.queue_free()
	await process_frame
	return result


func _verify_pixels(game: Node, origin: Vector2, target: Vector2) -> void:
	game.camera.position = (origin + target) / 2.0
	game.camera.make_current()
	game.camera.force_update_scroll()
	game.view.advance(0.0)
	await RenderingServer.frame_post_draw
	var result := root.get_texture().get_image()
	var transform: Transform2D = game.view.get_global_transform_with_canvas()
	_check(_separate_colors(result, transform * origin, transform * target),
		"重ならない二つの測定枠で設置と命中の粒子の色を確認")
	var path := OS.get_environment("VAHREN_GROUND_PARTICLE_CAPTURE")
	if not path.is_empty():
		_check(result.save_png(path) == OK, "通常戦闘の画像を保存")
	game.camera.position += Vector2(32, 18)
	game.camera.zoom *= 1.25
	game.camera.force_update_scroll()
	game.view.advance(0.0)
	await RenderingServer.frame_post_draw
	var moved: Transform2D = game.view.get_global_transform_with_canvas()
	var shifted := root.get_texture().get_image()
	_check(moved * origin != transform * origin and _separate_colors(shifted, moved * origin, moved * target),
		"カメラを移動・拡大しても設置位置と足元に付く")


func _separate_colors(image: Image, origin: Vector2, target: Vector2) -> bool:
	var gap := (origin - target).abs()
	return maxf(gap.x, gap.y) > 22.0 and _color_near(image, origin, false) and _color_near(image, target, true)


func _color_near(image: Image, position: Vector2, pink: bool) -> bool:
	var center := Vector2i(position)
	for y in range(maxi(center.y - 10, 0), mini(center.y + 11, image.get_height())):
		for x in range(maxi(center.x - 10, 0), mini(center.x + 11, image.get_width())):
			var color := image.get_pixel(x, y)
			if color.r > 0.77 and color.g < 0.46 and (color.b > 0.68 if pink else color.b < 0.37):
				return true
	return false


func _receiver(path: String) -> void:
	var doc := Editor.Document.new()
	var profile := OS.get_environment("VAHREN_GROUND_PROFILE").replace("\\", "/").to_lower()
	_check(not profile.is_empty() and OS.get_user_data_dir().replace("\\", "/").to_lower().begins_with(profile + "/")
		and Presets.library().presets.is_empty(), "別の未登録ユーザーデータ領域を使う")
	var open_result := doc.open(path)
	if open_result != OK:
		print("portable file=", path, ", exists=", FileAccess.file_exists(path), ", error=", open_result)
	if _check(open_result == OK, "作品を別環境から開く"):
		var stage := _stage(doc.data)
		var skill: Dictionary = stage.squads[0].leader_skill
		stage.squads = [_squad(0, START, skill), _squad(1, TARGET, {}, "ground_idle")]
		var result := await _fight(stage, {"after": 0})
		_check(result.plays == ["place", "hit"], "別の未登録環境で設置と実命中の両方が出る")
	print("ground_particle_receiver=" + ("pass" if failed == 0 else "fail"))


func _verify_fresh_profile(portable: String, folder: String) -> void:
	var profile := ProjectSettings.globalize_path(folder.path_join("fresh-profile"))
	DirAccess.make_dir_recursive_absolute(profile)
	var absolute_path := ProjectSettings.globalize_path(portable)
	var previous := {}
	for key in ["APPDATA", "XDG_DATA_HOME", "VAHREN_GROUND_PROFILE"]:
		previous[key] = OS.get_environment(key)
		OS.set_environment(key, profile)
	var output := []
	var code := OS.execute(OS.get_executable_path(), ["--headless", "--path", ProjectSettings.globalize_path("res://"),
		"--script", SCRIPT, "--quit-after", "300", "--", "portable=" + Marshalls.utf8_to_base64(absolute_path)], output, true)
	for key in previous:
		if String(previous[key]).is_empty():
			OS.unset_environment(key)
		else:
			OS.set_environment(key, previous[key])
	var log := "".join(output)
	if not _check(code == 0 and log.contains("ground_particle_receiver=pass") and not log.contains("SCRIPT ERROR"),
			"空のユーザーデータを持つ別プロセスで作品と粒子を再生"):
		print(log)


func _stage(data: Dictionary) -> Dictionary:
	var core = Strategy.make_core(data)
	for faction: Dictionary in core.scenario.factions:
		faction.player = faction.id == "blue"
	core.new_game(41902)
	var attack: Dictionary = core.make_attack(["pilot", "escort"], "workshop_city")
	var stage := Battle.build_stage(core, attack, "attack")
	stage._seed = 293
	stage.extra_gimmicks = []
	stage.weather = "clear"
	var soldier: Dictionary = Loader.load_json("res://data/units.json").soldier
	var idle := soldier.duplicate(true)
	idle.speed = 0.01
	var fast := soldier.duplicate(true)
	fast.cooldown = 0.01
	stage.unit_defs = {"ground_idle": idle, "ground_fast": fast}
	return stage


func _squad(team: int, point: Vector2, skill := {}, leader := "soldier") -> Dictionary:
	var squad := {"team": team, "leader": leader, "x": point.x, "y": point.y, "troops": [],
		"facing": [1 if team == 0 else -1, 0], "hold": true}
	if not skill.is_empty():
		squad.leader_skill = skill
	return squad


func _preset(title: String, color: String) -> Dictionary:
	return {"format": Presets.FORMAT, "version": float(Presets.VERSION), "name": title, "span": 0.48,
		"emitter": {"rate": 1.0, "lifetime": 0.48, "angle": 0.0, "spread": 0.0, "speed": 0.0,
			"gravity": 0.0, "seed": 352.0}, "properties": {"color": color, "size": 26.0}, "keys": {}}


func _choose(options: OptionButton, title: String) -> bool:
	if options == null:
		return false
	for index in range(options.item_count):
		if options.get_item_text(index) == title and not options.is_item_disabled(index):
			options.select(index)
			options.item_selected.emit(index)
			return true
	return false


func _press(parent: Node, title: String) -> bool:
	for button: Button in parent.find_children("*", "Button", true, false):
		if button.text == title and not button.disabled:
			button.pressed.emit()
			return true
	return preload("res://tests/strategy_menu_test_input.gd").press_item(parent, title)


func _check(ok: bool, title: String) -> bool:
	print(("OK " if ok else "NG ") + title)
	if ok:
		passed += 1
	else:
		failed += 1
	return ok


func _finish() -> void:
	print("ground_skill_particles: 成功 ", passed, "、失敗 ", failed)
	quit(int(failed > 0))
