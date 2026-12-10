extends "res://tests/editor_scenario_asset_repair.gd"

const Actors := preload("res://tests/cutscene_person_cast_fixture.gd")
const StageLoader := preload("res://scripts/data_loader.gd")
const GameMap := preload("res://scripts/battle_map.gd")
const Resume := preload("res://scripts/strategy/active_battle_save.gd")
const Editor := preload("res://scripts/strategy/strategy_map_editor.gd")
const CAST_SHOT := "res://data/battle/cutscenes/temae_yarare_sample.json"
const CAST_STAGE := "res://data/stage_temae_yarare.json"


func _run() -> void:
	root.size = Vector2i(1920, 1080)
	var folder := OS.get_temp_dir().path_join("vahren-cast-%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()])
	var first := Actors.make_rig(folder, 0)
	var second := Actors.make_rig(folder, 1)
	if _check(not first.is_empty() and not second.is_empty(), "別々の絵と骨を持つ2人を作る"):
		await _exercise_cast(folder, first, second)
	_remove_tree(folder)
	print("戦闘演出の2人の役者　成功 %d、失敗 %d" % [_passed, _failed])
	quit(int(_failed > 0))


func _exercise_cast(folder: String, first: String, second: String) -> void:
	var editor := Editor.new()
	editor.initial_data = StageLoader.load_json("res://data/strategy/city_workshop.json")
	root.add_child(editor)
	await process_frame
	if not await _assign_cast(editor, [first, second]):
		editor.queue_free()
		return
	var clear_path := folder.path_join("draft")
	if not _check(editor.doc.export_portable(clear_path) == OK, "2人を割り当てた作品と素材を書き出す"):
		print(editor.doc.problem)
		editor.queue_free()
		return
	var moved := folder.path_join("received")
	if not _check(DirAccess.rename_absolute(clear_path, moved) == OK, "作品を別フォルダーへ移す"):
		editor.queue_free()
		return
	var path := moved.path_join("シナリオ.json")
	var moved_doc := RepairDocument.new()
	if not _check(moved_doc.open(path) == OK, "移動先で開き直す"):
		editor.queue_free()
		return
	var people: Array = moved_doc.data.persons
	var actor_a: String = people[0].leader_motion
	var actor_b: String = people[1].leader_motion
	var rig_a := RepairRig.load_file(actor_a)
	var rig_b := RepairRig.load_file(actor_b)
	if not _check(actor_a.begins_with(moved) and actor_b.begins_with(moved) and actor_a != actor_b
			and rig_a.name != rig_b.name, "移動先の2人が別々の骨と絵を参照する"):
		editor.queue_free()
		return
	var broken := RepairRig.image_path(actor_a, rig_a.expressions.blush.head)
	var replacement := folder.path_join("retained-face.png")
	if not _check(DirAccess.rename_absolute(broken, replacement) == OK,
			"一人目の途中キーで使う表情だけを退避"):
		editor.queue_free()
		return
	if await _open_project(editor, path) and await _repair_face(editor, people[0].id, broken, replacement):
		var repaired := folder.path_join("repaired")
		if _check(editor.doc.export_portable(repaired) == OK, "修復した作品を別名で書き出す"):
			var saved := RepairDocument.new()
			if _check(saved.open(repaired.path_join("シナリオ.json")) == OK, "修復済みの配布作品を開き直す"):
				actor_a = saved.data.persons[0].leader_motion
				actor_b = saved.data.persons[1].leader_motion
				_check(_same_face(actor_a, first) and _same_face(actor_b, second),
					"修復した表情と修復対象外の人材の表情がそれぞれ元の絵と同じ")
				editor.doc.discard_asset_repair()
				editor.queue_free()
				await process_frame
				await _run_role(folder, saved.data.persons[0], actor_a, Color("147e82"))
				await _run_role(folder, saved.data.persons[1], actor_b, Color("795395"))
				await _run_role(folder, saved.data.persons[0], "")
				return
	editor.doc.discard_asset_repair()
	editor.queue_free()


func _assign_cast(editor: Control, paths: Array) -> bool:
	if not _check(_press(editor, "人材の動き…"), "戦略地図から人材の動きを開く"):
		return false
	var window := editor.get_child(editor.get_child_count() - 1) as AcceptDialog
	var picker := window.find_children("*", "OptionButton", true, false)[0] as OptionButton
	for i in paths.size():
		picker.select(i)
		picker.item_selected.emit(i)
		if not _check(_press(window, "ボーン・動きのファイルを選ぶ…"), "人材%dの動きを選ぶ" % (i + 1)):
			return false
		var chooser := _last_file(window)
		if not _check(chooser != null, "素材のファイル選択ダイアログが出る"):
			return false
		chooser.file_selected.emit(paths[i])
		await process_frame
	window.get_ok_button().pressed.emit()
	return _check(editor.doc.data.persons[0].leader_motion == paths[0]
		and editor.doc.data.persons[1].leader_motion == paths[1], "人材ごとに別の動きを割り当て")


func _repair_face(editor: Control, person: String, broken: String, replacement: String) -> bool:
	var list := await _repair_list(editor)
	if not _check(list != null, "移動先で表情の欠落素材を修復する窓が出る"):
		return false
	var row := -1
	for i in list.item_count:
		var issue: Dictionary = list.get_item_metadata(i)
		if issue.get("route") == "repair_rig" and issue.get("id") == person \
				and issue.get("kind") == "image" and issue.get("path") == broken:
			row = i
			break
	if not _check(row >= 0, "人材と欠けた表情の画像が同じ修復行に出る"):
		for i in list.item_count:
			print(list.get_item_metadata(i))
		return false
	list.select(row)
	list.item_selected.emit(row)
	if not _check(_press(_window(editor, "欠落素材を修復"), "問題の場所へ"), "欠落行から修復へ移動"):
		return false
	await process_frame
	var dialog := _window(editor, "演出素材の修復")
	if not _check(dialog != null and _press(dialog, "素材を選び直す…"), "修復窓で表情の絵を選び直す"):
		return false
	var chooser := _last_file(dialog)
	if not _check(chooser != null, "修復先のファイル選択ダイアログが出る"):
		return false
	chooser.file_selected.emit(replacement)
	await process_frame
	return _check(editor.doc.asset_issues().is_empty(), "選んだ画像で欠落が解消される")


func _same_face(motion: String, original: String) -> bool:
	var rig := RepairRig.load_file(motion)
	var source := RepairRig.load_file(original)
	if rig.is_empty() or source.is_empty():
		return false
	var image := Image.load_from_file(RepairRig.image_path(motion, rig.expressions.blush.head))
	var expected := Image.load_from_file(RepairRig.image_path(original, source.expressions.blush.head))
	return image != null and expected != null and image.get_data() == expected.get_data()


func _run_role(folder: String, person: Dictionary, actor: String, expected_ink := Color.TRANSPARENT) -> void:
	var stage: Dictionary = StageLoader.load_json(CAST_STAGE)
	var map: Dictionary = StageLoader.load_json(StageLoader.battle_map_path(stage.map))
	var wrapper: Dictionary = StageLoader.load_json(CAST_SHOT)
	wrapper.trigger.lua = "return battle_person_state('%s') == 'defeated'" % person.id
	wrapper.tracks[0].cast_person = person.id
	var expected_motion: String = actor if not actor.is_empty() else wrapper.tracks[0].shot.tracks[0].source
	map.gimmicks = ["cast_trial"]
	map.gimmick_scripts = {"cast_trial": wrapper}
	var path := folder.path_join("battle.json")
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(GameMap.dict_to_text(map))
	file.close()
	stage.map = path
	stage.extra_gimmicks = []
	stage.squads = stage.squads.slice(0, 4)
	stage.squads[0].leader_person = person.id
	stage.squads[0].leader_name = person.name
	if not actor.is_empty():
		stage.squads[0].leader_motion = actor
	stage._seed = 12345
	var bridge := root.get_node("Bridge")
	bridge.battle_request = {"stage": stage}
	var battle: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(battle)
	battle.set_process(false)
	bridge.battle_request.clear()
	var sim = battle.sim
	var checkpoint_ready: bool = sim.prepare_checkpoint()
	var dt: float = sim.dt
	while sim.battle_person_state(person.id) == "alive" and sim.tick < 600 and sim.winner == -1:
		battle._process(dt)
	var defeated: int = sim.tick
	var view: Node = battle.gimmick_view
	_check(sim.battle_person_state(person.id) == "defeated" and view._cutscene_overlays.is_empty(),
		"%s：戦闘不能になるまで演出は待機" % person.id)
	for i in roundi(2.9 / dt):
		battle._process(dt)
	_check(sim.tick > defeated and not battle.paused and battle.speed_i == 0,
		"%s：通常速度で戦闘が進む" % person.id)
	if _check(view._cutscene_overlays.size() == 1, "%s：通常戦闘で同じ台本が再生される" % person.id):
		var canvas: Control = view._cutscene_overlays.values()[0]
		var actual: Array = []
		for i in 3:
			actual.append(canvas.shot.tracks[i].source)
		_check(actual == [expected_motion, expected_motion, expected_motion],
			"%s：本人または既定の素材が全3帯に入る" % person.id)
		if DisplayServer.get_name() != "headless" and not actor.is_empty():
			await process_frame
			await RenderingServer.frame_post_draw
			var motion := RepairRig.load_file(expected_motion)
			var expression_path := RepairRig.image_path(expected_motion, motion.expressions.blush.head)
			var ink: Texture2D = canvas._textures.get(expression_path)
			var face := ink.get_image() if ink != null else null
			_check(face != null and face.get_pixel(25, 37).is_equal_approx(Color("e35f6f"))
				and face.get_pixel(25, 10).is_equal_approx(expected_ink),
				"%s：途中キーの赤面のPNGを実描画で読む" % person.id)
		var at: float = canvas.seconds
		if _check(checkpoint_ready, "%s：途中保存を準備できる" % person.id):
			var bytes: PackedByteArray = sim.capture_checkpoint()
			var restored := Resume.make_sim(battle.data, battle.seed_value)
			if _check(not bytes.is_empty() and restored.prepare_checkpoint() and restored.restore_checkpoint(bytes),
					"%s：途中保存を復元できる" % person.id):
				battle.sim = restored
				battle._setup_battle_view()
				view.update(restored.tick * dt, 0.0, false)
				var resumed: Control = view._cutscene_overlays.values()[0] if view._cutscene_overlays.size() == 1 else null
				_check(is_instance_valid(resumed) and resumed.shot.tracks[2].source == expected_motion
					and is_equal_approx(resumed.seconds, at), "%s：同じ役者と秒に戻る" % person.id)
		print("%s：戦闘不能 %d 刻み、再生 %.2f 秒、素材 %s" %
			[person.id, defeated, at, "台本の既定" if actor.is_empty() else "本人"])
	battle.queue_free()
	await process_frame
	await create_timer(0.25).timeout
