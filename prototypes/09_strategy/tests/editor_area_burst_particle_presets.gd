# 範囲技の実発動と命中の粒子を、戦闘通知・持ち運んだ作品・通常戦闘で確かめる。
extends SceneTree

const Editor := preload("res://scripts/strategy/strategy_map_editor.gd")
const Loader := preload("res://scripts/data_loader.gd")
const Presets := preload("res://scripts/strategy/cutscene_particle_presets.gd")
const Skill := preload("res://scripts/combat_skill.gd")
const Strategy := preload("res://scripts/strategy/strategy_data.gd")
const Battle := preload("res://scripts/strategy/strategy_battle.gd")
const Map := preload("res://scripts/battle_map.gd")
const SCRIPT := "res://tests/editor_area_burst_particle_presets.gd"
const START := Vector2(7.5, 7.5)
const TARGET := Vector2(12.5, 7.5)

const PULSE_METHOD := &"get_area_burst_pulses"
const RATE := 30
const SIZE := Vector2i(16, 14)
const CENTER := Vector2(8.5, 6.5)
const FIRST := Vector2(5.5, 6.5)
const SECOND := Vector2(6.5, 5.5)
const RADIUS := 1.25
const POWER := 8.0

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
	var mode := OS.get_cmdline_user_args()
	if not mode.has("legacy"):
		if not _check(ClassDB.class_exists("BattleNative"), "戦闘ライブラリを読み込む"):
			_finish()
			return
		_check_native_events()
		if mode.has("native_only"):
			_finish()
			return
	root.size = Vector2i(1920, 1080)
	var folder := OS.get_temp_dir().path_join("vahren-area-burst-particles-%d" % OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(folder)
	var draft_map := folder.path_join("floor.json")
	var raw := Map.blank_dict(24, 18)
	raw.terrain_palette.g = "dirt"
	var file := FileAccess.open(draft_map, FileAccess.WRITE)
	file.store_string(Map.dict_to_text(raw))
	file.close()
	var both := {"activate": _preset("発動 " + folder.get_file(), "#ff2400"),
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
		if mode.has("legacy"):
			await _verify_legacy(opened.data, id)
		else:
			await _verify_battle(opened.data, id, both)
			_verify_fresh_profile(portable, folder)
	_finish()


func _author(folder: String, map_path: String, both: Dictionary) -> String:
	_check(Presets.save_new(Presets.DIRECTORY, both.activate).is_empty()
		and Presets.save_new(Presets.DIRECTORY, both.hit).is_empty(), "発動用と命中用のプリセットを登録")
	var editor := Editor.new()
	editor.initial_data = Loader.load_json("res://data/strategy/city_workshop.json")
	root.add_child(editor)
	await process_frame
	if not _check(_press(editor, "技を作る…"), "戦略マップから技を作る画面を開く"):
		editor.queue_free()
		return ""
	await process_frame
	var dialog := editor.get_child(editor.get_child_count() - 1) as Window
	if not _check(_press(dialog, "範囲技を追加"), "範囲技を追加"):
		editor.queue_free()
		return ""
	var id: String = dialog._active
	var place := dialog.find_child("AreaActivateParticles", true, false) as OptionButton
	var hit := dialog.find_child("AreaHitParticles", true, false) as OptionButton
	var skill: Dictionary = editor.doc.data.battle_skills[id]
	if not _check(_choose(place, both.activate.name) and _choose(hit, both.hit.name)
			and skill.get("area_burst_particles") == both, "発動と命中のプリセットを別々に選べる"):
		editor.queue_free()
		return ""
	hit.select(0)
	hit.item_selected.emit(0)
	_check(skill.area_burst_particles == {"activate": both.activate} and _choose(hit, both.hit.name),
		"命中の設定だけを解除して選び直せる")
	(dialog.find_child("SkillWindup", true, false) as SpinBox).value = 0.2
	(dialog.find_child("SkillRadius", true, false) as SpinBox).value = 1.25
	(dialog.find_child("SkillPulseCount", true, false) as SpinBox).value = 2
	(dialog.find_child("SkillPulseInterval", true, false) as SpinBox).value = 0.5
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
	_check(stage.squads[0].leader_skill == skill and skill.area_burst_particles == both and Skill.valid(skill),
		"保存した設定が戦略の編成から通常戦闘へ渡る")
	stage.squads = [_squad(0, START, skill), _squad(1, TARGET, {}, "area_idle")]
	var options := {"after": 15, "push": Vector2(30, 0)}
	var with_pixels := options.duplicate()
	with_pixels.capture = true
	var result := await _fight(stage, with_pixels)
	var plain := stage.duplicate(true)
	plain.squads[0].leader_skill.erase("area_burst_particles")
	var baseline := await _fight(plain, options)
	_check(result.activations.size() == 2 and result.hits.size() == 2 and result.plays == ["activate", "hit", "activate", "hit"]
		and result.activations[1].tick - result.activations[0].tick == 15 and result.anchors,
		"最初と最後の各発動・実命中に対応して一度ずつ表示する")
	_check(result.activations.size() == 2 and result.hits.size() == 2
		and result.activations[0].tile == result.activations[1].tile
		and result.activations[0].tile.distance_to(result.hits[0].tile) > 0.8,
		"発動中心を固定し、実際に当たった相手の移動後の足元に命中を表示")
	_check(baseline.no_layer and result.history == baseline.history and result.hits == baseline.hits
		and result.hash == baseline.hash and result.winner == baseline.winner, "設定の有無で毎刻みのHP・命中・勝敗・照合値が一致")
	var simultaneous := stage.duplicate(true)
	var alternate := skill.duplicate(true)
	alternate.area_burst_particles.activate.properties.color = "#12eacc"
	simultaneous.squads = [_squad(0, START, skill, "area_fast"), _squad(0, START + Vector2(0, 2), alternate, "area_fast"),
		_squad(1, TARGET, {}, "area_idle")]
	var same_tick := await _fight(simultaneous, {"after": 0, "push": Vector2(0, 180)})
	_check(same_tick.activations.size() == 2 and same_tick.activations[0].tick == same_tick.activations[1].tick
		and same_tick.activations[0].tile == same_tick.activations[1].tile and same_tick.hits.is_empty()
		and same_tick.plays == ["activate", "activate"] and same_tick.anchors
		and same_tick.styles == {0: both.activate.properties.color, 1: "#12eacc"},
		"同じ刻み・同じ中心の空発動も、各術者の色で一度ずつ表示")
	var interrupted := await _fight(stage, {"interrupt": true, "limit": 55})
	_check(interrupted.pending and interrupted.activations.is_empty() and interrupted.hits.is_empty()
		and interrupted.plays.is_empty() and interrupted.history.back()[0] == 0.0, "溜めの途中で倒れた術者に発動・命中表示を出さない")
	var invalid := skill.duplicate(true)
	invalid.area_burst_particles.activate.emitter.rate = 400.0
	var other := Skill.homing_shot("別の技")
	other.area_burst_particles = both
	_check(not Skill.valid(invalid) and not Skill.valid(other), "壊れた値や対象外の技への設定を拒否")
	_check(not Skill.apply(Skill.apply({}, skill), other).has("area_burst_particles"), "別の技へ替えると粒子設定が消える")


func _verify_legacy(data: Dictionary, id: String) -> void:
	var stage := _stage(data)
	stage.squads = [_squad(0, START, data.battle_skills[id]), _squad(1, TARGET, {}, "area_idle")]
	var result := await _fight(stage, {"limit": 32})
	_check(not result.capability and result.hits.size() == 1 and result.plays == ["hit"] and result.anchors,
		"旧DLLでは実命中を表示し、発動位置を推測しない")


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
	var layer = game.view.get("_area_burst_particles")
	var result := {"activations": [], "hits": [], "plays": [], "anchors": true, "no_layer": layer == null,
		"history": [], "styles": {}, "pending": false, "capability": sim.native.has_method(PULSE_METHOD)}
	var first := -1
	for frame in int(options.get("limit", 100)):
		sim.step()
		game.view.on_step()
		result.history.append(sim.hp.duplicate())
		var rows := PackedFloat32Array()
		if result.capability:
			rows = sim.native.call(PULSE_METHOD)
		for row in range(0, rows.size(), 4):
			var center := Vector2(rows[row + 1], rows[row + 2])
			result.activations.append({"tick": sim.tick, "source": int(rows[row]), "tile": center,
				"point": game.view._area_burst_layer._ground(center)})
		var events: PackedFloat32Array = sim.native.get_events()
		for row in range(0, events.size(), 5):
			if int(events[row]) != 0 or (int(events[row + 3]) & 4) == 0:
				continue
			var source := int(events[row + 1])
			if not sim.types[sim.utype[source]].has("area_burst"):
				continue
			var target := int(events[row + 2])
			result.hits.append({"tick": sim.tick, "source": source, "target": target,
				"tile": sim.pos[target], "point": game.view.foot_of(target)})
		if layer != null:
			for play: Dictionary in layer.plays:
				if play.tick != sim.tick:
					continue
				var matches: Array = result.activations if play.phase == "activate" else result.hits
				result.anchors = result.anchors and matches.any(func(row: Dictionary) -> bool:
					return (row.tick == play.tick and row.source == play.source
						and (play.phase != "hit" or row.target == play.target)
						and row.point.is_equal_approx(play.anchor)))
				result.plays.append(play.phase)
				if play.phase == "activate":
					result.styles[play.source] = play.shot.tracks[0].properties.color
		if not result.pending and not sim.native.get_area_bursts().is_empty():
			result.pending = true
			var push: Vector2 = options.get("push", Vector2.ZERO)
			if push != Vector2.ZERO:
				sim.native.add_hazard({"shape": "circle", "center": TARGET, "radius": 0.2,
					"t0": sim.tick + 1, "t1": sim.tick + 2, "push": push})
			if options.get("interrupt", false):
				sim.native.add_hazard({"shape": "circle", "center": START, "radius": 0.2,
					"t0": sim.tick + 1, "t1": sim.tick + 2, "dps": 6000.0})
		if first < 0 and not result.activations.is_empty():
			first = sim.tick
			if options.get("capture", false) and layer != null and DisplayServer.get_name() != "headless" and not result.hits.is_empty():
				await _verify_pixels(game, result.activations[0].point, result.hits[0].point)
		if (first >= 0 and sim.tick >= first + int(options.get("after", 0))) or sim.winner != -1:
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
		"重ならない二つの測定枠で発動と命中の粒子の色を確認")
	var path := OS.get_environment("VAHREN_AREA_PARTICLE_CAPTURE")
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
		"カメラを移動・拡大しても発動位置と足元に付く")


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
	var profile := OS.get_environment("VAHREN_AREA_PARTICLE_PROFILE").replace("\\", "/").to_lower()
	_check(not profile.is_empty() and OS.get_user_data_dir().replace("\\", "/").to_lower().begins_with(profile + "/")
		and Presets.library().presets.is_empty(), "別の未登録ユーザーデータ領域を使う")
	var open_result := doc.open(path)
	if open_result != OK:
		print("portable file=", path, ", exists=", FileAccess.file_exists(path), ", error=", open_result)
	if _check(open_result == OK, "作品を別環境から開く"):
		var stage := _stage(doc.data)
		var skill: Dictionary = stage.squads[0].leader_skill
		stage.squads = [_squad(0, START, skill), _squad(1, TARGET, {}, "area_idle")]
		var result := await _fight(stage, {"after": 0})
		_check(result.plays == ["activate", "hit"], "別の未登録環境で発動と実命中の両方が出る")
	print("area_particle_receiver=" + ("pass" if failed == 0 else "fail"))


func _verify_fresh_profile(portable: String, folder: String) -> void:
	var profile := ProjectSettings.globalize_path(folder.path_join("fresh-profile"))
	DirAccess.make_dir_recursive_absolute(profile)
	var absolute_path := ProjectSettings.globalize_path(portable)
	var previous := {}
	for key in ["APPDATA", "XDG_DATA_HOME", "VAHREN_AREA_PARTICLE_PROFILE"]:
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
	if not _check(code == 0 and log.contains("area_particle_receiver=pass") and not log.contains("SCRIPT ERROR"),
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
	stage.unit_defs = {"area_idle": idle, "area_fast": fast}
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


# ID 0・1 は1刻み目に構え、ID 6 の地面の技は6刻み目に設置する。
func _native_fixture() -> Object:
	var battle: Object = ClassDB.instantiate("BattleNative")
	var heights := PackedInt32Array()
	var walk := PackedByteArray()
	var costs := PackedInt32Array()
	heights.resize(SIZE.x * SIZE.y)
	walk.resize(heights.size())
	walk.fill(1)
	costs.resize(heights.size())
	costs.fill(10)
	battle.set_map(SIZE.x, SIZE.y, heights, walk, costs, heights)
	battle.set_rules({"tick_rate": RATE, "damage_random": 0.0})
	var unit := {"hp": 100.0, "atk": POWER, "radius": 0.25, "cooldown": 0.0, "speed": 0.0, "range": 4.0, "ranged": true}
	var area := unit.duplicate()
	area.area_burst = {"radius": RADIUS, "windup": 5.0 / RATE}
	var repeating: int = battle.add_unit_type(area)
	var single: int = battle.add_unit_type(area)
	battle.set_area_burst_repeat(repeating, 2, 0.10)
	var field := unit.duplicate()
	field.ground_field = {"radius": RADIUS, "duration": 1.0, "interval": 0.5, "atk_factor": 1.0}
	var ground: int = battle.add_unit_type(field)
	var neutral := unit.duplicate()
	neutral.range = 0.0
	var idle: int = battle.add_unit_type(neutral)
	battle.begin(376)
	battle.add_squad(0, repeating, FIRST, Vector2.RIGHT)
	battle.add_squad(0, single, SECOND, Vector2.RIGHT)
	for point in [Vector2(1.5, 1.5), Vector2(1.5, 11.5), Vector2(13.5, 1.5), Vector2(13.5, 11.5)]:
		battle.add_squad(0, idle, point, Vector2.RIGHT)
	battle.add_squad(0, ground, Vector2(6.5, 7.5), Vector2.RIGHT)
	battle.add_squad(1, idle, CENTER, Vector2.LEFT)
	battle.finish_setup()
	battle.set_auto_team(0, false)
	battle.set_auto_team(1, false)
	return battle


func _check_native_events() -> void:
	var battle := _native_fixture()
	var introduced: bool = battle.has_method(PULSE_METHOD)
	_check(introduced, "術者つき範囲発動通知を利用できる")
	battle.step()
	var pending: PackedFloat32Array = battle.get_area_bursts()
	_check(pending == PackedFloat32Array([0, CENTER.x, CENTER.y, RADIUS, 0, 1, CENTER.x, CENTER.y, RADIUS, 0]),
		"同じ中心を狙う2人が1刻み目に構える")
	_check(battle.get_area_impacts().is_empty(), "構え中は確定済みの円がない")
	var ready_empty := true
	# 既存地図効果が範囲技の発動より先に対象を押し、別種の被弾通知も残す。
	battle.add_hazard({"shape": "circle", "center": CENTER, "radius": 0.2,
		"t0": 6, "t1": 7, "push": Vector2(0, 180), "dps": 30.0})
	for tick in range(2, 6):
		battle.step()
		if introduced:
			ready_empty = ready_empty and battle.call(PULSE_METHOD).is_empty()
	battle.step()
	var scene_row := PackedFloat32Array([CENTER.x, CENTER.y, RADIUS, POWER])
	var previous: PackedFloat32Array = battle.get_area_impacts()
	var events: PackedFloat32Array = battle.get_events()
	_check(previous == scene_row + scene_row + scene_row and battle.get_ground_fields().size() == 7,
		"同じ円が景観用に3件あり、そのうち1件は地面の技")
	_check(events == PackedFloat32Array([3, -1, 7, 0, 6]) and battle.get_hp()[7] == 99.0,
		"範囲の命中は0件で、地図効果だけが対象を押して傷つける")
	if introduced:
		_check(ready_empty and battle.call(PULSE_METHOD) == PackedFloat32Array([0, CENTER.x, CENTER.y, RADIUS, 1, CENTER.x, CENTER.y, RADIUS]),
			"同じ刻み・同じ中心でも、範囲の術者2人だけを順番に区別する")
	battle.step()
	if introduced:
		_check(battle.call(PULSE_METHOD).is_empty(), "次の刻みに前の発動を持ち越さない")
	battle.step()
	battle.step()
	_check(battle.get_area_bursts().is_empty() and battle.get_area_impacts() == scene_row,
		"最後の繰り返しは待機状態が消えても確定する")
	if introduced:
		_check(battle.call(PULSE_METHOD) == PackedFloat32Array([0, CENTER.x, CENTER.y, RADIUS]),
			"最後の実発動も術者と中心を保持する")
		_check_cancelled(false)
		_check_cancelled(true)


func _check_cancelled(switch_map: bool) -> void:
	var battle := _native_fixture()
	battle.step()
	if switch_map:
		var heights := PackedInt32Array()
		var walk := PackedByteArray()
		var costs := PackedInt32Array()
		heights.resize(SIZE.x * SIZE.y)
		walk.resize(heights.size())
		walk.fill(1)
		costs.resize(heights.size())
		costs.fill(10)
		battle.switch_map(SIZE.x, SIZE.y, heights, walk, costs, heights, battle.get_positions())
	else:
		for caster in [FIRST, SECOND]:
			battle.add_hazard({"shape": "circle", "center": caster, "radius": 0.2, "t0": 2, "t1": 3, "dps": 10000.0})
	var clean := true
	for tick in range(2, 7):
		battle.step()
		clean = clean and battle.call(PULSE_METHOD).is_empty()
	_check(clean and battle.get_area_bursts().is_empty(),
		"地図切替で中断した範囲技は通知しない" if switch_map else "術者が倒れたら発動を通知しない")


func _check(ok: bool, title: String) -> bool:
	print(("OK " if ok else "NG ") + title)
	if ok:
		passed += 1
	else:
		failed += 1
	return ok


func _finish() -> void:
	print("area_burst_particle_presets: 成功 ", passed, "、失敗 ", failed)
	quit(int(failed > 0))
