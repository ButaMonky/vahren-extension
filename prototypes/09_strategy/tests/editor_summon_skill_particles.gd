# 召喚の詠唱と実際に出現した兵の粒子を、持ち運んだ作品と通常戦闘で確かめる。
extends SceneTree

const Editor := preload("res://scripts/strategy/strategy_map_editor.gd")
const Loader := preload("res://scripts/data_loader.gd")
const Presets := preload("res://scripts/strategy/cutscene_particle_presets.gd")
const Skill := preload("res://scripts/combat_skill.gd")
const Strategy := preload("res://scripts/strategy/strategy_data.gd")
const Battle := preload("res://scripts/strategy/strategy_battle.gd")
const Map := preload("res://scripts/battle_map.gd")
const Footprint := preload("res://scripts/map_footprint.gd")
const SCRIPT := "res://tests/editor_summon_skill_particles.gd"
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
	var folder := OS.get_temp_dir().path_join("vahren-summon-particles-%d" % OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(folder)
	var draft_map := folder.path_join("floor.json")
	var raw := Map.blank_dict(24, 18)
	raw.terrain_palette.g = "dirt"
	var file := FileAccess.open(draft_map, FileAccess.WRITE)
	file.store_string(Map.dict_to_text(raw))
	file.close()
	var both := {"cast": _preset("詠唱 " + folder.get_file(), "#ff2400"),
		"appear": _preset("出現 " + folder.get_file(), "#ff14f5")}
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
		await _verify_battle(opened.data, id, both, folder)
		_verify_fresh_profile(portable, folder)
	_finish()


func _author(folder: String, map_path: String, both: Dictionary) -> String:
	_check(Presets.save_new(Presets.DIRECTORY, both.cast).is_empty()
		and Presets.save_new(Presets.DIRECTORY, both.appear).is_empty(), "詠唱用と出現用のプリセットを登録")
	var editor := Editor.new()
	editor.initial_data = Loader.load_json("res://data/strategy/city_workshop.json")
	root.add_child(editor)
	await process_frame
	if not _check(_press(editor, "技を作る…"), "戦略マップから技を作る画面を開く"):
		editor.queue_free()
		return ""
	await process_frame
	var dialog := editor.get_child(editor.get_child_count() - 1) as Window
	if not _check(_press(dialog, "召喚を追加"), "召喚を追加"):
		editor.queue_free()
		return ""
	var id: String = dialog._active
	var place := dialog.find_child("SummonCastParticles", true, false) as OptionButton
	var hit := dialog.find_child("SummonAppearParticles", true, false) as OptionButton
	var skill: Dictionary = editor.doc.data.battle_skills[id]
	if not _check(_choose(place, both.cast.name) and _choose(hit, both.appear.name)
			and skill.get("summon_particles") == both, "詠唱と出現のプリセットを別々に選べる"):
		editor.queue_free()
		return ""
	hit.select(0)
	hit.item_selected.emit(0)
	_check(skill.summon_particles == {"cast": both.cast} and _choose(hit, both.appear.name),
		"出現の設定だけを解除して選び直せる")
	(dialog.find_child("SkillWindup", true, false) as SpinBox).value = 0.2
	(dialog.find_child("SkillSummonCount", true, false) as SpinBox).value = 2
	(dialog.find_child("SkillSummonAliveCap", true, false) as SpinBox).value = 2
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


func _verify_battle(data: Dictionary, id: String, both: Dictionary, folder: String) -> void:
	var stage := _stage(data)
	var skill: Dictionary = data.battle_skills[id]
	_check(stage.squads[0].leader_skill == skill and skill.summon_particles == both and Skill.valid(skill),
		"保存した設定が戦略の編成から通常戦闘へ渡る")
	stage.squads = [_squad(0, START, skill), _squad(1, TARGET, {}, "summon_idle")]
	var authored := await _fight(stage, {"capture": true, "limit": 65})
	var plain := stage.duplicate(true)
	plain.squads[0].leader_skill.erase("summon_particles")
	var baseline := await _fight(plain, {"limit": 65})
	_check(authored.casts.size() == 1 and authored.spawns.size() == 2 and authored.plays == ["cast", "appear", "appear"]
		and authored.anchors, "実詠唱1回と出現した2人の足元にそれぞれ一度だけ表示")
	_check(baseline.no_layer and authored.history == baseline.history and authored.hash == baseline.hash
		and authored.winner == baseline.winner, "粒子の有無で毎刻みの体力・編成・勝敗・照合値が一致")
	var interrupted := await _fight(stage, {"interrupt": true, "limit": 65})
	_check(interrupted.casts.size() == 1 and interrupted.spawns.is_empty() and interrupted.plays == ["cast"]
		and interrupted.history.back()[0][0] == 0.0,
		"詠唱中に倒れた術者の出現粒子は表示しない")
	var blocked := stage.duplicate(true)
	blocked.map = _blocked_map(folder)
	var failed_spawn := await _fight(blocked, {"limit": 32})
	_check(failed_spawn.casts.size() == 1 and failed_spawn.spawns.is_empty() and failed_spawn.plays == ["cast"],
		"周囲に足場がない所では詠唱の粒子だけが出る")
	var simultaneous := stage.duplicate(true)
	var second := skill.duplicate(true)
	second.summon_particles.cast.properties.color = "#11efd9"
	second.summon_particles.appear.properties.color = "#ffe05e"
	var separation := Vector2(0, 6)
	simultaneous.squads = [_squad(0, START, skill, "summon_fast"), _squad(0, START + separation, second, "summon_fast"),
		_squad(1, TARGET, {}, "summon_idle"), _squad(1, TARGET + separation, {}, "summon_idle")]
	var both_sources := await _fight(simultaneous, {"limit": 10})
	_check(both_sources.casts.size() == 2 and both_sources.casts[0].tick == both_sources.casts[1].tick
		and both_sources.spawns.size() == 4 and both_sources.plays.count("cast") == 2 and both_sources.plays.count("appear") == 4
		and both_sources.anchors and both_sources.styles == {
			0: {"cast": both.cast.properties.color, "appear": both.appear.properties.color},
			1: {"cast": "#11efd9", "appear": "#ffe05e"}},
		"同じ刻みの別の術者と、その兵の出現を各自の色で表示")
	var recursive := stage.duplicate(true)
	recursive.squads[0].leader_skill.unit = "summon_recursive"
	var children := await _fight(recursive, {"limit": 95})
	_check(children.recursive_ready and children.casts.size() == 1 and children.spawns.size() == 2
		and children.plays == ["cast", "appear", "appear"], "召喚された兵が召喚技を持っていても次の詠唱や出現がない")
	var rebuilt := await _fight(stage, {"rebuild": true, "limit": 50})
	_check(rebuilt.preview_rebuilt and rebuilt.map_rebuilt and rebuilt.replayed == 0
		and rebuilt.casts.size() == 1 and rebuilt.spawns.size() == 2 and rebuilt.plays == ["cast", "appear", "appear"],
		"同じ刻みのビュー再初期化と地図切替で再生せず、新しい兵の出現は一度ずつ拾う")
	var boundary_stage := stage.duplicate(true)
	var quick := skill.duplicate(true)
	quick.windup = 0.01
	# 番号2の術者は2刻み目に敵を探し、切替後に初めて発動する。
	boundary_stage.squads = [_squad(0, START, quick, "summon_fast"), _squad(0, Vector2(2.5, 15.5), {}, "summon_idle"),
		_squad(0, START + separation, quick, "summon_fast"), _squad(1, TARGET, {}, "summon_idle"),
		_squad(1, TARGET + separation, {}, "summon_idle")]
	var boundary := await _fight(boundary_stage, {"switch_before_rebuild": true, "limit": 7})
	_check(boundary.casts.size() == 2 and boundary.spawns.size() == 2 and boundary.map_projection,
		"切替と描画再設定の間の詠唱・出現だけを、新しい標高で一度ずつ表示")
	var invalid := skill.duplicate(true)
	invalid.summon_particles.cast.emitter.rate = 400
	var other := Skill.spear("別の技")
	other.summon_particles = both
	_check(not Skill.valid(invalid) and not Skill.valid(other), "壊れた値や対象外の技への設定を拒否")
	_check(not Skill.apply(Skill.apply({}, skill, {"soldier": 0}), other).has("summon_particles"),
		"別の技への上書きで前の粒子設定が消える")


func _blocked_map(folder: String) -> String:
	var raw := Map.blank_dict(24, 18)
	raw.terrain_palette.g = "dirt"
	var holes := PackedByteArray()
	holes.resize(24 * 18)
	for y in range(4, 11):
		for x in range(4, 11):
			if Vector2i(x, y) != Vector2i(START):
				holes[y * 24 + x] = 1
	Footprint.set_ranges(raw, holes)
	var path := folder.path_join("blocked.json")
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(Map.dict_to_text(raw))
	file.close()
	return path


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
	var layer = game.view.get("_summon_skill_particles")
	var first_id: int = sim.n
	var result := {"casts": [], "spawns": [], "plays": [], "anchors": true, "no_layer": layer == null,
		"history": [], "styles": {}, "recursive_ready": false, "preview_rebuilt": false, "map_rebuilt": false, "replayed": 0, "switched": false, "map_projection": false}
	for frame in int(options.limit):
		sim.step()
		game.view.on_step()
		result.history.append([sim.hp.duplicate(), sim.squad_n, sim.summon_sources.duplicate()])
		var cast_rows: PackedFloat32Array = sim.native.get_summon_casts()
		for row in range(0, cast_rows.size(), 4):
			if cast_rows[row + 3] != 0.0:
				continue
			var source := int(cast_rows[row])
			var tile := Vector2(cast_rows[row + 1], cast_rows[row + 2])
			result.casts.append({"tick": sim.tick, "source": source, "tile": tile, "point": game.view.project_foot(tile, source)})
		for child in range(first_id, sim.n):
			var caster: int = sim.summon_sources[child]
			if caster >= 0:
				result.spawns.append({"tick": sim.tick, "source": caster, "target": child,
					"tile": sim.pos[child], "point": game.view.foot_of(child)})
				result.recursive_ready = result.recursive_ready or sim.types[sim.utype[child]].has("summon_wave")
		first_id = sim.n
		if layer != null:
			for play: Dictionary in layer.plays:
				if play.tick != sim.tick:
					continue
				var matches: Array = result.casts if play.phase == "cast" else result.spawns
				result.anchors = result.anchors and matches.any(func(row: Dictionary) -> bool:
					return (row.tick == play.tick and row.source == play.source
						and (play.phase != "appear" or row.target == play.target)
						and row.point.is_equal_approx(play.anchor)))
				result.plays.append(play.phase)
				var style: Dictionary = result.styles.get(play.source, {})
				style[play.phase] = play.shot.tracks[0].properties.color
				result.styles[play.source] = style
		if options.get("interrupt", false) and result.casts.size() == 1 and result.casts[0].tick == sim.tick:
			sim.native.add_hazard({"shape": "circle", "center": START, "radius": 0.2,
				"t0": sim.tick + 1, "t1": sim.tick + 2, "dps": 6000.0})
		if options.get("rebuild", false) and not result.casts.is_empty() and not result.preview_rebuilt:
			game.view.setup(sim, game.tileset)
			layer = game.view.get("_summon_skill_particles")
			game.view.on_step()
			result.preview_rebuilt = true
			result.replayed += layer.plays.size()
		if options.get("switch_before_rebuild", false) and result.casts.size() == 1 and not result.switched:
			# 通常戦闘の複数刻みと同じく、描画を作り直す前に新しい地図の計算を進める。
			var taller := Map.blank_dict(24, 18)
			taller.height.fill("12".repeat(24))
			taller.height[0] = "25" + "12".repeat(23)
			sim.switch_map(taller, [], "keep")
			result.switched = true
		if not result.spawns.is_empty() and result.spawns[0].tick == sim.tick:
			if result.switched and not result.map_rebuilt:
				game._rebuild_after_switch()
				game.view.on_step()
				var native_rows: Array = [result.casts.back()] + result.spawns
				result.map_projection = _check_new_map_projection(game, native_rows)
				layer = game.view.get("_summon_skill_particles")
				result.map_rebuilt = true
			if options.get("capture", false) and layer != null and DisplayServer.get_name() != "headless":
				await _verify_pixels(game, result.casts[0].point, result.spawns[0].point)
			if options.get("rebuild", false) and not result.map_rebuilt:
				sim.switch_map(Map.blank_dict(24, 18), [], "keep")
				game._rebuild_after_switch()
				layer = game.view.get("_summon_skill_particles")
				game.view.on_step()
				result.map_rebuilt = true
				result.replayed += layer.plays.size()
		if sim.winner != -1:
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


# 描画設定前の古い標高からずれ、新しい地表に一致した通知だけを数える。
func _check_new_map_projection(game: Node, rows: Array) -> bool:
	var layer = game.view.get("_summon_skill_particles")
	if layer == null or layer.plays.size() != rows.size():
		return false
	for index in rows.size():
		var native_row: Dictionary = rows[index]
		var play: Dictionary = layer.plays[index]
		var actor: int = native_row.get("target", native_row.source)
		var expected: Vector2 = game.view.project_foot(native_row.tile, actor)
		if play.tick != native_row.tick or play.source != native_row.source or play.target != native_row.get("target", -1) \
				or not play.anchor.is_equal_approx(expected) or expected.is_equal_approx(native_row.point):
			return false
	return true


func _verify_pixels(game: Node, origin: Vector2, target: Vector2) -> void:
	game.camera.position = (origin + target) / 2.0
	game.camera.make_current()
	game.camera.force_update_scroll()
	game.view.advance(0.0)
	await RenderingServer.frame_post_draw
	var result := root.get_texture().get_image()
	var transform: Transform2D = game.view.get_global_transform_with_canvas()
	_check(_separate_colors(result, transform * origin, transform * target),
		"重ならない二つの測定枠で詠唱と出現の粒子の色を確認")
	var path := OS.get_environment("VAHREN_SUMMON_PARTICLE_CAPTURE")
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
		"カメラを移動・拡大しても術者と出現した兵の足元に付く")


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
	var profile := OS.get_environment("VAHREN_SUMMON_PARTICLE_PROFILE").replace("\\", "/").to_lower()
	_check(not profile.is_empty() and OS.get_user_data_dir().replace("\\", "/").to_lower().begins_with(profile + "/")
		and Presets.library().presets.is_empty(), "別の未登録ユーザーデータ領域を使う")
	if _check(doc.open(path) == OK, "作品を別環境から開く"):
		var stage := _stage(doc.data)
		var skill: Dictionary = stage.squads[0].leader_skill
		stage.squads = [_squad(0, START, skill), _squad(1, TARGET, {}, "summon_idle")]
		var result := await _fight(stage, {"limit": 50})
		_check(result.plays == ["cast", "appear", "appear"], "別の未登録環境で詠唱と出現が再生される")
	print("summon_particle_receiver=" + ("pass" if failed == 0 else "fail"))


func _verify_fresh_profile(portable: String, folder: String) -> void:
	var profile := ProjectSettings.globalize_path(folder.path_join("fresh-profile"))
	DirAccess.make_dir_recursive_absolute(profile)
	var absolute_path := ProjectSettings.globalize_path(portable)
	var previous := {}
	for key in ["APPDATA", "XDG_DATA_HOME", "VAHREN_SUMMON_PARTICLE_PROFILE"]:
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
	if not _check(code == 0 and log.contains("summon_particle_receiver=pass") and not log.contains("SCRIPT ERROR"),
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
	var recursive := fast.duplicate(true)
	recursive.ranged = true
	recursive.range = 12.0
	recursive.summon_wave = {"unit_type": 0, "count": 1, "alive_cap": 2, "windup": 0.2}
	stage.unit_defs = {"summon_idle": idle, "summon_fast": fast, "summon_recursive": recursive}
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
	print("summon_skill_particles: 成功 ", passed, "、失敗 ", failed)
	quit(int(failed > 0))
