extends "res://tests/editor_lunge_strike.gd"

const Fixture := preload("res://tests/spear_motion_author_fixture.gd")
const Rig := preload("res://scripts/motion_rig.gd")
const RigView := preload("res://scripts/rig_battle_view.gd")


func _run() -> void:
	root.size = Vector2i(1920, 1080)
	var folder := OS.get_temp_dir().path_join("vahren-authored-spear-%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()])
	var source := folder.path_join("author")
	DirAccess.make_dir_recursive_absolute(source)
	var rig_path := source.path_join("spear.json")
	var rig := await Fixture.author(self, rig_path)
	if _check(not rig.is_empty(), "骨の始点・終点・イージングを画面で編集し別名保存"):
		await _capture(root, "骨の編集")
		current_scene.queue_free()
		await process_frame
		var floor_path := source.path_join("floor.json")
		var terrain := Map.blank_dict(24, 18)
		terrain.terrain_palette.g = "dirt"
		var file := FileAccess.open(floor_path, FileAccess.WRITE)
		file.store_string(Map.dict_to_text(terrain))
		file.close()
		var exported := folder.path_join("exported")
		var skill_id := await _assemble(rig_path, floor_path, exported, rig)
		if not skill_id.is_empty():
			await _verify_export(folder, source, exported, skill_id, rig)
	_clear_folder(folder)
	print("骨の槍突き　成功 %d、失敗 %d" % [passed, failed])
	quit(0 if failed == 0 else 1)


func _assemble(rig_path: String, floor_path: String, exported: String, rig: Dictionary) -> String:
	var editor := Editor.new()
	editor.initial_data = Loader.load_json("res://data/strategy/city_workshop.json")
	root.add_child(editor)
	await process_frame
	var id := ""
	if _check(_press(editor, "人材の動き…"), "制作画面から人材の動きを開く"):
		var motion := editor.get_child(editor.get_child_count() - 1) as AcceptDialog
		if _check(_press(motion, "ボーン・動きのファイルを選ぶ…"), "動きのファイルを選択"):
			var picker := motion.get_child(motion.get_child_count() - 1) as FileDialog
			picker.file_selected.emit(rig_path)
			await process_frame
			motion.get_ok_button().pressed.emit()
			if _check(editor.doc.data.persons[0].get("leader_motion") == rig_path,
					"保存した骨の動きを人材に割り当てる"):
				id = await _make_skill(editor, rig)
	if not id.is_empty():
		editor.doc.data.bases[1].maps = {"default": floor_path}
		editor.doc.data.bases[1].battle_gimmicks = []
		if not _check(editor.doc.export_portable(exported) == OK, "作品と外部素材を書き出す"):
			print(editor.doc.problem)
			id = ""
	editor.queue_free()
	await process_frame
	return id


func _make_skill(editor: Control, rig: Dictionary) -> String:
	if not _check(_press(editor, "技を作る…"), "戦略画面から技を作る画面を開く"):
		return ""
	await process_frame
	var dialog := editor.get_child(editor.get_child_count() - 1) as Window
	if not _check(_press(dialog, "槍突きを追加"), "固定点の槍突きを追加"):
		return ""
	var clip: Dictionary = rig.clips.spear
	for edit: Array in [["SkillReach", 4.0], ["SkillRadius", 0.2],
			["SkillDuration", clip.duration], ["SkillHitEnd", clip.spear.hit_end],
			["SkillHitStart", clip.spear.hit_start]]:
		var field := dialog.find_child(edit[0], true, false) as SpinBox
		if not _check(field != null, "技に %s の設定欄がある" % edit[0]):
			return ""
		field.value = edit[1]
	var id: String = dialog._active
	if not _check(_press(dialog, "選んだ人材に割り当てる")
			and editor.doc.data.persons[0].get("battle_skill") == id, "技を同じ人材に割り当てる"):
		return ""
	return id


func _verify_export(folder: String, source: String, exported: String, id: String, rig: Dictionary) -> void:
	var moved := folder.path_join("moved")
	if not _check(DirAccess.rename_absolute(exported, moved) == OK
			and DirAccess.rename_absolute(source, folder.path_join("unavailable")) == OK,
			"書き出した作品を移動し、元の作業フォルダーから切り離す"):
		return
	var saved := Editor.Document.new()
	if not _check(saved.open(moved.path_join("シナリオ.json")) == OK, "移動先の作品を開き直す"):
		print(saved.problem)
		return
	var core = Strategy.make_core(saved.data)
	for faction: Dictionary in core.scenario.factions:
		faction.player = faction.id == "blue"
	core.new_game(41902)
	var attack: Dictionary = core.make_attack(["pilot", "escort"], "workshop_city")
	var stage := Battle.build_stage(core, attack, "attack")
	var skill: Dictionary = saved.data.battle_skills[id]
	var deployed: Dictionary = stage.squads[0]
	var motion: String = deployed.get("leader_motion", "")
	var reopened := Rig.load_file(motion)
	if not _check(deployed.get("leader_skill") == skill and motion.begins_with(moved)
			and not reopened.is_empty() and reopened.clips.spear == rig.clips.spear,
			"通常戦闘の編成から移動先の骨・曲線と技を取得"):
		print("動きの参照: ", motion)
		return
	var source_type: Dictionary = Loader.load_json("res://data/units.json").soldier.duplicate(true)
	source_type.speed = 0.0
	source_type.cooldown = 0.0
	var target_type := source_type.duplicate(true)
	target_type.atk = 0.0
	target_type.ranged = true
	target_type.range = 0.0
	stage.unit_defs = {"spear_source": source_type, "spear_target": target_type}
	var attacker := _squad(0, "spear_source", ORIGIN, skill)
	attacker.leader_motion = motion
	stage.squads = [attacker, _squad(1, "spear_target", TARGET, {})]
	stage._seed = 293
	stage.extra_gimmicks = []
	stage.weather = "clear"
	await _trial(stage, false)
	await _trial(stage, true)
	var archive := OS.get_environment("VAHREN_SPEAR_ARTIFACT")
	if not archive.is_empty() and failed == 0:
		_check(DirAccess.rename_absolute(moved, archive) == OK, "検証済みの作品を出力")


func _trial(stage: Dictionary, dodge: bool) -> void:
	var bridge := root.get_node("Bridge")
	bridge.battle_request = {"stage": stage.duplicate(true)}
	var battle: Node = load("res://scenes/main.tscn").instantiate()
	battle.paused = true
	root.add_child(battle)
	bridge.battle_request.clear()
	await process_frame
	var sim = battle.sim
	sim.want_events = true
	sim.set_auto(0, false)
	sim.set_auto(1, false)
	var attacker: int = sim.squad_leader[0]
	var victim: int = sim.squad_leader[1]
	var start_hp: float = sim.hp[victim]
	var started := false
	var fixed := true
	var hit_count := 0
	var middle: Dictionary = {}
	var sample: Dictionary = {}
	for frame in 25:
		sim.step()
		battle.view.on_step()
		battle.view.advance(sim.dt)
		var strikes: Dictionary = battle.view._rig_view._strikes
		if strikes.has(attacker):
			var strike: Array = strikes[attacker]
			fixed = fixed and Vector2(strike[0]).is_equal_approx(TARGET)
			if not started and dodge:
				sim.native.add_hazard({"shape": "circle", "center": TARGET, "radius": 0.3,
					"t0": sim.tick + 1, "t1": sim.tick + 2, "push": Vector2(0, 30)})
			started = true
			if float(strike[1]) >= 0.22 and middle.is_empty():
				middle = _drawn_spear(battle.view, sim, attacker, float(strike[1]))
			if float(strike[1]) >= 0.32 and sample.is_empty():
				sample = _drawn_spear(battle.view, sim, attacker, float(strike[1]))
		for event: Dictionary in sim.events:
			if event.type == "hit" and event.from == attacker and event.to == victim:
				hit_count += 1
		if started and not strikes.has(attacker):
			break
	var label := "横移動" if dodge else "静止"
	_check(started and fixed, label + "：描画側に届く狙いが最初の位置で固定")
	_check(middle.get("drawn", false) and sample.get("drawn", false)
		and Vector2(middle.tip).distance_to(Vector2(sample.tip)) > 1.0,
		label + "：保存した曲線の途中と最大まで伸びた槍の位置が描画バッファにある")
	var distance: float = sim.pos[victim].distance_to(TARGET)
	if dodge:
		_check(distance > 0.2 and sim.pos[victim].distance_to(sim.pos[attacker]) < 4.0,
			"対象は判定円から出るが射程内にいる")
		_check(hit_count == 0 and is_equal_approx(sim.hp[victim], start_hp), "横移動すると空振り")
	else:
		_check(is_zero_approx(distance) and hit_count == 1 and sim.hp[victim] < start_hp, "静止すると一度命中")
	print("%s：固定点=%s、対象=%s、命中=%d、体力=%.1f→%.1f、槍の途中=%s、槍の伸び切り=%s" %
		[label, TARGET, sim.pos[victim], hit_count, start_hp, sim.hp[victim], middle, sample])
	battle.queue_free()
	await process_frame
	await process_frame


func _drawn_spear(view, sim, unit: int, elapsed: float) -> Dictionary:
	var rig: Dictionary = sim.motion_rigs[sim.utype[unit]]
	var spear: Dictionary = rig.data.clips.spear.spear
	var direction: Vector2 = sim.facing[unit]
	var mirror := RigView.pose_mirror(direction)
	var foot: Vector2 = view.foot_of(unit)
	var screen: Vector2 = view.world(TARGET.x, TARGET.y, view.renderer.ground_at(TARGET.x, TARGET.y))
	var locked := Vector2((screen.x - foot.x) * mirror, screen.y - foot.y + float(spear.to[1]))
	var pose := Rig.sample(rig.data, "spear", elapsed, RigView.pose_facing(direction), locked)
	var result := {"drawn": false, "t": elapsed}
	if not pose.has("spear"):
		return result
	result.tip = pose.spear.tip
	for part: Dictionary in pose.parts:
		if part.id != spear.part:
			continue
		var transform: Transform2D = part.transform
		var corner: Vector2 = transform * -Vector2(part.pivot)
		var top_left := foot + Vector2(corner.x * mirror, corner.y)
		var size := Image.load_from_file(Rig.image_path(rig.path, part.image)).get_size()
		var x_axis := Vector2(transform.x.x * mirror, transform.x.y) * size.x
		var y_axis := Vector2(transform.y.x * mirror, transform.y.y) * size.y
		var multimesh: MultiMesh = view._sprites.multimesh
		for i in multimesh.instance_count:
			var drawn := multimesh.get_instance_transform_2d(i)
			if drawn.origin.distance_to(top_left) < 0.5 and drawn.x.distance_to(x_axis) < 0.5 \
					and drawn.y.distance_to(y_axis) < 0.5:
				result.drawn = true
				break
	return result


func _clear_folder(folder: String) -> void:
	for child in DirAccess.get_directories_at(folder):
		_clear_folder(folder.path_join(child))
	for file in DirAccess.get_files_at(folder):
		DirAccess.remove_absolute(folder.path_join(file))
	DirAccess.remove_absolute(folder)
