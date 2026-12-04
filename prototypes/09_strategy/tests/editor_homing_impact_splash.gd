# 設定した追尾弾を保存し、通常戦闘の追加ダメージと着弾の粒子を確かめる。
extends SceneTree

const Editor := preload("res://scripts/strategy/strategy_map_editor.gd")
const Loader := preload("res://scripts/data_loader.gd")
const Skill := preload("res://scripts/combat_skill.gd")
const Presets := preload("res://scripts/strategy/cutscene_particle_presets.gd")
const Strategy := preload("res://scripts/strategy/strategy_data.gd")
const Battle := preload("res://scripts/strategy/strategy_battle.gd")
const Map := preload("res://scripts/battle_map.gd")
const AIM := Vector2(11.5, 8.5)
const SPLASH_FLAG := 8

var passed := 0
var failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if not _check(ClassDB.class_has_method("BattleNative", "get_homing_impact_splashes"),
			"着弾の追加効果を使える戦闘用ライブラリ"):
		_finish()
		return
	root.size = Vector2i(1920, 1080)
	var folder := OS.get_temp_dir().path_join("vahren-impact-splash-%d" % OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(folder)
	var map_path := folder.path_join("floor.json")
	var terrain := Map.blank_dict(25, 18)
	terrain.terrain_palette.g = "dirt"
	var file := FileAccess.open(map_path, FileAccess.WRITE)
	file.store_string(Map.dict_to_text(terrain))
	file.close()
	var authored := folder.path_join("splash.json")
	var id := await _author(authored, map_path, folder.get_file())
	var doc := Editor.Document.new()
	if not id.is_empty() and _check(doc.open(authored) == OK, "制作した作品を別の文書として開く"):
		await _battle(doc.data, id)
	_finish()


func _author(path: String, map_path: String, unique_name: String) -> String:
	var preset := {"format": Presets.FORMAT, "version": float(Presets.VERSION), "name": unique_name, "span": 0.48,
		"emitter": {"rate": 1.0, "lifetime": 0.48, "angle": 0.0, "spread": 0.0,
			"speed": 0.0, "gravity": 0.0, "seed": 352.0},
		"properties": {"color": "#fdd863", "size": 30.0}, "keys": {}}
	if not _check(Presets.save_new(Presets.DIRECTORY, preset).is_empty(), "直撃に使う粒子のプリセットを登録"):
		return ""
	var editor := Editor.new()
	editor.initial_data = Loader.load_json("res://data/strategy/city_workshop.json")
	root.add_child(editor)
	await process_frame
	if not _check(_press(editor, "技を作る…"), "戦略マップエディターから技を作る画面を開く"):
		editor.queue_free()
		return ""
	var dialog := editor.get_child(editor.get_child_count() - 1) as Window
	if not _check(_press(dialog, "追尾弾を追加"), "追尾弾を追加する"):
		editor.queue_free()
		return ""
	var key: String = dialog._active
	var skill: Dictionary = editor.doc.data.battle_skills[key]
	var toggle := dialog.find_child("SkillImpactSplash", true, false) as CheckButton
	var radius := dialog.find_child("SkillImpactRadius", true, false) as SpinBox
	var power := dialog.find_child("SkillImpactPower", true, false) as SpinBox
	if not _check(toggle != null and radius != null and power != null, "着弾の半径と威力を設定できる"):
		editor.queue_free()
		return ""
	_check(not toggle.button_pressed and not radius.editable and not skill.has("impact_splash"),
		"追尾弾を追加したときは従来の動作")
	toggle.button_pressed = true
	radius.value = 1.25
	power.value = 60.0
	(dialog.find_child("SkillReach", true, false) as SpinBox).value = 8.0
	(dialog.find_child("SkillShotSpeed", true, false) as SpinBox).value = 30.0
	(dialog.find_child("SkillShotDistance", true, false) as SpinBox).value = 10.0
	var hit := dialog.find_child("ProjectileHitParticles", true, false) as OptionButton
	_check(_choose(hit, unique_name), "直撃の粒子を選ぶ")
	var seek := dialog.find_child("SkillPreviewTime", true, false) as Slider
	seek.value = seek.max_value
	await _capture(dialog, "制作")
	toggle.button_pressed = false
	_check(not skill.has("impact_splash") and not power.editable, "切ると追加効果を解除できる")
	toggle.button_pressed = true
	_check(Skill.valid(skill) and skill.impact_splash == {"radius": 1.25, "power": 60.0},
		"有効に戻すと編集した半径と威力を使う")
	var invalid := skill.duplicate(true)
	invalid.impact_splash.power = 201.0
	var wrong := Skill.piercing_shot("別の技")
	wrong.impact_splash = skill.impact_splash
	_check(not Skill.valid(invalid) and not Skill.valid(wrong)
		and not Skill.apply(Skill.apply({}, skill), Skill.spear("近接技")).has("impact_splash"),
		"範囲外の値・別の技に適用された設定を拒否し、技を上書きすると解除する")
	_check(_press(dialog, "選んだ人材に割り当てる") and editor.doc.data.persons[0].battle_skill == key,
		"追加効果付きの弾を人材へ割り当てる")
	editor.doc.data.bases[1].maps = {"default": map_path}
	editor.doc.data.bases[1].battle_gimmicks = []
	_check(editor.doc.save(path) == OK, "作品を保存する")
	editor.queue_free()
	await process_frame
	return key


func _battle(data: Dictionary, id: String) -> void:
	var core = Strategy.make_core(data)
	for faction: Dictionary in core.scenario.factions:
		faction.player = faction.id == "blue"
	core.new_game(41902)
	var attack: Dictionary = core.make_attack(["pilot", "escort"], "workshop_city")
	var stage := Battle.build_stage(core, attack, "attack")
	var skill: Dictionary = data.battle_skills[id]
	if not _check(stage.squads[0].leader_skill == skill and Skill.valid(skill)
			and skill.impact_splash == {"radius": 1.25, "power": 60.0},
			"保存した数値と技を人材から通常の出撃へ渡す"):
		return
	var stock: Dictionary = Loader.load_json("res://data/units.json").soldier
	var stationary := stock.duplicate(true)
	stationary.speed = 0.0
	stationary.cooldown = 2.0
	var dummy := stationary.duplicate(true)
	dummy.ranged = true
	dummy.range = 0.0
	dummy.atk = 0.0
	stage.unit_defs = {"splash_source": stationary, "splash_dummy": dummy}
	stage.squads = [_squad(0, Vector2(5.5, 8.5), skill),
		_squad(1, AIM), _squad(1, AIM + Vector2(0, 1.5)),
		_squad(0, AIM + Vector2(0, -1.5)), _squad(1, AIM + Vector2(0, 3.0))]
	stage._seed = 293
	stage.extra_gimmicks = []
	stage.weather = "clear"
	var bridge := root.get_node("Bridge")
	bridge.battle_request = {"stage": stage}
	var game: Node = load("res://scenes/main.tscn").instantiate()
	game.paused = true
	root.add_child(game)
	bridge.battle_request.clear()
	var sim = game.sim
	sim.set_auto(0, false)
	sim.set_auto(1, false)
	var side = game.view._area_burst_layer
	var layer = game.view._projectile_particles
	_check(sim.homing_splash_enabled and side != null and layer != null,
		"通常戦闘で着弾の円と直撃の粒子を表示できる")
	var source: int = sim.squad_leader[0]
	var target: int = sim.squad_leader[1]
	var nearby: int = sim.squad_leader[2]
	var ally: int = sim.squad_leader[3]
	var far: int = sim.squad_leader[4]
	var launch := false
	var landed := false
	for step in 150:
		sim.step()
		game.view.on_step()
		var impacts: PackedFloat32Array = sim.native.get_area_impacts()
		if not launch and not sim.native.get_homing_shots().is_empty():
			launch = true
			_check(impacts.is_empty() and sim.hp[nearby] == sim.max_hp[nearby],
				"発射時点では周囲へのダメージも円も出ない")
		if impacts.is_empty():
			continue
		landed = true
		var hit_targets: Array[Vector2i] = []
		var raw: PackedFloat32Array = sim.native.get_events()
		for row in range(0, raw.size(), 5):
			if int(raw[row]) == 0 and int(raw[row + 1]) == source:
				hit_targets.append(Vector2i(int(raw[row + 2]), int(raw[row + 3]) & SPLASH_FLAG))
		_check(impacts.size() == 4 and Vector2(impacts[0], impacts[1]).is_equal_approx(AIM)
			and is_equal_approx(impacts[2], 1.25) and hit_targets == [Vector2i(target, 0), Vector2i(nearby, SPLASH_FLAG)],
			"実着弾の刻みに、中心と半径が一致した円で周囲の敵に一度だけ当たる")
		_check(sim.hp[target] < sim.max_hp[target] and sim.hp[nearby] < sim.max_hp[nearby]
			and sim.hp[ally] == sim.max_hp[ally] and sim.hp[far] == sim.max_hp[far],
			"通常戦闘で直撃と範囲内の敵のみが傷つく")
		if side != null and layer != null:
			var plays: Array = layer.plays.filter(func(play: Dictionary) -> bool: return play.tick == sim.tick)
			_check(side._flashes.size() == 1 and plays.size() == 1 and int(plays[0].target) == target,
				"通常戦闘の円は一つ、着弾粒子は直撃の相手に一度だけ")
		await _capture(root, "着弾")
		break
	_check(launch and landed, "発射、飛行、命中を実際に通る")
	game.queue_free()
	await process_frame
	await process_frame


func _squad(team: int, point: Vector2, skill := {}) -> Dictionary:
	var result := {"team": team, "leader": "splash_dummy" if skill.is_empty() else "splash_source",
		"x": point.x, "y": point.y, "troops": [], "facing": [1 if team == 0 else -1, 0], "hold": true}
	if not skill.is_empty():
		result.leader_skill = skill
	return result


func _press(parent: Node, label: String) -> bool:
	for widget: Button in parent.find_children("*", "Button", true, false):
		if widget.text == label and not widget.disabled:
			widget.pressed.emit()
			return true
	return preload("res://tests/strategy_menu_test_input.gd").press_item(parent, label)


func _choose(options: OptionButton, label: String) -> bool:
	if options != null:
		for index in options.item_count:
			if options.get_item_text(index) == label and not options.is_item_disabled(index):
				options.select(index)
				options.item_selected.emit(index)
				return true
	return false


func _capture(window: Window, label: String) -> void:
	var directory := OS.get_environment("VAHREN_SPLASH_CAPTURE")
	if directory.is_empty() or DisplayServer.get_name() == "headless":
		return
	await process_frame
	await RenderingServer.frame_post_draw
	_check(window.get_texture().get_image().save_png(directory.path_join("追加効果-%s.png" % label)) == OK,
		"画面を記録 " + label)


func _check(ok: bool, label: String) -> bool:
	if ok:
		passed += 1
	else:
		failed += 1
		print("NG: " + label)
	return ok


func _finish() -> void:
	print("追尾弾の追加効果の制作　成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed != 0))
