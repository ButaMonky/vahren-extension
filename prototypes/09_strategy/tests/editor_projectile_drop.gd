# 落下弾を制作し、下見・持ち出した作品・通常戦闘で同じ弾を調べる。
extends "res://tests/editor_projectile_arc.gd"

const StrategyData := preload("res://scripts/strategy/strategy_data.gd")
const StrategyBattle := preload("res://scripts/strategy/strategy_battle.gd")
const DROP_TYPE := "drop_test_thrower"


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
	if add_menu != null:
		add_menu.pressed.emit()
	var add_drop := dialog.find_child("SkillAddDrop", true, false) as Button
	if not _check(add_drop != null and add_drop.is_visible_in_tree() and add_drop.text == "落下弾を追加", "落下弾を追加する項目がある"):
		_finish()
		return
	add_drop.pressed.emit()
	var id: String = dialog._active
	var skill: Dictionary = editor.doc.data.battle_skills[id]
	var height := _area_number(dialog, "ArcHeight")
	var flight := _area_number(dialog, "Windup")
	var radius := _area_number(dialog, "Radius")
	if not _check(skill.kind == "area_burst" and skill.get("arc_drop") == true
			and height != null and height.value == 12.0 and flight != null and radius != null
			and _area_number(dialog, "PulseCount") == null, "高さ・飛行時間・半径を持つ一回判定の落下弾を作る"):
		_finish()
		return
	height.value = 24.0
	flight.value = 0.4
	radius.value = 1.75
	var seek := dialog.find_child("SkillPreviewTime", true, false) as HSlider
	var preview := dialog.find_child("SkillPreview", true, false) as Control
	var launch: Dictionary = preview.call("arc_frame")
	if "--legacy-native" in OS.get_cmdline_user_args():
		var notice_shown := false
		for label: Label in dialog.find_children("*", "Label", true, false):
			notice_shown = notice_shown or "この環境の戦闘機能では落下弾を試せません" in label.text
		_check(not ClassDB.class_has_method("BattleNative", "supports_arc_drop")
			and launch.shots.is_empty() and notice_shown, "古いライブラリでは警告し、放物線の下見を描かない")
		_finish()
		return
	if not _check(ClassDB.class_has_method("BattleNative", "supports_arc_drop"), "落下弾に対応する戦闘ライブラリを読み込む"):
		_finish()
		return
	seek.value = 0.2
	var descending: Dictionary = preview.call("arc_frame")
	_check(launch.shots.size() == 1 and descending.shots.size() == 1 and descending.impacts.is_empty()
		and is_equal_approx(launch.shots[0].z, 24.0) and is_equal_approx(descending.shots[0].z, 12.0)
		and Vector2(launch.shots[0].x, launch.shots[0].y) == Vector2(descending.shots[0].x, descending.shots[0].y),
		"着弾点の上から真下へ、飛行時間の半分で半分の高さまで落ちる")
	var arc := skill.duplicate(true)
	arc.erase("arc_drop")
	preview.set("skill", arc)
	var crest: Dictionary = preview.call("arc_frame")
	preview.set("skill", skill)
	_check(crest.shots.size() == 1 and not is_equal_approx(crest.shots[0].z, 12.0)
		and preview.call("arc_frame") == descending, "高さや時間が同じでも形を変えれば弾の記録を作り直す")
	var capture := OS.get_environment("VAHREN_PROJECTILE_DROP_CAPTURE")
	if not capture.is_empty() and DisplayServer.get_name() != "headless":
		await process_frame
		await RenderingServer.frame_post_draw
		_check(dialog.get_texture().get_image().save_png(capture) == OK, "真下へ落ちる弾の下見を撮影")
	seek.value = 0.4
	var impact: Dictionary = preview.call("arc_frame")
	_check(impact.shots.is_empty() and impact.impacts.size() == 4 and is_equal_approx(impact.impacts[2], 1.75)
		and Vector2(impact.impacts[0], impact.impacts[1]) == Vector2(launch.shots[0].x, launch.shots[0].y),
		"飛行時間が終わる刻みに真下で指定の半径の判定が出る")
	seek.value = 0.44
	_check(preview.call("arc_frame").impacts.is_empty(), "翌刻みには着弾判定を繰り返さない")
	seek.value = 0.2
	_check(preview.call("arc_frame") == descending, "前のコマに戻すと落下中の弾を再現する")
	await _check_caster_defeat_preview(dialog, preview, seek, flight, skill)
	var author_persons: Array = editor.doc.data.persons
	var pilot_index := author_persons.find_custom(func(person): return person.id == "pilot")
	var assign := dialog.find_child("SkillAssignmentPerson", true, false) as OptionButton
	if not _check(pilot_index >= 0 and assign != null, "作品の人材を割り当て欄に表示する"):
		_finish()
		return
	assign.select(pilot_index)
	_check(_press(dialog, "選んだ人材に割り当てる") and author_persons[pilot_index].get("battle_skill") == id,
		"制作画面から人材に落下弾を割り当てる")
	var path := "user://projectile-drop-%d.json" % OS.get_process_id()
	var reopened := Editor.Document.new()
	var saved := editor.doc.save(path) == OK and reopened.open(path) == OK
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	if _check(saved and reopened.data.battle_skills[id] == skill, "保存した作品に高さ・時間・落下の指定を保つ"):
		var portable := "user://drop-export-%d" % OS.get_process_id()
		var received := "user://drop-received-%d" % OS.get_process_id()
		var copied := Editor.Document.new()
		var moved := reopened.export_portable(portable) == OK and DirAccess.rename_absolute(portable, received) == OK \
			and copied.open(received.path_join("シナリオ.json")) == OK
		var playable := _check(moved and copied.data.battle_skills[id] == skill, "作品を持ち出して開いても落下弾を保つ")
		dialog.queue_free()
		editor.queue_free()
		await process_frame
		if playable and "--author-only" not in OS.get_cmdline_user_args():
			var core = StrategyData.make_core(copied.data)
			core.new_game(9017)
			var attack: Dictionary = core.make_attack(["pilot"], "workshop_city")
			if _check(not attack.has("error"), "持ち出した作品で割り当てた人材を出撃させる"):
				var stage := StrategyBattle.build_stage(core, attack, "attack")
				var assigned: Dictionary = stage.squads[0].get("leader_skill", {})
				if _check(stage._owners[0] == "pilot" and assigned == skill, "通常の出撃設定が保存した技を人材に渡す"):
					await _drop_battle(assigned)
	_finish()


func _drop_battle(skill: Dictionary) -> void:
	var stage: Dictionary = Loader.load_json("res://data/stage_motion.json")
	stage._seed = 9017
	stage._attack_team = 0
	var thrower: Dictionary = Loader.load_json("res://data/units.json").archer.duplicate(true)
	thrower.cooldown = 1.0
	stage.unit_defs = {DROP_TYPE: thrower}
	stage.squads[0].leader = DROP_TYPE
	stage.squads[0].leader_skill = skill
	stage.squads[0].hold = true
	stage.squads[1].hold = true
	_add_arc_test_reserve(stage)
	var bridge := root.get_node("Bridge")
	bridge.battle_request = {"stage": stage}
	if not _check(change_scene_to_file("res://scenes/main.tscn") == OK, "持ち出した落下弾で通常戦闘へ出撃"):
		bridge.battle_request.clear()
		return
	await scene_changed
	bridge.battle_request.clear()
	var game := current_scene
	game.paused = true
	var sim = game.sim
	if not _check(sim != null, "通常戦闘を開始できる"):
		return
	_check(sim.prepare_checkpoint(), "通常戦闘で途中保存を使う")
	sim.set_auto(0, false)
	sim.set_auto(1, false)
	var launch := Vector3.ZERO
	var vertical := true
	var rendered := false
	var checkpoint := PackedByteArray()
	var saved_shots := PackedVector3Array()
	var launch_tick := -1
	var saved_tick := -1
	var defeat_tick := -1
	var impact_at := -1
	var damage := PackedFloat32Array()
	var start_hp: PackedFloat32Array = sim.native.get_hp()
	for step: int in 90:
		sim.step()
		game.view.on_step()
		var layer = game.view._area_burst_layer
		if layer != null:
			layer.refresh()
			rendered = rendered or not layer.arcs.is_empty()
		var shots: PackedVector3Array = sim.native.get_arc_shots()
		if not shots.is_empty():
			if launch_tick < 0:
				launch_tick = sim.tick
				launch = shots[0]
				defeat_tick = _defeat_arc_test_caster(sim)
			if saved_tick < 0 and sim.tick >= defeat_tick:
				saved_tick = sim.tick
				saved_shots = shots
				checkpoint = sim.capture_checkpoint()
			var current := shots[0]
			var drop_distance := float(sim.tick - launch_tick) * float(skill.arc_height) / 12.0
			vertical = vertical and Vector2(current.x, current.y) == Vector2(launch.x, launch.y) \
				and is_equal_approx(current.z, launch.z - drop_distance)
		var impacts: PackedFloat32Array = sim.native.get_area_impacts()
		if not impacts.is_empty():
			impact_at = sim.tick
			damage = sim.native.get_hp()
			vertical = vertical and Vector2(impacts[0], impacts[1]) == Vector2(launch.x, launch.y)
			break
	_check(rendered and vertical and launch_tick >= 0 and impact_at - launch_tick == 12
		and not damage.is_empty() and damage[1] < start_hp[1], "通常戦闘でも真下へ等速で落ち、12刻みで命中する")
	_check(defeat_tick >= 0 and saved_tick >= defeat_tick and sim.native.get_alive()[0] == 0
		and sim.winner == -1, "通常戦闘で術者が戦闘不能になっても落下が続く")
	if _check(not checkpoint.is_empty() and sim.restore_checkpoint(checkpoint) and sim.tick == saved_tick
			and sim.native.get_arc_shots() == saved_shots, "途中保存から落下弾を同じ位置に戻す"):
		var landings := 0
		for step in range(saved_tick, impact_at + 1):
			sim.step()
			landings += sim.native.get_area_impacts().size() / 4
		_check(landings == 1 and sim.native.get_hp() == damage, "戦闘を再開しても着弾と命中を一度だけ適用する")
	game.set_process(false)
	for player: AudioStreamPlayer in game.find_children("*", "AudioStreamPlayer", true, false):
		player.stop()
		player.stream = null
	await create_timer(0.2).timeout
	game.queue_free()
	await process_frame
