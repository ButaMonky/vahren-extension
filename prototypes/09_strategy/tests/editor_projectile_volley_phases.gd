# 溜め・連射・硬直の移動を技エディターで指定し、下見と通常戦闘で確かめる。
extends "res://tests/editor_projectile_volley.gd"

const MapData := preload("res://scripts/battle_map.gd")
const TerrainPreview := preload("res://scripts/strategy/projectile_volley_preview.gd")
const DESTINATION := Vector2(20.5, 23.5)
const TARGET := Vector2(23.5, 22.5)
const TERRAIN_CASES := ["flat", "slope", "blocked"]


func _run() -> void:
	root.size = Vector2i(1920, 1080)
	var editor := Editor.new()
	editor.initial_data = Loader.load_json("res://data/strategy/city_workshop.json")
	root.add_child(editor)
	await process_frame
	var skill := await _author(editor)
	editor.queue_free()
	await process_frame
	if not skill.is_empty():
		for terrain: String in TERRAIN_CASES:
			await _check_battle(skill, terrain)
	_finish()


# 技の保存と同じ入口から、0%を明示した硬直と溜めの上書きを開き直す。
func _author(editor: Node) -> Dictionary:
	if not _check(_press(editor, "技を作る…"), "技エディターを開く"):
		return {}
	var dialog := editor.get_child(-1) as AcceptDialog
	if not _check(dialog != null and _press(dialog, "貫通弾を追加"), "貫通弾を作る"):
		return {}
	_toggle(dialog).button_pressed = true
	_number(dialog, "MovePercent").value = 100
	_number(dialog, "Windup").value = 0.4
	_number(dialog, "ShotCount").value = 3
	_number(dialog, "ShotInterval").value = 0.4
	_number(dialog, "Recovery").value = 0.6
	_number(dialog, "LaunchStep").value = 1.0
	var reach := dialog.find_child("SkillReach", true, false) as SpinBox
	reach.value = 5.0
	var split := dialog.find_child("SkillVolleySplitMove", true, false) as CheckButton
	if not _check(split != null and not split.button_pressed, "個別設定は旧設定では折りたたまれている"):
		return {}
	split.button_pressed = true
	var windup := _number(dialog, "WindupMovePercent")
	var recovery := _number(dialog, "RecoveryMovePercent")
	if not _check(windup != null and recovery != null and windup.value == 100 and recovery.value == 100,
			"個別設定を開くと基本の移動率が入る"):
		return {}
	windup.value = 50.0
	recovery.value = 0.0
	var preview := dialog.find_child("SkillPreview", true, false) as Control
	var seek := dialog.find_child("SkillPreviewTime", true, false) as HSlider
	var terrain := dialog.find_child("SkillVolleyPreviewTerrain", true, false) as OptionButton
	if not _check(preview != null and seek != null and terrain != null and terrain.is_visible_in_tree(),
			"移動の下見に地面を選べる"):
		return {}
	var poses := {}
	for index in TERRAIN_CASES.size():
		terrain.select(index)
		terrain.item_selected.emit(index)
		seek.value = 0.0
		var start: Dictionary = preview.call("volley_flight_frame")
		seek.value = 1.45
		var selected: Dictionary = preview.call("volley_flight_frame")
		if not _check(start.has("caster") and selected.has("caster") and not selected.shots.is_empty(),
				"各地面で使用者と飛んでいる弾を表示する " + TERRAIN_CASES[index]):
			return {}
		poses[TERRAIN_CASES[index]] = selected.caster
		seek.value = 0.03
		seek.value = 1.45
		_check(preview.call("volley_flight_frame") == selected, "巻き戻し後も同じ下見 " + TERRAIN_CASES[index])
	_check(poses.flat.x >= 19.0 and poses.slope.x >= 19.0 and poses.blocked.x < 19.0,
		"下見では平地・斜面を越え、通れない段差の手前で止まる %s" % [poses])
	var target_case := dialog.find_child("SkillVolleyPreviewTarget", true, false) as OptionButton
	var target_tick := dialog.find_child("SkillVolleyPreviewTargetTick", true, false) as SpinBox
	terrain.select(0)
	terrain.item_selected.emit(0)
	target_case.select(2)
	target_case.item_selected.emit(2)
	target_tick.value = 24
	seek.value = 0.81
	var interrupted: Dictionary = preview.call("volley_flight_frame")
	seek.value = 0.91
	var recovering: Dictionary = preview.call("volley_flight_frame")
	_check(not interrupted.alive and interrupted.shots.size() == 1 and recovering.shots.size() == 1
		and recovering.shots[0].distance_to(interrupted.shots[0]) > 0.1 and interrupted.caster == recovering.caster,
		"対象が倒れたコマで次弾を止め、初弾は飛び続け、硬直率0で停止する")
	target_case.select(0)
	target_case.item_selected.emit(0)
	terrain.select(2)
	terrain.item_selected.emit(2)
	seek.value = 1.45
	var capture := OS.get_environment("VAHREN_VOLLEY_PHASE_CAPTURE")
	if not capture.is_empty() and DisplayServer.get_name() != "headless":
		await process_frame
		var scroll := recovery.get_parent()
		while scroll != null and not scroll is ScrollContainer:
			scroll = scroll.get_parent()
		if scroll is ScrollContainer:
			scroll.ensure_control_visible(recovery)
		await RenderingServer.frame_post_draw
		_check(dialog.get_texture().get_image().save_png(capture) == OK, "地面と各段階の移動率を撮影する")
	var id: String = dialog._active
	var path := "user://cast-movement-%d.json" % OS.get_process_id()
	var reopened := Editor.Document.new()
	var saved: bool = editor.doc.save(path) == OK and reopened.open(path) == OK
	DirAccess.remove_absolute(path)
	if not _check(saved, "作品を保存して開き直す"):
		return {}
	var skill: Dictionary = reopened.data.battle_skills[id]
	var data: Dictionary = skill.projectile_volley
	_check(data.move_percent == 100.0 and data.windup_move_percent == 50.0
		and data.recovery_move_percent == 0.0 and data.launch_step == 1.0 and not data.has("movement_terrain"),
		"個別の移動率と踏み込みだけを作品に保存する")
	split.button_pressed = false
	var reverted: Dictionary = editor.doc.data.battle_skills[id].projectile_volley
	_check(reverted.move_percent == 100.0 and not reverted.has("windup_move_percent")
		and not reverted.has("recovery_move_percent"), "個別設定を外すと従来の移動率に戻る")
	return skill


# 下見と同じ座標に射手と標的を置き、通常戦闘の地面への移動命令で試す。
func _check_battle(skill: Dictionary, terrain: String) -> void:
	var folder := "user://cast-movement-map-%d.json" % OS.get_process_id()
	var field := MapData.blank_dict(48, 48)
	var rise := {"flat": 0, "slope": 2, "blocked": 24}
	for y in 48:
		field.height[y] = "04".repeat(19) + ("%02x" % (4 + int(rise[terrain]))).repeat(29)
	if not _check(Editor.Document._write_document(ProjectSettings.globalize_path(folder), field) == OK, "試戦の地面を保存する " + terrain):
		return
	var archer: Dictionary = Loader.load_json("res://data/units.json").archer.duplicate(true)
	archer.merge({"hp": 1000, "radius": 0.25, "speed": 3.0, "cooldown": 15.0}, true)
	var dummy := archer.duplicate(true)
	dummy.merge({"atk": 0, "speed": 0.0, "range": 0.0}, true)
	var stage := {"name": "段階ごとの移動の試験", "id": "cast_movement", "map": folder, "_seed": 9017,
		"_attack_team": 0, "unit_defs": {"phase_archer": archer, "phase_dummy": dummy}, "squads": [
			{"team": 0, "leader": "phase_archer", "leader_name": "射手", "x": 18.5, "y": 22.5,
				"facing": [1, 0], "troops": [], "leader_skill": skill, "hold": true},
			{"team": 1, "leader": "phase_dummy", "leader_name": "標的", "x": TARGET.x, "y": TARGET.y,
				"facing": [-1, 0], "troops": [], "hold": true}]}
	var bridge := root.get_node("Bridge")
	bridge.battle_request = {"stage": stage}
	var game: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	game.set_process(false)
	var sim = game.get("sim")
	if _check(sim != null, "通常戦闘を開く " + terrain):
		sim.set_auto(0, false)
		sim.set_auto(1, false)
		for step in 500:
			sim.step()
			if not sim.native.get_projectile_volleys().is_empty():
				break
		var cast: PackedInt32Array = sim.native.get_projectile_volleys()
		if _check(cast.size() == 6 and cast[4] == 3, "通常戦闘で溜めを始める " + terrain):
			_compare_motion(game, skill, terrain)
	for player: AudioStreamPlayer in game.find_children("*", "AudioStreamPlayer", true, false):
		player.stop()
		player.stream = null
	game.queue_free()
	await process_frame
	bridge.battle_request.clear()
	DirAccess.remove_absolute(folder)


# 移動・踏み込み・硬直のコマを実戦と下見で比較し、高さの境目を越えたかも見る。
func _compare_motion(game: Node, skill: Dictionary, terrain: String) -> void:
	var sim = game.sim
	var start: Vector2 = sim.pos[0]
	game.view.selected = {0: true}
	var screen: Vector2 = game.view.world(DESTINATION.x, DESTINATION.y, game.view.renderer.ground_at(DESTINATION.x, DESTINATION.y))
	if terrain == "blocked":
		# 崖越しの画面座標の逆算は別件。地図の座標を同じ移動命令に渡して経路を照合する。
		print("崖上の移動先 %s、斜め画面の逆算 %s" % [DESTINATION, game.view.screen_to_map(screen)])
		sim.order_move(0, DESTINATION)
	else:
		game._command(screen)
	var preview := TerrainPreview.new(skill, -1, false, 3, {}, false, false, terrain)
	var spent := 0
	var poses := {}
	for frame in 45:
		if frame > 0:
			sim.step()
		var snapshot := preview.sample(frame)
		if frame in [4, 12, 18, 37, 44]:
			var native_position: Vector2 = sim.pos[0]
			if snapshot.caster.distance_to(native_position) > 0.001:
				spent += 1
			poses[frame] = native_position
	_check(spent == 0, "通常戦闘と下見で使用者の位置が一致する %s %s" % [terrain, poses])
	_check((poses[44].x < 19.0 if terrain == "blocked" else poses[44].x >= 19.0)
		and poses[37] == poses[44] and not sim.native.get_piercing_shots().is_empty(),
		"経路が通るかを守り、弾は飛び、硬直の間は停止する " + terrain)
	_check(start.is_equal_approx(TerrainPreview.CASTER), "下見と同じ始点から出撃する")
