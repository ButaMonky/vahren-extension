# 技の編集・下見・保存と、保存した技の通常戦闘を画面付きで確かめる。
extends SceneTree

const Editor := preload("res://scripts/strategy/strategy_map_editor.gd")
const Loader := preload("res://scripts/data_loader.gd")
const Skill := preload("res://scripts/combat_skill.gd")
const Strategy := preload("res://scripts/strategy/strategy_data.gd")
const Battle := preload("res://scripts/strategy/strategy_battle.gd")
const Map := preload("res://scripts/battle_map.gd")
const ORIGIN := Vector2(7.5, 7.5)
const TARGET := Vector2(10.25, 7.5)

var passed := 0
var failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if not ClassDB.class_has_method("BattleNative", "supports_lunge_strike"):
		print("踏み込みの制作　成功 0、失敗 1")
		quit(1)
		return
	root.size = Vector2i(1920, 1080)
	var folder := OS.get_temp_dir().path_join("vahren-lunge-%d" % OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(folder)
	var floor_path := folder.path_join("floor.json")
	var terrain := Map.blank_dict(24, 18)
	terrain.terrain_palette.g = "dirt"
	var file := FileAccess.open(floor_path, FileAccess.WRITE)
	file.store_string(Map.dict_to_text(terrain))
	file.close()
	var skill_id := await _author(folder.path_join("draft.json"), floor_path)
	var saved := Editor.Document.new()
	if not skill_id.is_empty() and _check(saved.open(folder.path_join("draft.json")) == OK,
			"保存した作品を別の文書として開き直す"):
		await _fight(saved.data, skill_id)
	print("踏み込みの制作　成功 %d、失敗 %d" % [passed, failed])
	quit(0 if failed == 0 else 1)


func _author(path: String, floor_path: String) -> String:
	var editor := Editor.new()
	editor.initial_data = Loader.load_json("res://data/strategy/city_workshop.json")
	root.add_child(editor)
	await process_frame
	if not _check(_press(editor, "技を作る…"), "戦略画面から技を作る画面を開く"):
		editor.queue_free()
		return ""
	await process_frame
	var dialog := editor.get_child(editor.get_child_count() - 1) as Window
	if not _check(_press(dialog, "槍突きを追加"), "近接の固定点技を追加"):
		editor.queue_free()
		return ""
	var id: String = dialog._active
	var skill: Dictionary = editor.doc.data.battle_skills[id]
	var toggle := dialog.find_child("SkillLunge", true, false) as CheckButton
	var distance := dialog.find_child("SkillLungeDistance", true, false) as SpinBox
	var start := dialog.find_child("SkillLungeStart", true, false) as SpinBox
	var finish := dialog.find_child("SkillLungeEnd", true, false) as SpinBox
	var hit := dialog.find_child("SkillHitStart", true, false) as SpinBox
	var seek := dialog.find_child("SkillPreviewTime", true, false) as HSlider
	var preview: Control = dialog.find_child("SkillPreview", true, false)
	if not _check(toggle != null and distance != null and start != null and finish != null
			and hit != null and seek != null and preview != null, "踏み込みの距離・開始・終了を編集できる"):
		editor.queue_free()
		return ""
	_check(not toggle.button_pressed and not distance.editable and not skill.has("lunge"),
		"既定は踏み込みなし")
	var reach := dialog.find_child("SkillReach", true, false) as SpinBox
	reach.value = 1.0
	hit.value = 0.3
	toggle.button_pressed = true
	distance.value = 1.5
	finish.value = 0.3
	start.value = 0.1
	finish.value = 0.8
	_check(is_equal_approx(finish.value, 0.3) and Skill.valid(skill), "終了を命中開始より後にできない")
	hit.value = 0.2
	_check(is_equal_approx(hit.value, 0.3), "開始と終了を保持したまま命中時刻の逆転を防ぐ")
	seek.value = 0.2
	_check(is_equal_approx(preview.lunge_traveled(), 0.75) and not preview.active,
		"命中前の下見で距離の半分を進む")
	seek.value = 0.3
	_check(is_equal_approx(preview.lunge_traveled(), 1.5) and preview.active,
		"到達と命中開始を同じコマで表示")
	seek.value = 0.1
	_check(is_zero_approx(preview.lunge_traveled()) and not preview.active, "逆向きに動かすと構えへ戻る")
	seek.value = 0.2
	await _capture(dialog, "編集")
	_check(_press(dialog, "選んだ人材に割り当てる") and editor.doc.data.persons[0].battle_skill == id,
		"作成した技を人材に割り当てる")
	var invalid := skill.duplicate(true)
	invalid.lunge.end = 0.31
	var wrong_kind := Skill.homing_shot("対象外")
	wrong_kind.lunge = skill.lunge
	_check(not Skill.valid(invalid) and not Skill.valid(wrong_kind),
		"命中後まで続く設定と遠隔技への設定は保存検査で拒否")
	editor.doc.data.bases[1].maps = {"default": floor_path}
	editor.doc.data.bases[1].battle_gimmicks = []
	editor._save(path)
	editor.queue_free()
	await process_frame
	return id


func _fight(data: Dictionary, id: String) -> void:
	var core = Strategy.make_core(data)
	for faction: Dictionary in core.scenario.factions:
		faction.player = faction.id == "blue"
	core.new_game(41902)
	var attack: Dictionary = core.make_attack(["pilot", "escort"], "workshop_city")
	var stage := Battle.build_stage(core, attack, "attack")
	var skill: Dictionary = data.battle_skills[id]
	if not _check(Skill.valid(skill) and stage.squads[0].leader_skill == skill
			and is_equal_approx(float(skill.lunge.distance), 1.5),
			"通常の戦闘準備が開き直した技を人材から取得"):
		return
	var fixture_units := {}
	var stock: Dictionary = Loader.load_json("res://data/units.json").soldier
	var motionless := stock.duplicate(true)
	motionless.speed = 0.0
	motionless.cooldown = 0.0
	fixture_units["lunge_source"] = motionless
	var victim := motionless.duplicate(true)
	victim.atk = 0.0
	victim.ranged = true
	victim.range = 0.0
	fixture_units["lunge_victim"] = victim
	stage.unit_defs = fixture_units
	stage.squads = [_squad(0, "lunge_source", ORIGIN, skill),
		_squad(1, "lunge_victim", TARGET, {})]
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
	sim.want_events = true
	sim.set_auto(0, false)
	sim.set_auto(1, false)
	var source: int = sim.squad_leader[0]
	var target: int = sim.squad_leader[1]
	var start_tick := -1
	var hit_tick := -1
	var half := false
	var arrived := false
	var fixed_point := true
	for frame in 21:
		sim.step()
		game.view.on_step()
		var shown: PackedFloat32Array = sim.native.get_fixed_strikes()
		if shown.size() >= 4 and int(shown[0]) == source:
			if start_tick < 0:
				start_tick = sim.tick
			fixed_point = fixed_point and Vector2(shown[1], shown[2]).is_equal_approx(TARGET)
		if start_tick >= 0 and sim.tick - start_tick == 6:
			half = sim.pos[source].is_equal_approx(ORIGIN + Vector2(0.75, 0))
			await _capture(root, "戦闘")
		if start_tick >= 0 and sim.tick - start_tick == 9:
			arrived = sim.pos[source].is_equal_approx(ORIGIN + Vector2(1.5, 0))
		for event: Dictionary in sim.events:
			if event.type == "hit" and event.from == source and event.to == target:
				hit_tick = sim.tick
	_check(start_tick >= 0 and fixed_point and half, "通常戦闘の使用者が同じコマ・同じ距離まで進む")
	if not _check(arrived and hit_tick == start_tick + 9 and sim.hp[target] < sim.max_hp[target],
			"実際の位置が到達し、下見と同じコマで相手に命中"):
		print("開始=%d 命中=%d 到達=%s 位置=%s 敵位置=%s 半径=%s 射程=%s HP=%s/%s" % [start_tick,
			hit_tick, arrived, sim.pos[source], sim.pos[target], sim.radius, sim.types[sim.utype[source]].range,
			sim.hp[target], sim.max_hp[target]])
	game.queue_free()
	await process_frame
	await process_frame


func _squad(team: int, leader: String, point: Vector2, skill: Dictionary) -> Dictionary:
	var result := {"team": team, "leader": leader, "x": point.x, "y": point.y,
		"troops": [], "facing": [1 if team == 0 else -1, 0], "hold": true}
	if not skill.is_empty():
		result.leader_skill = skill
	return result


func _capture(window: Window, suffix: String) -> void:
	var directory := OS.get_environment("VAHREN_LUNGE_CAPTURE")
	if directory.is_empty() or DisplayServer.get_name() == "headless":
		return
	await process_frame
	await RenderingServer.frame_post_draw
	var image := window.get_texture().get_image()
	if image != null:
		_check(image.save_png(directory.path_join("踏み込み-%s.png" % suffix)) == OK, suffix + "の画面を記録")


func _press(parent: Node, title: String) -> bool:
	for button: Button in parent.find_children("*", "Button", true, false):
		if button.text == title and not button.disabled:
			button.pressed.emit()
			return true
	return preload("res://tests/strategy_menu_test_input.gd").press_item(parent, title)


func _check(ok: bool, label: String) -> bool:
	if ok:
		passed += 1
	else:
		failed += 1
		print("NG: " + label)
	return ok
