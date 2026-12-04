# 骨と位置を画面で決め、制作した発射演出を通常戦闘で確かめる。
extends SceneTree

const Editor := preload("res://scripts/strategy/strategy_map_editor.gd")
const Loader := preload("res://scripts/data_loader.gd")
const Skill := preload("res://scripts/combat_skill.gd")
const Rig := preload("res://scripts/motion_rig.gd")
const RIG_TYPE := "muzzle_test_archer"
const BONE := "nozzle"
const OFFSET := Vector2(4.0, -3.0)

var passed := 0
var failed := 0
var folder: String
var rig_path: String


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.size = Vector2i(1920, 1080)
	folder = "user://muzzle-%d/" % Time.get_ticks_usec()
	rig_path = ProjectSettings.globalize_path(folder + "motion.json")
	if not _check(_fixture(), "手前・奥の絵と骨を持つ試験素材を作る"):
		_finish()
		return
	var editor := Editor.new()
	editor.initial_data = Loader.load_json("res://data/strategy/city_workshop.json")
	editor.initial_data.persons[0].leader_motion = rig_path
	root.add_child(editor)
	if not _check(_press(editor, "技を作る…"), "技を作る画面を開く"):
		_finish()
		return
	var dialog := editor.get_child(editor.get_child_count() - 1) as AcceptDialog
	for label: String in ["追尾弾を追加", "跳ね返る弾を追加", "連鎖弾を追加", "貫通弾を追加"]:
		if not _check(_press(dialog, label), label):
			_finish()
			return
		var optional := _control(dialog, "SkillMuzzleEnabled") as CheckButton
		if not _check(optional != null and not optional.button_pressed,
				label + "：指定するまでは通常の発射"):
			_finish()
			return
	var id: String = dialog._active
	var skill: Dictionary = editor.doc.data.battle_skills[id]
	var toggle := _control(dialog, "SkillMuzzleEnabled") as CheckButton
	toggle.button_pressed = true
	var bones := _control(dialog, "SkillMuzzleBoneChoices") as OptionButton
	var bone := _control(dialog, "SkillMuzzleBone") as LineEdit
	var x := _control(dialog, "SkillMuzzleOffsetX") as SpinBox
	var y := _control(dialog, "SkillMuzzleOffsetY") as SpinBox
	var preview := _control(dialog, "SkillMuzzlePreview")
	if not _check(bones != null and bone != null and x != null and y != null and preview != null,
			"骨一覧・IDと左右上下のずれ・発射位置の下見がある"):
		_finish()
		return
	if not _check(_choose(bones, BONE), "選んだ人材の専用リグから発射の骨を選べる"):
		_finish()
		return
	x.value = OFFSET.x
	y.value = OFFSET.y
	_check(bone.text == BONE and is_equal_approx(x.min_value, -128.0) and is_equal_approx(y.max_value, 128.0)
		and skill.projectile_muzzle == {"bone": BONE, "offset_x": OFFSET.x, "offset_y": OFFSET.y},
		"ずれは骨の座標で保存され、入力範囲は±128画素")
	var example: Dictionary = preview.call("muzzle_sample")
	var expected := Rig.sample(Rig.load_file(rig_path), "idle", 0.0).bones[BONE] as Transform2D
	_check(example.found and Vector2(example.point).is_equal_approx(expected * OFFSET),
		"下見は骨の向きをかけた発射位置を返す")
	dialog._people.select(1)
	dialog._people.item_selected.emit(1)
	var unavailable: Dictionary = preview.call("muzzle_sample")
	_check(not unavailable.found and unavailable.point == Vector2(0, -9)
		and skill.projectile_muzzle.bone == BONE, "別の人材に切り替えると通常位置が出て指定は残る")
	dialog._people.select(0)
	dialog._people.item_selected.emit(0)
	var time := _control(dialog, "SkillPreviewTime") as HSlider
	time.value = 0.4
	var moved: Dictionary = preview.call("muzzle_sample")
	time.value = 0.0
	_check(preview.call("muzzle_sample").point == example.point and moved.point != example.point,
		"実際の骨の動きを追い、再生位置を戻せば下見も戻る")
	toggle.button_pressed = false
	_check(not preview.is_visible_in_tree() and not skill.has("projectile_muzzle"), "無効にすると通常の発射に戻る")
	toggle.button_pressed = true
	_check(skill.projectile_muzzle.bone == BONE and is_equal_approx(x.value, OFFSET.x),
		"編集中は再び有効にしても骨とずれを保つ")
	var invalid := skill.duplicate(true)
	invalid.projectile_muzzle.offset_x = 128.01
	_check(not Skill.valid(invalid), "範囲を越えるずれを拒む")
	_check(_press(dialog, "選んだ人材に割り当てる"), "作った技を人材に付ける")
	var path := folder + "scenario.json"
	var reopened := Editor.Document.new()
	var saved := editor.doc.save(path) == OK and reopened.open(path) == OK
	if not _check(saved and reopened.data.persons[0].battle_skill == id
			and reopened.data.battle_skills[id].projectile_muzzle == skill.projectile_muzzle,
			"保存した骨と位置、技の割り当てを開き直せる"):
		_finish()
		return
	var capture := OS.get_environment("VAHREN_MUZZLE_EDITOR_CAPTURE")
	if not capture.is_empty() and DisplayServer.get_name() != "headless":
		await process_frame
		await RenderingServer.frame_post_draw
		_check(dialog.get_texture().get_image().save_png(capture) == OK, "発射位置を設定する画面を写す")
	editor.queue_free()
	await process_frame
	if "--author-only" not in OS.get_cmdline_user_args():
		await _battle(reopened.data.battle_skills[id])
	_finish()


# 足場に高さがある通常戦闘で、手前と奥に撃つ二人の発射演出を確かめる。
func _battle(skill: Dictionary) -> void:
	var stage: Dictionary = Loader.load_json("res://data/stage_motion.json")
	stage.map = ProjectSettings.globalize_path(folder + "map.json")
	stage._seed = randi() & 0x7fffffff
	var archer: Dictionary = Loader.load_json("res://data/units.json").archer.duplicate(true)
	archer.cooldown = 20.0
	stage.unit_defs = {RIG_TYPE: archer}
	for squad: Dictionary in stage.squads:
		squad.leader = RIG_TYPE
		squad.leader_motion = rig_path
		squad.leader_skill = skill
		squad.hold = true
	var bridge := root.get_node("Bridge")
	bridge.battle_request = {"stage": stage}
	if not _check(change_scene_to_file("res://scenes/main.tscn") == OK, "通常の戦闘画面へ進む"):
		bridge.battle_request.clear()
		return
	await scene_changed
	bridge.battle_request.clear()
	var game := current_scene
	game.paused = true
	var sim = game.sim
	if _check(sim != null and sim.native.has_method("get_projectile_launches") and game.view._muzzle_layer != null,
			"通常戦闘で弾の発射が演出へ届く"):
		sim.set_auto(0, false)
		sim.set_auto(1, false)
		var launches := {}
		var flashes := {}
		var capture := OS.get_environment("VAHREN_MUZZLE_BATTLE_CAPTURE")
		for step in 800:
			sim.step()
			game.view.on_step()
			game.view._rig_view.update(game.view, 0.0)
			game.view._muzzle_layer.attach_new()
			var raw: PackedFloat32Array = sim.native.get_projectile_launches()
			for index in range(0, raw.size(), 6):
				launches[int(raw[index])] = Vector2(raw[index + 2], raw[index + 3])
			for flash: Dictionary in game.view._muzzle_layer.flashes:
				flashes[flash.source] = flash.duplicate()
			if flashes.size() >= 2 and launches.size() >= 2:
				break
		_check(launches.size() == 2 and flashes.size() == 2, "双方の実発射を二つの点として描く")
		if flashes.size() == 2:
			var facing := {}
			var position_ok := true
			var motion := Rig.load_file(rig_path)
			for flash: Dictionary in flashes.values():
				facing[flash.facing] = true
				var unit: int = flash.source
				var tile: Vector2 = launches[unit]
				var height: float = game.view.renderer.ground_at(tile.x, tile.y)
				var projected: Vector2 = game.view.world(tile.x, tile.y, height)
				var shift := Vector2(flash.bone_point) - Vector2(flash.ground_point)
				var heading: Vector2 = flash.direction
				var mirror: float = -1.0 if heading.x < heading.y else 1.0
				var transform: Transform2D = Rig.sample(motion, "idle", 0.0, flash.facing).bones[BONE]
				var local: Vector2 = transform * OFFSET
				position_ok = position_ok and height > 0 and flash.found_bone \
					and Vector2(flash.ground_point).is_equal_approx(projected) \
					and shift.is_equal_approx(Vector2(local.x * mirror, local.y))
			_check(facing.has("near") and facing.has("far") and position_ok,
				"高さのある発射点が、手前向きと奥向きで骨の位置に合う")
			if not capture.is_empty() and DisplayServer.get_name() != "headless":
				await process_frame
				await RenderingServer.frame_post_draw
				_check(root.get_texture().get_image().save_png(capture) == OK, "戦闘で発射する画面を写す")
	game.set_process(false)
	for player: AudioStreamPlayer in game.find_children("*", "AudioStreamPlayer", true, false):
		player.stop()
		player.stream = null
	await create_timer(0.2).timeout
	game.queue_free()
	await process_frame


# 既存の画像をコピーせず、単色の試験用PNGと動く発射口を作る。
func _fixture() -> bool:
	if DirAccess.make_dir_recursive_absolute(folder) != OK:
		return false
	for art: Array in [["near.png", Color("#e5ab50")], ["far.png", Color("#71bad5")]]:
		var image := Image.create_empty(18, 29, false, Image.FORMAT_RGBA8)
		image.fill(art[1])
		if image.save_png(folder + art[0]) != OK:
			return false
	if Rig.save_file(rig_path, {"format": "vahren-motion", "version": 1, "name": "発射の試作",
		"bones": [{"id": "body", "name": "胴"}, {"id": BONE, "name": "発射口", "parent": "body", "x": 19, "y": -25, "rotation": 15}],
		"parts": [{"id": "figure", "bone": "body", "image": "near.png", "image_far": "far.png", "pivot": [9, 29]}],
		"clips": {"idle": {"duration": 1.0, "loop": true,
			"tracks": {BONE: {"y": [[0, -25], [0.5, -36], [1, -25]]}}}}}) != OK:
		return false
	var map: Dictionary = Loader.load_json("res://data/maps/town_workshop.json")
	map.height.fill("08".repeat(int(map.size[0])))
	map.objects.clear()
	map.gimmicks.clear()
	var file := FileAccess.open(folder + "map.json", FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(JSON.stringify(map))
	var result := file.get_error()
	file.close()
	return result == OK


func _control(parent: Node, control_name: String) -> Control:
	return parent.find_child(control_name, true, false) as Control


func _choose(options: OptionButton, key: String) -> bool:
	for index in options.item_count:
		if options.get_item_metadata(index) == key:
			options.select(index)
			options.item_selected.emit(index)
			return true
	return false


func _press(parent: Node, label: String) -> bool:
	for button in parent.find_children("*", "Button", true, false):
		if button.text == label:
			button.pressed.emit()
			return true
	return preload("res://tests/strategy_menu_test_input.gd").press_item(parent, label)


func _check(ok: bool, label: String) -> bool:
	if ok:
		passed += 1
	else:
		failed += 1
		print("NG: " + label)
	return ok


func _finish() -> void:
	for file in ["near.png", "far.png", "motion.json", "map.json", "scenario.json"]:
		DirAccess.remove_absolute(folder + file)
	DirAccess.remove_absolute(folder)
	print("発射演出の骨の制作　成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed != 0))
