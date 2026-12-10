# 周回する技を制作し、コマ送り・巻き戻し・保存で同じ技を確認する。
extends "res://tests/editor_projectile_arc.gd"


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
	var add_menu := dialog.find_child("SkillAddMenu", true, false) as Button
	add_menu.pressed.emit()
	var add_orbit := dialog.find_child("SkillAddOrbit", true, false) as Button
	if not _check(add_orbit != null and add_orbit.is_visible_in_tree() and add_orbit.text == "周回する技を追加",
			"技の追加メニューに周回する技がある"):
		_finish()
		return
	add_orbit.pressed.emit()
	var id: String = dialog._active
	var skill: Dictionary = editor.doc.data.battle_skills[id]
	var orbit_radius := _area_number(dialog, "OrbitRadius")
	var orbit_period := _area_number(dialog, "OrbitPeriod")
	if not _check(skill.kind == "ground_field" and orbit_radius != null and orbit_period != null
			and orbit_radius.min_value == 0.5 and orbit_radius.max_value == 12.0
			and orbit_period.min_value == 0.2 and orbit_period.max_value == 10.0, "周回半径と一周の時間に入力範囲がある"):
		_finish()
		return
	orbit_radius.value = 4.0
	orbit_period.value = 2.0
	_area_number(dialog, "Radius").value = 1.25
	_area_number(dialog, "GroundDuration").value = 2.0
	_area_number(dialog, "GroundInterval").value = 0.5
	var preview := dialog.find_child("SkillPreview", true, false) as Control
	var seek := dialog.find_child("SkillPreviewTime", true, false) as HSlider
	var launch: Dictionary = preview.call("ground_sample")
	if "--legacy-native" in OS.get_cmdline_user_args():
		var warning := false
		for label: Label in dialog.find_children("*", "Label", true, false):
			warning = warning or "この環境の戦闘機能では周回する技を試せません" in label.text
		_check(not ClassDB.class_has_method("BattleNative", "supports_orbiting_field")
			and not launch.live and int(launch.hit) == -1 and warning, "以前のライブラリでは警告し、固定の範囲を代わりに描かない")
		_finish()
		return
	if not _check(ClassDB.class_has_method("BattleNative", "supports_orbiting_field"), "周回に対応する戦闘ライブラリを読み込む"):
		_finish()
		return
	seek.value = 0.5
	var quarter: Dictionary = preview.call("ground_sample")
	_check(launch.live and quarter.live and launch.center.is_equal_approx(launch.origin + Vector2(4, 0))
		and quarter.center.is_equal_approx(quarter.origin + Vector2(0, 4)), "右から始まり、四分の一周で下へ進む")
	_check(launch.hit == 0 and quarter.hit == 1 and is_equal_approx(quarter.radius, 1.25),
		"開始と0.5秒で、移動した先の範囲に判定が出る")
	var next := dialog.find_child("SkillFrameNext", true, false) as Button
	var back := dialog.find_child("SkillFrameBack", true, false) as Button
	next.pressed.emit()
	_check(int(preview.call("ground_sample").hit) == -1, "次のコマで判定を繰り返さない")
	back.pressed.emit()
	_check(preview.call("ground_sample") == quarter, "前のコマで中心と判定を同じ位置に戻す")
	orbit_period.value = 1.0
	_check(preview.call("ground_sample").center.is_equal_approx(quarter.origin + Vector2(-4, 0)),
		"一周の時間を変更すると下見の記録を作り直す")
	orbit_period.value = 2.0
	var capture := OS.get_environment("VAHREN_ORBIT_CAPTURE")
	if not capture.is_empty() and DisplayServer.get_name() != "headless":
		(dialog.find_child("SkillHitGuide", true, false) as CheckButton).button_pressed = true
		await process_frame
		await RenderingServer.frame_post_draw
		_check(dialog.get_texture().get_image().save_png(capture) == OK, "周回した範囲と判定コマの下見を撮る")
	seek.value = 2.0
	_check(not preview.call("ground_sample").live and preview.call("ground_sample").hit == -1, "持続時間を過ぎると消滅する")
	_check(_press(dialog, "選んだ人材に割り当てる") and editor.doc.data.persons[0].get("battle_skill") == id,
		"作った周回する技を人材に割り当てる")
	var path := "user://orbit-skill-%d.json" % OS.get_process_id()
	var reopened := Editor.Document.new()
	var saved := editor.doc.save(path) == OK and reopened.open(path) == OK
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	_check(saved and reopened.data.battle_skills[id] == skill, "保存し直しても周回半径と一周の時間を保つ")
	var delivered := {}
	if saved:
		var portable := "user://orbit-export-%d" % OS.get_process_id()
		var received := "user://orbit-received-%d" % OS.get_process_id()
		var copied := Editor.Document.new()
		var moved := reopened.export_portable(portable) == OK and DirAccess.rename_absolute(portable, received) == OK \
			and copied.open(received.path_join("シナリオ.json")) == OK
		if _check(moved and copied.data.persons[0].get("battle_skill") == id and copied.data.battle_skills[id] == skill, "作品を持ち出しても周回設定と人材への割り当てを保つ"):
			delivered = copied.data.battle_skills[id]
	dialog.queue_free()
	editor.queue_free()
	await process_frame
	if not delivered.is_empty() and "--author-only" not in OS.get_cmdline_user_args():
		await _normal_orbit_battle(delivered, reopened.data.persons[0].id)

	_finish()


# 持ち出した技をいつもの戦闘で発動し、公開される判定中心を確認する。
func _normal_orbit_battle(skill: Dictionary, person: String) -> void:
	var stage: Dictionary = Loader.load_json("res://data/stage_motion.json")
	stage._seed = 9017
	stage._attack_team = 0
	var caster_type := "orbit_test_caster"
	var caster: Dictionary = Loader.load_json("res://data/units.json").archer.duplicate(true)
	caster.cooldown = 1.0
	stage.unit_defs = {caster_type: caster}
	stage.squads[0].leader = caster_type
	stage.squads[0].leader_person = person
	stage.squads[0].leader_skill = skill
	stage.squads[0].hold = true
	stage.squads[1].hold = true
	var bridge := root.get_node("Bridge")
	bridge.battle_request = {"stage": stage}
	if not _check(change_scene_to_file("res://scenes/main.tscn") == OK, "持ち出した作品の技で通常戦闘へ出撃"):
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
	var origin: Vector2 = sim.native.get_positions()[0]
	var active_frames: Array[int] = []
	var start := Vector2.ZERO
	var quarter := Vector2.ZERO
	var cast_frame := -1
	for frame: int in 60:
		if cast_frame < 0:
			sim.use_person_skill_at(person, origin)
		sim.step()
		game.view.on_step()
		var fields: PackedFloat32Array = sim.native.get_ground_fields()
		if cast_frame < 0 and not fields.is_empty():
			cast_frame = frame
			start = Vector2(fields[1], fields[2])
		if cast_frame >= 0 and not sim.native.get_area_impacts().is_empty():
			active_frames.append(frame - cast_frame)
		if cast_frame >= 0 and frame == cast_frame + 15:
			if not fields.is_empty():
				quarter = Vector2(fields[1], fields[2])
			break
	_check(start.is_equal_approx(origin + Vector2(4, 0)) and quarter.is_equal_approx(origin + Vector2(0, 4))
		and active_frames == [0, 15], "通常戦闘で周回し、0コマと15コマに判定が出る")
	game.set_process(false)
	for player: AudioStreamPlayer in game.find_children("*", "AudioStreamPlayer", true, false):
		player.stop()
		player.stream = null
	await create_timer(0.2).timeout
	game.queue_free()
	await process_frame

func _finish() -> void:
	print("周回する技の制作　成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed != 0))
