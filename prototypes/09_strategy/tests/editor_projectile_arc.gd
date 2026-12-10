# 放物線の弾を画面で作り、下見と通常戦闘で飛行・着弾の両方を確認する。
extends "res://tests/editor_projectile_volley.gd"

const SHOT_TYPE := "arc_test_thrower"


func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(1920, 1080)
	if not _check(ClassDB.class_has_method("BattleNative", "get_arc_shots"), "放物線の戦闘ライブラリを読み込む"):
		_finish()
		return
	var editor := Editor.new()
	editor.initial_data = Loader.load_json("res://data/strategy/city_workshop.json")
	root.add_child(editor)
	if not _check(_press(editor, "技を作る…"), "技エディターを開く"):
		_finish()
		return
	var dialog := editor.get_child(editor.get_child_count() - 1) as AcceptDialog
	if not _check(_press(dialog, "範囲技を追加") and _area_number(dialog, "PulseCount") != null
			and _area_number(dialog, "PulseInterval") != null, "従来の範囲技では発動の回数と間隔を設定できる"):
		_finish()
		return
	if not _check(_press(dialog, "放物線の弾を追加"), "放物線の弾を追加する"):
		_finish()
		return
	var height := _area_number(dialog, "ArcHeight")
	var flight := _area_number(dialog, "Windup")
	var radius := _area_number(dialog, "Radius")
	if not _check(height != null and height.value == 12.0 and height.min_value == 1.0 and height.max_value == 64.0
			and flight != null and radius != null and _area_number(dialog, "PulseCount") == null
			and _area_number(dialog, "PulseInterval") == null, "弧の高さと着弾までの時間があり、繰り返しは表示しない"):
		_finish()
		return
	var id: String = dialog._active
	var skill: Dictionary = editor.doc.data.battle_skills[id]
	height.value = 18.0
	flight.value = 0.4
	radius.value = 1.75
	var seek := dialog.find_child("SkillPreviewTime", true, false) as HSlider
	var preview := dialog.find_child("SkillPreview", true, false) as Control
	var launch: Dictionary = preview.call("arc_frame")
	seek.value = 0.2
	var crest: Dictionary = preview.call("arc_frame")
	_check(launch.shots.size() == 1 and crest.shots.size() == 1 and crest.shots[0].x > launch.shots[0].x
		and is_equal_approx(crest.shots[0].z, 18.0) and crest.impacts.is_empty(),
		"下見で発射点から弧の頂点へ飛び、途中は着弾しない")
	seek.value = 0.4
	var impact: Dictionary = preview.call("arc_frame")
	_check(impact.shots.is_empty() and impact.impacts.size() == 4 and is_equal_approx(impact.impacts[2], 1.75),
		"飛行時間の終了時に指定した半径で一度だけ着弾する")
	seek.value = 0.44
	_check(preview.call("arc_frame").impacts.is_empty(), "次の時刻に着弾を繰り返さない")
	seek.value = 0.2
	_check(preview.call("arc_frame") == crest, "再生位置を戻すと実際の弾が同じコマに戻る")
	await _check_caster_defeat_preview(dialog, preview, seek, flight, skill)
	var capture := OS.get_environment("VAHREN_PROJECTILE_ARC_CAPTURE")
	if not capture.is_empty() and DisplayServer.get_name() != "headless":
		await process_frame
		await RenderingServer.frame_post_draw
		_check(dialog.get_texture().get_image().save_png(capture) == OK, "高さ・飛行時間・弧の下見を撮影")
	var path := "user://projectile-arc-%d.json" % OS.get_process_id()
	var reopened := Editor.Document.new()
	var saved := editor.doc.save(path) == OK and reopened.open(path) == OK
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	if _check(saved and reopened.data.battle_skills[id] == skill, "作品を開き直して高さ・飛行時間・半径を保つ"):
		var portable := "user://arc-export-%d" % OS.get_process_id()
		var received := "user://arc-received-%d" % OS.get_process_id()
		var copied := Editor.Document.new()
		var moved := reopened.export_portable(portable) == OK and DirAccess.rename_absolute(portable, received) == OK \
			and copied.open(received.path_join("シナリオ.json")) == OK
		var playable := _check(moved and copied.data.battle_skills[id] == skill, "書き出した作品を別の場所で開いても放物線の技を保つ")
		dialog.queue_free()
		editor.queue_free()
		await process_frame
		if playable:
			await _normal_battle(copied.data.battle_skills[id])
	_finish()


func _normal_battle(skill: Dictionary) -> void:
	var stage: Dictionary = Loader.load_json("res://data/stage_motion.json")
	stage._seed = 9017
	var thrower: Dictionary = Loader.load_json("res://data/units.json").archer.duplicate(true)
	thrower.cooldown = 1.0
	stage.unit_defs = {SHOT_TYPE: thrower}
	stage.squads[0].leader = SHOT_TYPE
	stage.squads[0].leader_skill = skill
	stage.squads[0].hold = true
	stage.squads[1].hold = true
	_add_arc_test_reserve(stage)
	var bridge := root.get_node("Bridge")
	bridge.battle_request = {"stage": stage}
	if not _check(change_scene_to_file("res://scenes/main.tscn") == OK, "保存した技で通常の戦闘画面に出撃"):
		bridge.battle_request.clear()
		return
	await scene_changed
	bridge.battle_request.clear()
	var game := current_scene
	game.paused = true
	var sim = game.sim
	_check(sim.prepare_checkpoint(), "途中保存を使う通常戦闘の開始状態を用意する")
	sim.set_auto(0, false)
	sim.set_auto(1, false)
	var highest := 0.0
	var landed := false
	var on_screen := false
	var checkpoint := PackedByteArray()
	var saved_shots := PackedVector3Array()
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
			on_screen = on_screen or not layer.arcs.is_empty()
		var shots: PackedVector3Array = sim.native.get_arc_shots()
		for shot: Vector3 in shots:
			highest = maxf(highest, shot.z)
		if defeat_tick < 0 and not shots.is_empty():
			defeat_tick = _defeat_arc_test_caster(sim)
		if saved_tick < 0 and defeat_tick >= 0 and sim.tick >= defeat_tick and not shots.is_empty():
			saved_tick = sim.tick
			saved_shots = shots
			checkpoint = sim.capture_checkpoint()
		var impacts: PackedFloat32Array = sim.native.get_area_impacts()
		if not impacts.is_empty():
			impact_at = sim.tick
			damage = sim.native.get_hp()
			landed = is_equal_approx(impacts[2], 1.75) and damage[1] < start_hp[1]
			break
	_check(on_screen, "戦闘画面の描画に飛行中の弾が渡る")
	_check(defeat_tick >= 0 and saved_tick >= defeat_tick and sim.native.get_alive()[0] == 0
		and sim.winner == -1, "通常戦闘で術者が倒れた後も、飛行と戦闘が続く")
	_check(highest >= 18.0 and landed, "通常戦闘でも弧を描き、着弾した刻みに敵へ実際に命中する")
	if _check(not checkpoint.is_empty(), "通常戦闘で飛行中に保存できる" + String(sim.checkpoint_problem)):
		if _check(sim.restore_checkpoint(checkpoint) and sim.tick == saved_tick
				and sim.native.get_arc_shots() == saved_shots, "通常戦闘の途中保存から同じ弾の位置を復元する"):
			var landings := 0
			for step in range(saved_tick, impact_at + 1):
				sim.step()
				landings += sim.native.get_area_impacts().size() / 4
			_check(landings == 1 and sim.native.get_hp() == damage, "通常戦闘の再開後も同じ命中を一度だけ適用する")
	game.set_process(false)
	for player: AudioStreamPlayer in game.find_children("*", "AudioStreamPlayer", true, false):
		player.stop()
		player.stream = null
	await create_timer(0.2).timeout
	game.queue_free()
	await process_frame


# 両方の弾で、設定の有無が弾の飛行と着弾を変えないことを調べる。
func _check_caster_defeat_preview(dialog: AcceptDialog, preview: Control, seek: HSlider,
		flight: SpinBox, skill: Dictionary) -> void:
	var toggle := dialog.find_child("SkillArcPreviewCasterDefeat", true, false) as CheckButton
	var field := dialog.find_child("SkillArcPreviewCasterDefeatTick", true, false) as SpinBox
	if not _check(toggle != null and field != null and not field.editable, "下見に術者の戦闘不能と刻みを指定できる"):
		return
	var before := skill.duplicate(true)
	var baseline_flight: Dictionary = preview.call("arc_frame", 6)
	var baseline_impact: Dictionary = preview.call("arc_frame", 12)
	toggle.button_pressed = true
	field.value = 4
	seek.value = 0.2
	var after: Dictionary = preview.call("arc_frame")
	_check(field.editable and preview.call("arc_frame", 3).caster_alive
		and not preview.call("arc_frame", 4).caster_alive and not after.caster_alive,
		"発射後の指定した刻みで術者だけが戦闘不能になる")
	_check(after.shots == baseline_flight.shots and preview.call("arc_frame", 12).impacts == baseline_impact.impacts
		and not baseline_impact.impacts.is_empty() and preview.call("arc_frame", 13).impacts.is_empty(),
		"飛行中の弾が残り、元の位置と時刻で一度だけ着弾する")
	seek.value = 0.0
	_check(preview.call("arc_frame").caster_alive and preview.call("arc_frame", 6) == after,
		"巻き戻すと術者の生死が各コマの状態に戻る")
	seek.value = 0.2
	var capture := OS.get_environment("VAHREN_ARC_CASTER_DEFEAT_CAPTURE")
	if not capture.is_empty() and not skill.get("arc_drop", false) and DisplayServer.get_name() != "headless":
		await process_frame
		await RenderingServer.frame_post_draw
		_check(dialog.get_texture().get_image().save_png(capture) == OK, "術者が倒れて飛行中の弾が残る画面を撮る")
	flight.value = 0.01
	_check(toggle.disabled and not field.editable and preview.call("arc_frame", 0).caster_alive,
		"着弾が次の刻みのときは、飛行中の戦闘不能を設定できない")
	toggle.button_pressed = false
	flight.value = float(before.windup)
	_check(preview.call("arc_frame", 6) == baseline_flight and skill == before,
		"下見を解除すると元の結果に戻り、技の保存データに設定を残さない")


# 術者とは離して一隊残し、戦闘が決着しない状態で飛行を確かめる。
func _add_arc_test_reserve(stage: Dictionary) -> void:
	stage.squads.append({"team": 0, "leader": "soldier", "x": 3.5, "y": 12.5,
		"facing": [1, 0], "troops": [], "hold": true})


func _defeat_arc_test_caster(sim) -> int:
	var tick: int = sim.tick + 1
	sim.native.add_hazard({"shape": "circle", "center": sim.pos[0], "radius": 0.04,
		"t0": tick, "t1": tick + 1, "dps": 90000.0})
	return tick


func _area_number(parent: Node, suffix: String) -> SpinBox:
	return parent.find_child("Skill" + suffix, true, false) as SpinBox
