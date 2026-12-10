# 技の制作画面で反動を入力し、保存した技を通常戦闘で確認する。
extends "res://tests/editor_projectile_volley.gd"


func _run() -> void:
	root.size = Vector2i(1920, 1080)
	var editor := Editor.new()
	editor.initial_data = Loader.load_json("res://data/strategy/city_workshop.json")
	root.add_child(editor)
	if not _check(_press(editor, "技を作る…"), "技エディターを開く"):
		_finish()
		return
	var dialog := editor.get_child(editor.get_child_count() - 1) as AcceptDialog
	if not _check(_press(dialog, "貫通弾を追加"), "反動を設定する貫通弾を作る"):
		_finish()
		return
	_toggle(dialog).button_pressed = true
	var field := _number(dialog, "LaunchStep")
	if not _check(field != null and field.value == 0.0 and field.min_value == -3.0 and field.max_value == 3.0,
			"0マスから前後に3マスまで設定できる"):
		_finish()
		return
	field.value = -1.5
	_number(dialog, "Windup").value = 0.2
	_number(dialog, "ShotInterval").value = 0.4
	var timeline := dialog.find_child("SkillPreviewTime", true, false) as HSlider
	var preview := dialog.find_child("SkillPreview", true, false) as Control
	timeline.value = 0.1
	var before: Dictionary = preview.call("volley_flight_frame")
	timeline.value = 0.2
	var first: Dictionary = preview.call("volley_flight_frame")
	_check(first.caster.is_equal_approx(Vector2(before.caster) - Vector2(1.5, 0)) and first.shots.size() == 1 \
		and first.shots[0].is_equal_approx(before.caster), "下見の初弾は発射点にあり、使用者だけが後退する")
	timeline.value = 0.1
	timeline.value = 0.2
	_check(preview.call("volley_flight_frame") == first, "巻き戻しても同じ反動を読み戻せる")
	var capture := OS.get_environment("VAHREN_LAUNCH_STEP_CAPTURE")
	if not capture.is_empty() and DisplayServer.get_name() != "headless":
		timeline.value = 0.3
		await process_frame
		await RenderingServer.frame_post_draw
		_check(dialog.get_texture().get_image().save_png(capture) == OK, "初弾の位置と反動を撮影")
	var id: String = dialog._active
	var path := "user://launch-step-%d.json" % OS.get_process_id()
	var reopened := Editor.Document.new()
	var saved := editor.doc.save(path) == OK and reopened.open(path) == OK
	DirAccess.remove_absolute(path)
	if _check(saved and is_equal_approx(float(reopened.data.battle_skills[id].projectile_volley.launch_step), -1.5),
			"作品を開き直して反動の距離を保つ"):
		dialog.queue_free()
		editor.queue_free()
		await process_frame
		await _check_battle_step(reopened.data.battle_skills[id])
	_finish()


func _check_battle_step(skill: Dictionary) -> void:
	var stage: Dictionary = Loader.load_json("res://data/stage_motion.json")
	stage._seed = 9017
	var archer: Dictionary = Loader.load_json("res://data/units.json").archer.duplicate(true)
	archer.cooldown = 1.0
	stage.unit_defs = {FIXTURE_TYPE: archer}
	stage.squads[0].leader = FIXTURE_TYPE
	stage.squads[0].leader_skill = skill
	stage.squads[0].hold = true
	stage.squads[1].hold = true
	var bridge := root.get_node("Bridge")
	bridge.battle_request = {"stage": stage}
	if not _check(change_scene_to_file("res://scenes/main.tscn") == OK, "通常の戦闘画面に出撃"):
		bridge.battle_request.clear()
		return
	await scene_changed
	bridge.battle_request.clear()
	var game := current_scene
	game.paused = true
	var sim = game.sim
	sim.set_auto(0, false)
	sim.set_auto(1, false)
	var began: PackedInt32Array
	for step: int in 60:
		sim.step()
		began = sim.native.get_projectile_volleys()
		if not began.is_empty():
			break
	if _check(began.size() == 6 and began[4] == 3, "戦闘画面で溜めを開始"):
		var caster := began[0]
		var original: Vector2 = sim.pos[caster]
		for step: int in 9:
			sim.step()
			game.view.on_step()
			if not sim.native.get_piercing_shots().is_empty():
				break
		var projectile: PackedFloat32Array = sim.native.get_piercing_shots()
		_check(projectile.size() == 4 and Vector2(projectile[0], projectile[1]).is_equal_approx(original) \
			and absf(sim.pos[caster].distance_to(original) - 1.5) < 0.01, "通常戦闘の初弾が出た刻みに1.5マス後退する")
	game.set_process(false)
	for player: AudioStreamPlayer in game.find_children("*", "AudioStreamPlayer", true, false):
		player.stop()
		player.stream = null
	await create_timer(0.2).timeout
	game.queue_free()
	await process_frame
