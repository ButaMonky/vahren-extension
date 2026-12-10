# 貫通弾の再命中を制作画面から設定し、下見と保存を確認する。
extends "res://tests/check_piercing_skill_editor.gd"


func _run() -> void:
	root.mode = Window.MODE_WINDOWED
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
	var toggle := dialog.find_child("SkillPiercingRehit", true, false) as CheckButton
	var threshold := dialog.find_child("SkillRehitDistance", true, false) as SpinBox
	var id: String = dialog._active
	var skill: Dictionary = editor.doc.data.battle_skills[id]
	if not _check(toggle != null and threshold != null and not toggle.button_pressed and not threshold.editable
			and not skill.has("rehit_distance"), "従来の貫通弾では再命中が未設定"):
		_finish()
		return
	_check(threshold.min_value == 0.05 and threshold.max_value == 20.0, "再命中距離の上下限を表示する")
	toggle.button_pressed = true
	threshold.value = 0.25
	dialog.find_child("SkillReach", true, false).value = 6.0
	dialog.find_child("SkillShotSpeed", true, false).value = 3.0
	dialog.find_child("SkillShotDistance", true, false).value = 12.0
	dialog.find_child("SkillShotMaxHits", true, false).value = 2
	var preview := dialog.find_child("SkillPreview", true, false) as Control
	var seek := dialog.find_child("SkillPreviewTime", true, false) as HSlider
	if "--legacy-native" in OS.get_cmdline_user_args():
		var warning := false
		for label: Label in dialog.find_children("*", "Label", true, false):
			warning = warning or "この環境の戦闘機能では貫通弾の再命中を試せません" in label.text
		_check(warning and not ClassDB.class_has_method("BattleNative", "supports_piercing_rehit")
			and preview.get("piercing_hit_count") == 0, "旧ライブラリでは警告し、誤った下見を表示しない")
		_finish()
		return
	var hits: Array[int] = []
	var targets: PackedVector2Array = preview.call("piercing_targets")
	for frame: int in 121:
		preview.seek_requested.emit(float(frame) / 30.0)
		var sample: Dictionary = preview.call("piercing_sample", targets)
		if not sample.get("hits_now", PackedInt32Array()).is_empty():
			hits.append(frame)
	if _check(targets.size() == 1 and hits.size() == 2 and hits[1] > hits[0],
			"同じ静止標的に別々のコマで2回当たり、命中上限で止まる: " + str(hits)):
		preview.seek_requested.emit(float(hits[1]) / 30.0)
		var impact: Dictionary = preview.call("piercing_sample", targets)
		_check(impact.hits == PackedInt32Array([0, 0]) and impact.hits_now == PackedInt32Array([0])
			and not impact.flying, "同じ標的への接触を2回と数え、2回目には弾が消える")
		var capture := OS.get_environment("VAHREN_PIERCING_REHIT_CAPTURE")
		if not capture.is_empty() and DisplayServer.get_name() != "headless":
			await process_frame
			await RenderingServer.frame_post_draw
			_check(dialog.get_texture().get_image().save_png(capture) == OK, "2回目の判定と上限を撮影")
		preview.seek_requested.emit(float(hits[1] + 1) / 30.0)
		_check(preview.call("piercing_sample", targets).hits_now.is_empty(), "翌コマに命中を繰り返さない")
		preview.seek_requested.emit(float(hits[0]) / 30.0)
		_check(preview.get("piercing_hit_count") == 1, "1回目へ巻き戻すと命中数も戻る")
		threshold.value = 20.0
		seek.value = seek.max_value
		_check(preview.get("piercing_hit_count") == 1, "再命中の距離を変更すると実戦の下見を作り直す")
	threshold.value = 0.25

	# 最大飛距離では命中後も最後まで下見でき、終点で弾が消える。
	threshold.value = 20.0
	dialog.find_child("SkillShotSpeed", true, false).value = 0.1
	dialog.find_child("SkillShotDistance", true, false).value = 120.0
	targets = preview.call("piercing_targets")
	seek.value = 1199.9
	var long_flight: Dictionary = preview.call("piercing_sample", targets)
	seek.value = seek.max_value
	var end: Dictionary = preview.call("piercing_sample", targets)
	_check(long_flight.flying and long_flight.traveled > 119.9 and not end.flying
		and end.hits.size() == 1 and end.hits_now.is_empty(),
		"最低速度と最大距離でも一度命中し、終点まで飛んでから消える")
	dialog.find_child("SkillShotSpeed", true, false).value = 3.0
	dialog.find_child("SkillShotDistance", true, false).value = 12.0
	threshold.value = 0.25

	toggle.button_pressed = false
	_check(not skill.has("rehit_distance") and not threshold.editable and preview.call("piercing_targets").size() == 2,
		"オフにすると設定を取り除き、従来の下見に戻る")
	toggle.button_pressed = true
	_check(skill.get("rehit_distance") == 0.25 and _press(dialog, "選んだ人材に割り当てる"),
		"再び有効にしても距離を保ち、人材へ割り当てられる")
	var path := "user://piercing-rehit-%d.json" % OS.get_process_id()
	var restored := Editor.Document.new()
	var loaded := editor.doc.save(path) == OK and restored.open(path) == OK
	DirAccess.remove_absolute(path)
	var portable_data := {}
	var expected := skill.duplicate(true)
	expected.max_hits = float(skill.max_hits)
	if _check(loaded and restored.data.battle_skills[id] == expected, "再命中の距離と貫通弾の設定を保存して開き直す"):
		var portable := "user://piercing-rehit-out-%d" % OS.get_process_id()
		var moved := "user://piercing-rehit-received-%d" % OS.get_process_id()
		var received := Editor.Document.new()
		var reopened := restored.export_portable(portable) == OK and DirAccess.rename_absolute(portable, moved) == OK \
			and received.open(moved.path_join("シナリオ.json")) == OK
		if _check(reopened and received.data.battle_skills[id] == expected and received.data.persons[0].get("battle_skill") == id,
			"別の場所に持ち出しても技の設定と人材への割り当てを保つ"):
			portable_data = received.data
	dialog.queue_free()
	editor.queue_free()
	await process_frame
	if not portable_data.is_empty() and "--author-only" not in OS.get_cmdline_user_args():
		await _normal_rehit_battle(portable_data.persons[0], portable_data.battle_skills[id])
	_finish()



# 人材へ割り当てて持ち出した技を、通常戦闘で同じ標的に二度当てる。
func _normal_rehit_battle(person: Dictionary, skill: Dictionary) -> void:
	var stage: Dictionary = Loader.load_json("res://data/stage_motion.json")
	stage._seed = 9017
	stage._attack_team = 0
	var units: Dictionary = Loader.load_json("res://data/units.json")
	var caster: Dictionary = units.archer.duplicate(true)
	var target: Dictionary = units.soldier.duplicate(true)
	caster.cooldown = 2.5
	caster.speed = 0.0
	caster.atk = 10
	target.hp = 1000
	target.speed = 0.0
	target.radius = 0.75
	stage.unit_defs = {"rehit_caster": caster, "rehit_target": target}
	stage.squads[0].leader = "rehit_caster"
	stage.squads[0].leader_person = person.id
	stage.squads[0].leader_skill = skill
	stage.squads[0].hold = true
	stage.squads[1].leader = "rehit_target"
	stage.squads[1].hold = true
	var bridge := root.get_node("Bridge")
	bridge.battle_request = {"stage": stage}
	if not _check(change_scene_to_file("res://scenes/main.tscn") == OK, "持ち出した貫通弾で通常戦闘へ出撃"):
		bridge.battle_request.clear()
		return
	await scene_changed
	bridge.battle_request.clear()
	var game := current_scene
	game.paused = true
	var sim = game.sim
	if not _check(sim != null, "通常戦闘を開始できる"):
		return
	sim.set_auto(0, false)
	sim.set_auto(1, false)
	var started := false
	var hit_frames: Array[int] = []
	var hp: PackedFloat32Array = sim.native.get_hp()
	var hp_after_first := hp[1]
	for frame: int in 185:
		if not started:
			sim.use_person_skill_at(person.id, sim.native.get_positions()[1])
		sim.step()
		game.view.on_step()
		var flying: bool = not sim.native.get_piercing_shots().is_empty()
		started = started or flying
		var events: PackedFloat32Array = sim.native.get_events()
		for i: int in range(0, events.size(), 5):
			if int(events[i]) == 0 and int(events[i + 1]) == 0 and int(events[i + 2]) == 1:
				hit_frames.append(frame)
		if hit_frames.size() == 1:
			hp_after_first = sim.native.get_hp()[1]
		if hit_frames.size() >= 2:
			_check(started and not flying and hit_frames.size() == 2 and hit_frames[0] < hit_frames[1]
				and hp_after_first < hp[1] and sim.native.get_hp()[1] < hp_after_first,
				"通常戦闘でも同じ敵へ別々の刻みにダメージが入り、上限で弾が消える")
			break
	if hit_frames.size() < 2:
		_check(false, "通常戦闘で二度命中する: " + str(hit_frames))
	game.set_process(false)
	for player: AudioStreamPlayer in game.find_children("*", "AudioStreamPlayer", true, false):
		player.stop()
		player.stream = null
	await create_timer(0.2).timeout
	game.queue_free()
	await process_frame


func _finish() -> void:
	print("貫通弾の再命中の制作　成功 %d、失敗 %d" % [_passed, _failed])
	quit(int(_failed != 0))
