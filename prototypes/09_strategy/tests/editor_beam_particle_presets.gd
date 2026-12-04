# 技の粒子を画面から割り当て、移動した作品から同じ戦闘を始める。
extends SceneTree

const Editor := preload("res://scripts/strategy/strategy_map_editor.gd")
const Loader := preload("res://scripts/data_loader.gd")
const Presets := preload("res://scripts/strategy/cutscene_particle_presets.gd")
const Skill := preload("res://scripts/combat_skill.gd")
const Strategy := preload("res://scripts/strategy/strategy_data.gd")
const Battle := preload("res://scripts/strategy/strategy_battle.gd")
const Map := preload("res://scripts/battle_map.gd")
const SCRIPT := "res://tests/editor_beam_particle_presets.gd"
const START := Vector2(7.5, 7.5)
const TARGET := Vector2(12.5, 7.5)

var passed := 0
var failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("beam_portable="):
			await _fresh_trial(argument.trim_prefix("beam_portable="))
			_finish()
			return
	root.size = Vector2i(1920, 1080)
	var folder := "user://beam-particles-%d" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(folder)
	var map_path := folder.path_join("floor.json")
	var map_file := FileAccess.open(map_path, FileAccess.WRITE)
	map_file.store_string(Map.dict_to_text(Map.blank_dict(24, 18)))
	map_file.close()
	var launch := _preset("発射の朱 " + folder.get_file(), "#ff2400")
	var hit := _preset("命中の桃 " + folder.get_file(), "#ff14f5")
	_check(Presets.save_new(Presets.DIRECTORY, launch).is_empty()
		and Presets.save_new(Presets.DIRECTORY, hit).is_empty(), "粒子を名前付きプリセットとして登録")
	var editor := Editor.new()
	editor.initial_data = Loader.load_json("res://data/strategy/city_workshop.json")
	root.add_child(editor)
	await process_frame
	var dialog := await _open_skills(editor)
	if not _check(dialog != null and _press(dialog, "光線を追加"), "作者の画面で光線を追加"):
		editor.queue_free()
		await process_frame
		_finish()
		return
	var id: String = dialog._active
	(dialog.find_child("SkillBeamForward", true, false) as SpinBox).value = 0.75
	var launch_picker := dialog.find_child("BeamLaunchParticles", true, false) as OptionButton
	var hit_picker := dialog.find_child("BeamHitParticles", true, false) as OptionButton
	var chose := _choose(launch_picker, launch.name) and _choose(hit_picker, hit.name)
	var skill: Dictionary = editor.doc.data.battle_skills[id]
	var expected := {"launch": launch, "hit": hit}
	_check(chose and skill.get("beam_particles") == expected, "発射と命中を別々の既存プリセットで設定")
	if chose:
		hit_picker.select(0)
		hit_picker.item_selected.emit(0)
		_check(skill.beam_particles == {"launch": launch} and _choose(hit_picker, hit.name),
			"命中の設定だけを解除・再設定できる")
	await _capture(dialog, "VAHREN_BEAM_PARTICLE_EDITOR")
	_check(_press(dialog, "選んだ人材に割り当てる") and editor.doc.data.persons[0].battle_skill == id,
		"粒子の付いた光線を人材に割り当てる")
	editor.doc.data.bases[1].maps = {"default": ProjectSettings.globalize_path(map_path)}
	editor.doc.data.bases[1].battle_gimmicks = []
	var path := folder.path_join("draft.json")
	editor._save(path)
	var saved := Editor.Document.new()
	var ready := _check(saved.open(path) == OK and saved.data.battle_skills.get(id, {}).get("beam_particles") == expected,
		"作品を保存し直しても発射と命中の設定が一致")
	var original := folder.path_join("export")
	var moved := folder.path_join("moved")
	if ready:
		ready = _check(saved.export_portable(original) == OK and DirAccess.rename_absolute(original, moved) == OK,
			"作品フォルダーに書き出し別の場所へ移動する")
	_forget_preset(launch)
	_forget_preset(hit)
	DirAccess.remove_absolute(map_path)
	DirAccess.remove_absolute(path)
	editor.queue_free()
	await process_frame
	if ready:
		var portable := moved.path_join("シナリオ.json")
		var opened := Editor.Document.new()
		ready = _check(opened.open(portable) == OK, "元の地図・プリセットを削除してから作品を開き直す")
		if ready:
			_check(opened.data.battle_skills[id].beam_particles == expected, "移動した作品の中に粒子設定がある")
			await _reopen_fields(opened.data, id)
			var squad := _battle_stage(opened.data)
			var with_effect := await _single_battle(squad, true)
			var clean: Dictionary = squad.duplicate(true)
			clean.squads[0].leader_skill.erase("beam_particles")
			var without_effect := await _single_battle(clean, false)
			_check(not with_effect.is_empty() and with_effect == without_effect and with_effect.winner == 0,
				"同じ種の命中刻み・毎刻みの体力・勝敗・戦闘照合値が粒子の有無で一致")
			await _simultaneous_battle(squad)
			_run_in_separate_profile(ProjectSettings.globalize_path(portable), folder)
	_validation(launch, hit)
	_finish()


func _open_skills(editor: Node) -> Window:
	if not _press(editor, "技を作る…"):
		return null
	await process_frame
	return editor.get_child(editor.get_child_count() - 1) as Window


func _reopen_fields(data: Dictionary, id: String) -> void:
	var editor := Editor.new()
	editor.initial_data = data
	root.add_child(editor)
	await process_frame
	var dialog := await _open_skills(editor)
	if dialog != null:
		for index in dialog._skills.item_count:
			if dialog._skills.get_item_metadata(index) == id:
				dialog._skills.select(index)
				dialog._skills.item_selected.emit(index)
				break
		var a := dialog.find_child("BeamLaunchParticles", true, false) as OptionButton
		var b := dialog.find_child("BeamHitParticles", true, false) as OptionButton
		_check(a != null and b != null and a.text.contains("作品に保存済み") and b.text.contains("作品に保存済み"),
			"未登録の環境でも画面が作品内のプリセットを表示")
	editor.queue_free()
	await process_frame


func _preset(name: String, color: String) -> Dictionary:
	return {"format": Presets.FORMAT, "version": float(Presets.VERSION), "name": name, "span": 0.48,
		"emitter": {"rate": 1.0, "lifetime": 0.48, "angle": 0.0, "spread": 0.0, "speed": 0.0,
			"gravity": 0.0, "seed": 345.0}, "properties": {"color": color, "size": 26.0}, "keys": {}}


func _forget_preset(preset: Dictionary) -> void:
	var path := Presets.DIRECTORY.path_join(String(preset.name).to_lower().sha256_text() + ".json")
	DirAccess.remove_absolute(path)


func _choose(options: OptionButton, preset_name: String) -> bool:
	if options == null:
		return false
	for index in options.item_count:
		if options.get_item_text(index) == preset_name and not options.is_item_disabled(index):
			options.select(index)
			options.item_selected.emit(index)
			return true
	return false


func _press(node: Node, caption: String) -> bool:
	for child: Button in node.find_children("*", "Button", true, false):
		if child.text == caption:
			child.pressed.emit()
			return true
	return preload("res://tests/strategy_menu_test_input.gd").press_item(node, caption)


func _battle_stage(data: Dictionary) -> Dictionary:
	var core = Strategy.make_core(data)
	for faction: Dictionary in core.scenario.factions:
		faction.player = faction.id == "blue"
	core.new_game(41902)
	var attack: Dictionary = core.make_attack(["pilot", "escort"], "workshop_city")
	var stage := Battle.build_stage(core, attack, "attack")
	var authored: Dictionary = stage.squads[0].leader_skill
	stage._seed = 41902
	stage.extra_gimmicks = []
	stage.weather = "clear"
	stage.squads = [_squad(0, START, authored), _squad(1, TARGET)]
	return stage


func _squad(team: int, position: Vector2, skill := {}, id := "soldier") -> Dictionary:
	var squad := {"team": team, "leader": id, "x": position.x, "y": position.y,
		"facing": [1 if team == 0 else -1, 0], "troops": [], "hold": true}
	if not skill.is_empty():
		squad.leader_skill = skill
	return squad


# 通常の場面の読み込み経路と本物の戦闘計算を使う。
func _start_battle(stage: Dictionary) -> Node:
	var bridge := root.get_node("Bridge")
	bridge.battle_request = {"stage": stage}
	var game: Node = load("res://scenes/main.tscn").instantiate()
	game.paused = true
	root.add_child(game)
	bridge.battle_request.clear()
	game.sim.set_auto(0, false)
	game.sim.set_auto(1, false)
	game.sim.want_events = true
	return game


func _tick(game: Node) -> void:
	game.sim.step()
	game.view.on_step()


func _single_battle(stage: Dictionary, configured: bool, headed := true) -> Dictionary:
	var game := _start_battle(stage)
	var sim = game.sim
	var layer = game.view._beam_particles
	_check((layer != null) == configured, "粒子を設定した技だけに描画を用意")
	var health: Array[Array] = []
	var hits := PackedInt32Array()
	var first := true
	while sim.tick < 390 and sim.winner == -1:
		_tick(game)
		health.append(Array(sim.hp))
		if not sim.events.any(func(event: Dictionary) -> bool: return event.type == "hit"):
			continue
		hits.append(sim.tick)
		if not configured or not is_instance_valid(layer) or not first:
			continue
		first = false
		var beams: PackedFloat32Array = sim.native.get_instant_beams()
		var source := int(beams[0])
		var origin := Vector2(beams[1], beams[2])
		var terrain_height: float = game.view.renderer.ground_at(origin.x, origin.y)
		var expected: Vector2 = game.view.world(origin.x, origin.y, terrain_height) - Vector2(0, 9)
		var target: int = sim.squad_leader[1]
		_check(layer.plays.size() == 2 and layer.plays[0].phase == "launch" and layer.plays[1].phase == "hit"
			and layer.plays.all(func(play: Dictionary) -> bool: return play.tick == sim.tick and play.source == source),
			"同じ刻みの発射と命中に粒子が各1回出る")
		if layer.plays.size() == 2:
			_check(layer.plays[0].anchor.is_equal_approx(expected) and layer.plays[1].target == target
				and layer.plays[1].anchor.is_equal_approx(game.view.foot_of(target)), "実際の発射点と対象の足元に置く")
			if headed:
				await _verify_pixels(game, layer.plays[0].anchor, layer.plays[1].anchor)
		game.view.on_step()
		_check(layer.plays.size() == 2, "同じ刻みをもう一度読んでも増えない")
	_check(not hits.is_empty() and (not configured or not first), "セットした光線の命中を通常戦闘で確認")
	var result := {"health": health, "hits": hits, "winner": sim.winner, "hash": sim.native.checksum()}
	await _close_battle(game)
	return result


func _verify_pixels(game: Node, origin: Vector2, victim: Vector2) -> void:
	game.camera.position = (origin + victim) / 2.0
	game.camera.make_current()
	game.camera.force_update_scroll()
	game.view.advance(0.0)
	await RenderingServer.frame_post_draw
	var result := root.get_texture().get_image()
	var projection: Transform2D = game.view.get_global_transform_with_canvas()
	_check(_colored_near(result, projection * origin, false) and _colored_near(result, projection * victim, true),
		"実画面で発射の朱と命中の桃が同じコマに見える")
	var path := OS.get_environment("VAHREN_BEAM_PARTICLE_BATTLE")
	if not path.is_empty():
		_check(result.save_png(path) == OK, "発射・命中を一緒に描いた通常戦闘画面を保存")
	game.camera.position += Vector2(32, 18)
	game.camera.zoom *= 1.25
	game.camera.force_update_scroll()
	game.view.advance(0.0)
	await RenderingServer.frame_post_draw
	var moved_projection: Transform2D = game.view.get_global_transform_with_canvas()
	var moved := root.get_texture().get_image()
	_check(moved_projection * origin != projection * origin and _colored_near(moved, moved_projection * origin, false)
		and _colored_near(moved, moved_projection * victim, true), "カメラ移動と拡大の後も粒子は地図の同じ場所に付く")


func _colored_near(image: Image, point: Vector2, pink: bool) -> bool:
	var area := Rect2i(Vector2i(point) - Vector2i(10, 10), Vector2i(21, 21))
	for y in range(area.position.y, area.end.y):
		for x in range(area.position.x, area.end.x):
			if x < 0 or y < 0 or x >= image.get_width() or y >= image.get_height():
				continue
			var color := image.get_pixel(x, y)
			if color.r > 0.77 and color.g < 0.46 and (color.b > 0.68 if pink else color.b < 0.37):
				return true
	return false


func _simultaneous_battle(stage: Dictionary) -> void:
	var next := stage.duplicate(true)
	var skill: Dictionary = next.squads[0].leader_skill
	var ordinary := skill.duplicate(true)
	ordinary.erase("beam_particles")
	var source: Dictionary = Loader.units_for({}).soldier
	var harmless := source.duplicate(true)
	harmless.hp = 1
	var immediate := source.duplicate(true)
	# 通常は初回の攻撃までの時間がばらける。両者が同じ刻みに放つ部隊をここで作る。
	immediate.cooldown = 0.01
	next.unit_defs = {"beam_particle_test_target": harmless, "beam_particle_test_caster": immediate}
	for mixed in [false, true]:
		next.squads = [_squad(0, START, ordinary if mixed else skill, "beam_particle_test_caster"),
			_squad(0, START + Vector2(0, 2), skill, "beam_particle_test_caster"),
			_squad(1, TARGET, {}, "beam_particle_test_target")]
		var game := _start_battle(next)
		var sim = game.sim
		var layer = game.view._beam_particles
		for index in 120:
			_tick(game)
			if sim.winner != -1:
				break
		var raw: PackedFloat32Array = sim.native.get_instant_beams()
		var shots: Array = layer.plays.filter(func(play: Dictionary) -> bool: return play.phase == "launch")
		var contacts: Array = layer.plays.filter(func(play: Dictionary) -> bool: return play.phase == "hit")
		if not mixed:
			_check(raw.size() == 12 and shots.size() == 2 and shots[0].tick == shots[1].tick
				and shots[0].source != shots[1].source, "同じ刻みに放った2つの光線を別々に表示")
			_check(contacts.size() == 1 and shots.size() == 2 and contacts[0].source == shots[0].source,
				"先の光線で標的が倒れたら、後の光線は発射だけで命中粒子が出ない")
			for step in 12:
				layer.advance(0.05)
			_check(layer.plays.is_empty(), "決着した後も表示時間が終われば粒子を片付ける")
		else:
			_check(raw.size() == 12 and shots.size() == 1 and shots[0].source == int(raw[6]) and contacts.is_empty(),
				"同じ刻みに旧技が命中しても、設定のある空振りに命中粒子を出さない")
		await _close_battle(game)


func _close_battle(game: Node) -> void:
	game.set_process(false)
	for player: AudioStreamPlayer in game.find_children("*", "AudioStreamPlayer", true, false):
		player.stop()
		player.stream = null
	game.queue_free()
	await process_frame


func _run_in_separate_profile(path: String, folder: String) -> void:
	var profile := ProjectSettings.globalize_path(folder.path_join("fresh_profile"))
	DirAccess.make_dir_recursive_absolute(profile)
	var before := {}
	for key in ["APPDATA", "XDG_DATA_HOME", "VAHREN_BEAM_FRESH_PROFILE"]:
		before[key] = OS.get_environment(key)
		OS.set_environment(key, profile)
	var arguments := ["--headless", "--path", ProjectSettings.globalize_path("res://"), "--script", SCRIPT,
		"--quit-after", "300", "--", "beam_portable=" + path]
	var output := []
	var code := OS.execute(OS.get_executable_path(), arguments, output, true)
	for key in before:
		if String(before[key]).is_empty():
			OS.unset_environment(key)
		else:
			OS.set_environment(key, before[key])
	var log := "".join(output)
	_check(code == 0 and log.contains("beam_portable=pass") and not log.contains("SCRIPT ERROR"),
		"ユーザーデータが空の別プロセスで作品と粒子付き試戦を開く")
	if code != 0 or not log.contains("beam_portable=pass"):
		print(log)


func _fresh_trial(path: String) -> void:
	var profile := OS.get_environment("VAHREN_BEAM_FRESH_PROFILE").replace("\\", "/").to_lower()
	_check(not profile.is_empty() and OS.get_user_data_dir().replace("\\", "/").to_lower().begins_with(profile + "/"),
		"別プロセスは空のユーザーデータ領域を使う")
	_check(Presets.library().presets.is_empty(), "別環境には粒子の登録がない")
	var doc := Editor.Document.new()
	if _check(doc.open(path) == OK, "別環境から移動した作品を開く"):
		await _single_battle(_battle_stage(doc.data), true, false)
	print("beam_portable=" + ("pass" if failed == 0 else "fail"))


func _validation(launch: Dictionary, hit: Dictionary) -> void:
	var beam := Skill.instant_beam("入力の点検")
	_check(Skill.valid(beam), "粒子設定が無い従来の光線は引き続き有効")
	beam.beam_particles = {"launch": launch, "hit": hit}
	_check(Skill.valid(beam), "両方のプリセットが有効")
	var malformed := beam.duplicate(true)
	malformed.beam_particles.hit.emitter.rate = 400
	_check(not Skill.valid(malformed), "壊れたプリセットの値を拒否")
	var collision := beam.duplicate(true)
	collision.beam_particles.hit.emitter.colliders = [
		{"shape": "segment", "a": [0, 0], "b": [5, 8], "response": "stop", "restitution": 0}]
	_check(not Skill.valid(collision), "演出の絶対座標に置いた衝突を技へ持ち込まない")
	var other := Skill.ricochet_shot("別の技")
	other.beam_particles = {"hit": hit}
	_check(not Skill.valid(other), "今回対象外の技には光線の粒子を保存しない")
	var override := Skill.apply({"beam_particles": {"launch": launch}}, Skill.instant_beam("従来の光線"))
	_check(not override.has("beam_particles"), "古い技を適用しても前の粒子が残らない")


func _capture(window: Window, key: String) -> void:
	var path := OS.get_environment(key)
	if path.is_empty():
		return
	await process_frame
	await RenderingServer.frame_post_draw
	_check(window.get_texture().get_image().save_png(path) == OK, "粒子選択の画面を保存")


func _check(condition: bool, title: String) -> bool:
	print(("OK " if condition else "NG ") + title)
	if condition:
		passed += 1
	else:
		failed += 1
	return condition


func _finish() -> void:
	print("光線の粒子　成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed > 0))
