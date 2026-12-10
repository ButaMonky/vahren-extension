# 制作画面から一斉射を設定し、開き直した技で通常戦闘へ出る。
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
	if not _check(_press(dialog, "貫通弾を追加"), "一斉射を設定する貫通弾を作る"):
		_finish()
		return
	_toggle(dialog).button_pressed = true
	_number(dialog, "Windup").value = 0.2
	_number(dialog, "ShotCount").value = 4
	_number(dialog, "FanDegrees").value = 60
	var interval := _number(dialog, "ShotInterval")
	var field := interval.get_line_edit()
	field.grab_focus()
	field.text = "0"
	field.text_submitted.emit("0")
	field.release_focus()
	await process_frame
	_check(is_zero_approx(interval.value), "発射間隔に0秒を直接入力できる")
	var seek := dialog.find_child("SkillPreviewTime", true, false) as HSlider
	var preview := dialog.find_child("SkillPreview", true, false) as Control
	seek.value = 0.1
	_check(preview.call("volley_flight_frame").shots.is_empty(), "溜めの間は全弾を待つ")
	seek.value = 0.2
	var first: Dictionary = preview.call("volley_flight_frame")
	_check(first.shots.size() == 4 and preview.call("volley_state").fired == 4, "下見の同じコマに4発が発射される")
	seek.value = 0.36
	var spread: Dictionary = preview.call("volley_flight_frame")
	_check(spread.shots.size() == 4 and spread.shots[0].y < spread.shots[3].y, "発射後は設定した扇形に飛ぶ")
	seek.value = 0.2
	_check(preview.call("volley_flight_frame") == first, "下見を戻すと同じ発射コマを表示する")
	var capture := OS.get_environment("VAHREN_SIMULTANEOUS_CAPTURE")
	if not capture.is_empty() and DisplayServer.get_name() != "headless":
		seek.value = 0.36
		await process_frame
		await RenderingServer.frame_post_draw
		_check(dialog.get_texture().get_image().save_png(capture) == OK, "一斉射の目盛りと軌道を撮影")
	var id: String = dialog._active
	var path := "user://simultaneous-%d.json" % OS.get_process_id()
	var reopened := Editor.Document.new()
	var saved := editor.doc.save(path) == OK and reopened.open(path) == OK
	DirAccess.remove_absolute(path)
	if _check(saved and is_zero_approx(float(reopened.data.battle_skills[id].projectile_volley.shot_interval)),
			"作品を開き直して0秒の設定を保つ"):
		dialog.queue_free()
		editor.queue_free()
		await process_frame
		await _battle_burst(reopened.data.battle_skills[id])
	_finish()


func _battle_burst(skill: Dictionary) -> void:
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
	var first_shots: PackedFloat32Array
	for step in 90:
		sim.step()
		first_shots = sim.native.get_piercing_shots()
		if not first_shots.is_empty():
			break
	_check(first_shots.size() == 16, "通常戦闘で発射を始めた刻みに4発が揃う（実際 %d発）" % (first_shots.size() / 4))
	game.set_process(false)
	for player: AudioStreamPlayer in game.find_children("*", "AudioStreamPlayer", true, false):
		player.stop()
		player.stream = null
	await create_timer(0.2).timeout
	game.queue_free()
	await process_frame
