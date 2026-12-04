# 技の画面で選んだ粒子を持ち運び、通常戦闘で実際の発射・命中に対応することを確かめる。
extends SceneTree

const Editor := preload("res://scripts/strategy/strategy_map_editor.gd")
const Loader := preload("res://scripts/data_loader.gd")
const Presets := preload("res://scripts/strategy/cutscene_particle_presets.gd")
const Skill := preload("res://scripts/combat_skill.gd")
const Strategy := preload("res://scripts/strategy/strategy_data.gd")
const Battle := preload("res://scripts/strategy/strategy_battle.gd")
const Map := preload("res://scripts/battle_map.gd")
const SCRIPT := "res://tests/editor_projectile_particle_presets.gd"
const START := Vector2(7.5, 7.5)
const TARGET := Vector2(12.5, 7.5)
const CAPABILITY := &"supports_projectile_particle_launches"
const CAPTIONS := ["追尾弾を追加", "貫通弾を追加", "跳ね返る弾を追加", "連鎖弾を追加"]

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
	var folder := OS.get_temp_dir().path_join("vahren-projectile-particles-%d" % OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(folder)
	var draft_map := folder.path_join("floor.json")
	var raw := Map.blank_dict(24, 18)
	raw.terrain_palette.g = "dirt"
	var file := FileAccess.open(draft_map, FileAccess.WRITE)
	file.store_string(Map.dict_to_text(raw))
	file.close()
	var both := {"launch": _preset("発射 " + folder.get_file(), "#ff2400"),
		"hit": _preset("命中 " + folder.get_file(), "#ff14f5")}
	var ids := await _author(folder, draft_map, both)
	if ids.size() != 4:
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
		if "legacy" in OS.get_cmdline_user_args():
			await _verify_legacy(opened.data)
		else:
			await _verify_battle(opened.data, ids, both)
			_verify_fresh_profile(portable, folder)
	_finish()


func _author(folder: String, map_path: String, both: Dictionary) -> Array[String]:
	_check(Presets.save_new(Presets.DIRECTORY, both.launch).is_empty()
		and Presets.save_new(Presets.DIRECTORY, both.hit).is_empty(), "発射用・命中用のプリセットを登録")
	var editor := Editor.new()
	editor.initial_data = Loader.load_json("res://data/strategy/city_workshop.json")
	root.add_child(editor)
	await process_frame
	var ids: Array[String] = []
	if not _check(_press(editor, "技を作る…"), "戦略マップから技を作る画面を開く"):
		editor.queue_free()
		return ids
	await process_frame
	var dialog := editor.get_child(editor.get_child_count() - 1) as Window
	for caption: String in CAPTIONS:
		var chosen := _press(dialog, caption)
		if chosen:
			var launch := dialog.find_child("ProjectileLaunchParticles", true, false) as OptionButton
			var hit := dialog.find_child("ProjectileHitParticles", true, false) as OptionButton
			chosen = _choose(launch, both.launch.name) and _choose(hit, both.hit.name)
		var id: String = dialog._active
		if not _check(chosen and editor.doc.data.battle_skills.get(id, {}).get("projectile_particles") == both,
				caption + "の発射と命中を別々に選ぶ"):
			editor.queue_free()
			return ids
		ids.append(id)
	var hit_picker := dialog.find_child("ProjectileHitParticles", true, false) as OptionButton
	hit_picker.select(0)
	hit_picker.item_selected.emit(0)
	_check(editor.doc.data.battle_skills[ids[3]].projectile_particles == {"launch": both.launch}
		and _choose(hit_picker, both.hit.name), "命中だけを解除して同じ粒子を選び直す")
	_check(_press(dialog, "選んだ人材に割り当てる") and editor.doc.data.persons[0].battle_skill == ids[3],
		"技を人材に割り当てる")
	editor.doc.data.bases[1].maps = {"default": ProjectSettings.globalize_path(map_path)}
	editor.doc.data.bases[1].battle_gimmicks = []
	var draft := folder.path_join("draft.json")
	editor._save(draft)
	var stored := Editor.Document.new()
	var export := folder.path_join("export")
	if not _check(stored.open(draft) == OK and stored.export_portable(export) == OK
			and DirAccess.rename_absolute(export, folder.path_join("moved")) == OK, "保存して移動可能な作品へ書き出す"):
		ids.clear()
	editor.queue_free()
	await process_frame
	return ids


# 古い戦闘ライブラリでも着弾と骨の光を維持する。
func _verify_legacy(data: Dictionary) -> void:
	var stage := _stage(data)
	var skill: Dictionary = stage.squads[0].leader_skill
	skill.projectile_muzzle = {"bone": "body", "offset_x": 0.0, "offset_y": 0.0}
	stage.squads = [_squad(0, START, skill), _squad(1, TARGET)]
	var result := await _fight(stage, 1)
	_check(not result.capability and result.launches.size() == 1 and result.muzzle_sources.size() == 1
		and result.plays == ["hit"], "旧バイナリを検知して既存の骨と命中粒子を維持")


func _verify_battle(data: Dictionary, ids: Array[String], both: Dictionary) -> void:
	var stage := _stage(data)
	var skills: Dictionary = data.battle_skills
	_check(stage.squads[0].leader_skill == skills[ids[3]], "戦略から通常戦闘への編成で技が渡る")
	for index in ids.size():
		var skill: Dictionary = skills[ids[index]]
		_check(skill.projectile_particles == both and Skill.valid(skill), skill.name + "を保存から復元")
		var configured := stage.duplicate(true)
		configured.squads = [_squad(0, START, skill), _squad(1, TARGET)]
		var worn := configured.duplicate(true)
		worn.squads[0].leader_skill.erase("projectile_particles")
		var result := await _fight(configured, 1, index == 0)
		var plain := await _fight(worn, 1)
		_check(result.capability and result.launches.size() == 1 and result.launches[0].kind == index
			and result.hits.size() == 1 and result.hits[0].tick > result.launches[0].tick
			and result.plays == ["launch", "hit"] and result.anchors, skill.name + "の実発射・実命中に粒子が一度ずつ出る")
		_check(plain.launches.is_empty() and plain.no_layer and result.hash == plain.hash and result.hp == plain.hp,
			skill.name + "の粒子の有無で戦闘結果が一致し、旧技では描画が作られない")
	var homing: Dictionary = skills[ids[0]].duplicate(true)
	var hit_only := homing.duplicate(true)
	hit_only.projectile_particles.erase("launch")
	stage.squads = [_squad(0, START, hit_only), _squad(1, TARGET)]
	var only := await _fight(stage, 1)
	_check(only.launches.is_empty() and only.plays == ["hit"], "命中だけを設定した型では発射を記録しない")
	var bones := homing.duplicate(true)
	bones.projectile_muzzle = {"bone": "body", "offset_x": 0.0, "offset_y": 0.0}
	stage.squads = [_squad(0, START, homing), _squad(0, START + Vector2(0, 4), bones),
		_squad(1, TARGET), _squad(1, TARGET + Vector2(0, 4))]
	var mixed := await _fight(stage, 2)
	_check(mixed.launches.size() == 2 and mixed.muzzle_sources.size() == 1 and mixed.plays.count("launch") == 2,
		"同じ戦闘で骨あり・なしが発射し、骨付きの術者だけ光る")
	for index in [1, 3]:
		var skill: Dictionary = skills[ids[index]]
		var second := TARGET + (Vector2(1.3, 0) if index == 1 else Vector2(0.7, 1.4))
		stage.squads = [_squad(0, START, skill), _squad(1, TARGET), _squad(1, second)]
		var multi := await _fight(stage, 2)
		_check(multi.hits.size() == 2 and multi.hits[0].target != multi.hits[1].target
			and multi.launches.size() == 1 and multi.plays.count("hit") == 2,
			skill.name + "が別の2体へ当たるごとに粒子が出る")
	homing.distance = 1.0
	stage.squads = [_squad(0, START, homing), _squad(1, TARGET)]
	var miss := await _fight(stage, 0, false, 45)
	_check(miss.launches.size() == 1 and miss.hits.is_empty() and miss.plays == ["launch"], "弾が届かない空振りで命中粒子が出ない")
	homing.distance = 14.0
	homing.projectile_volley = {"windup": 0.2, "shot_count": 3, "shot_interval": 0.2, "recovery": 0.4}
	stage.squads = [_squad(0, START, homing), _squad(1, TARGET)]
	var volley := await _fight(stage, 3)
	_check(volley.launches.size() == 3 and volley.plays.count("launch") == 3 and volley.plays.count("hit") == 3,
		"連射の3発は実発射・実命中に一度ずつ表示")
	homing.reach = 5.1
	homing.projectile_volley.windup = 1.0
	stage.squads = [_squad(0, START, homing), _squad(1, TARGET)]
	var interrupted := await _fight(stage, 0, false, 95, true)
	_check(interrupted.interrupted and interrupted.launches.is_empty() and interrupted.plays.is_empty(),
		"発射前に標的が射程から外れて中断し、粒子も出ない")
	var invalid := homing.duplicate(true)
	invalid.projectile_particles.hit.emitter.rate = 400
	_check(not Skill.valid(invalid), "壊れた粒子の値を作品に登録できない")
	var projectile_type := Skill.apply({}, homing)
	var previous := Skill.apply(projectile_type, Skill.instant_beam("光線"))
	_check(not previous.has("projectile_particles") and not previous.has("record_projectile_launch"),
		"別の技へ替えると発射粒子の内部指定が残らない")


func _fight(stage: Dictionary, stop_after: int, pixels := false, limit := 135, interrupt := false) -> Dictionary:
	var bridge := root.get_node("Bridge")
	bridge.battle_request = {"stage": stage}
	var game: Node = load("res://scenes/main.tscn").instantiate()
	game.paused = true
	root.add_child(game)
	bridge.battle_request.clear()
	var sim = game.sim
	sim.set_auto(0, false)
	sim.set_auto(1, false)
	var layer = game.view._projectile_particles
	var result := {"launches": [], "hits": [], "plays": [], "muzzle_sources": [], "anchors": true,
		"no_layer": layer == null, "capability": sim.native.has_method(CAPABILITY), "interrupted": false}
	for frame in limit:
		sim.step()
		game.view.on_step()
		var raw: PackedFloat32Array = sim.native.get_projectile_launches()
		var events: PackedFloat32Array = sim.native.get_events()
		for index in range(0, raw.size(), 6):
			result.launches.append({"kind": int(raw[index + 1]), "tick": sim.tick, "source": int(raw[index]),
				"point": game.view.project_foot(Vector2(raw[index + 2], raw[index + 3]), int(raw[index]))})
		for index in range(0, events.size(), 5):
			if int(events[index]) == 0 and int(events[index + 3]) & 4 != 0:
				var target := int(events[index + 2])
				result.hits.append({"target": target, "tick": sim.tick, "source": int(events[index + 1]),
					"point": game.view.foot_of(target)})
		if game.view._muzzle_layer != null:
			game.view._muzzle_layer.attach_new()
			for flash: Dictionary in game.view._muzzle_layer.flashes:
				if flash.source not in result.muzzle_sources:
					result.muzzle_sources.append(flash.source)
		if layer != null:
			for play: Dictionary in layer.plays:
				if play.tick == sim.tick:
					var matches: Array = result.launches if play.phase == "launch" else result.hits
					result.anchors = result.anchors and matches.any(func(row: Dictionary) -> bool:
						return (row.tick == play.tick and row.source == play.source
							and (play.phase != "hit" or row.target == play.target)
							and row.point.is_equal_approx(play.anchor)))
					result.plays.append(play.phase)
		if interrupt and not result.interrupted and not sim.native.get_projectile_volleys().is_empty():
			var target_position: Vector2 = sim.pos[sim.squad_leader[1]]
			sim.native.add_hazard({"shape": "circle", "center": target_position, "radius": 0.1,
				"t0": sim.tick + 1, "t1": sim.tick + 2, "push": Vector2(120, 0)})
			result.interrupted = true
		if stop_after > 0 and result.hits.size() >= stop_after:
			if pixels and layer != null and result.launches.size() == 1 and DisplayServer.get_name() != "headless":
				await _verify_pixels(game, result.launches[0].point, result.hits[0].point)
			break
	result.hp = sim.hp.duplicate()
	result.hash = sim.native.checksum()
	if interrupt:
		result.interrupted = result.interrupted and sim.native.get_projectile_volleys().is_empty() and sim.pos[sim.squad_leader[1]].x > TARGET.x + 0.5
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
	_check(_color_near(result, transform * origin, false) and _color_near(result, transform * target, true),
		"通常戦闘で発射と命中の粒子が別の場所に描かれる")
	var path := OS.get_environment("VAHREN_PROJECTILE_PARTICLE_CAPTURE")
	if not path.is_empty():
		_check(result.save_png(path) == OK, "通常戦闘の画像を保存")
	game.camera.position += Vector2(32, 18)
	game.camera.zoom *= 1.25
	game.camera.force_update_scroll()
	game.view.advance(0.0)
	await RenderingServer.frame_post_draw
	var moved: Transform2D = game.view.get_global_transform_with_canvas()
	var shifted := root.get_texture().get_image()
	_check(moved * origin != transform * origin and _color_near(shifted, moved * origin, false)
		and _color_near(shifted, moved * target, true), "カメラを移動・拡大しても発射位置と足元に付く")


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
	var profile := OS.get_environment("VAHREN_PROJECTILE_PROFILE").replace("\\", "/").to_lower()
	_check(not profile.is_empty() and OS.get_user_data_dir().replace("\\", "/").to_lower().begins_with(profile + "/")
		and Presets.library().presets.is_empty(), "別の未登録ユーザーデータ領域を使う")
	var open_result := doc.open(path)
	if open_result != OK:
		print("portable file=", path, ", exists=", FileAccess.file_exists(path), ", error=", open_result)
	if _check(open_result == OK, "作品を別環境から開く"):
		var stage := _stage(doc.data)
		var skill: Dictionary = stage.squads[0].leader_skill
		stage.squads = [_squad(0, START, skill), _squad(1, TARGET)]
		var result := await _fight(stage, 1)
		_check(result.plays == ["launch", "hit"], "別の未登録環境で実発射・実命中の両方が出る")
	print("projectile_particle_receiver=" + ("pass" if failed == 0 else "fail"))


func _verify_fresh_profile(portable: String, folder: String) -> void:
	var profile := ProjectSettings.globalize_path(folder.path_join("fresh-profile"))
	DirAccess.make_dir_recursive_absolute(profile)
	var absolute_path := ProjectSettings.globalize_path(portable)
	var previous := {}
	for key in ["APPDATA", "XDG_DATA_HOME", "VAHREN_PROJECTILE_PROFILE"]:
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
	if not _check(code == 0 and log.contains("projectile_particle_receiver=pass") and not log.contains("SCRIPT ERROR"),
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
	return stage


func _squad(team: int, point: Vector2, skill := {}) -> Dictionary:
	var squad := {"team": team, "leader": "soldier", "x": point.x, "y": point.y, "troops": [],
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
	print("projectile_particle_presets: 成功 ", passed, "、失敗 ", failed)
	quit(int(failed > 0))
