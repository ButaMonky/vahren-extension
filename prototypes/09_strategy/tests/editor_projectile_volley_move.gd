# 技エディターで発技中の移動を設定し、通常戦闘の移動命令で歩き射ちする。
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
	if not _check(_press(dialog, "貫通弾を追加"), "貫通弾を作る"):
		_finish()
		return
	_toggle(dialog).button_pressed = true
	var field := _number(dialog, "MovePercent")
	if not _check(field != null and field.value == 0.0 and field.max_value == 100.0, "初期の停止と移動速度の上限を確認"):
		_finish()
		return
	field.value = 50.0
	_number(dialog, "Windup").value = 0.4
	_number(dialog, "ShotInterval").value = 0.4
	_number(dialog, "Recovery").value = 0.6
	var seek := dialog.find_child("SkillPreviewTime", true, false) as HSlider
	var preview := dialog.find_child("SkillPreview", true, false) as Control
	seek.value = 0.0
	var start: Dictionary = preview.call("volley_flight_frame")
	seek.value = 0.85
	var moving: Dictionary = preview.call("volley_flight_frame")
	_check(moving.caster.distance_to(start.caster) > 0.3 and not moving.shots.is_empty(),
		"溜めから再生位置を移すと使用者が進み、弾が表示される")
	seek.value = 0.15
	seek.value = 0.85
	_check(preview.call("volley_flight_frame") == moving, "巻き戻しから同じ位置と弾道を読み戻せる")
	var capture := OS.get_environment("VAHREN_VOLLEY_MOVE_CAPTURE")
	if not capture.is_empty() and DisplayServer.get_name() != "headless":
		await process_frame
		await RenderingServer.frame_post_draw
		_check(dialog.get_texture().get_image().save_png(capture) == OK, "移動率と下見を撮影")
	var id: String = dialog._active
	var path := "user://volley-move-%d.json" % OS.get_process_id()
	var reopened := Editor.Document.new()
	var saved := editor.doc.save(path) == OK and reopened.open(path) == OK
	DirAccess.remove_absolute(path)
	if _check(saved and is_equal_approx(float(reopened.data.battle_skills[id].projectile_volley.move_percent), 50.0),
			"作品の保存・再読込後にも移動率50%を保つ"):
		dialog.queue_free()
		editor.queue_free()
		await process_frame
		await _moving_battle(reopened.data.battle_skills[id])
	_finish()


func _moving_battle(skill: Dictionary) -> void:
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
	if not _check(change_scene_to_file("res://scenes/main.tscn") == OK, "通常の戦闘画面へ出撃"):
		bridge.battle_request.clear()
		return
	await scene_changed
	bridge.battle_request.clear()
	var game := current_scene
	game.paused = true
	var sim = game.sim
	sim.set_auto(0, false)
	sim.set_auto(1, false)
	for step: int in 60:
		sim.step()
		if not sim.native.get_projectile_volleys().is_empty():
			break
	var began: PackedInt32Array = sim.native.get_projectile_volleys()
	if _check(began.size() == 6 and began[4] == 3, "戦闘画面で溜めを開始"):
		var caster := began[0]
		var begin_at: Vector2 = sim.pos[caster]
		var destination := begin_at + Vector2(2, 0)
		game.view.selected = {0: true}
		game._command(game.view.world(destination.x, destination.y, game.view.renderer.ground_at(destination.x, destination.y)))
		var moved := false
		var fired_while_moving := false
		for step: int in 42:
			sim.step()
			game.view.on_step()
			moved = moved or sim.pos[caster].distance_to(begin_at) > 0.05
			if moved and not sim.native.get_piercing_shots().is_empty():
				fired_while_moving = true
		_check(fired_while_moving, "戦闘画面の地面への移動命令で歩きながら発射する")
	game.set_process(false)
	for player: AudioStreamPlayer in game.find_children("*", "AudioStreamPlayer", true, false):
		player.stop()
		player.stream = null
	await create_timer(0.2).timeout
	game.queue_free()
	await process_frame
