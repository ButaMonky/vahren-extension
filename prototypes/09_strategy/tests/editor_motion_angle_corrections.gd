# 袖の角度補正を編集し、移設した作品を通常戦闘で描く。
extends SceneTree

const Model := preload("res://tests/check_motion_angle_corrections.gd")
const Rig := preload("res://scripts/motion_rig.gd")
const Maker := preload("res://scripts/editor/motion_maker.gd")
const Loader := preload("res://scripts/data_loader.gd")
const Skill := preload("res://scripts/combat_skill.gd")
const CUFF := Color("#ec4ec6")
const FAR := Color("#40c6ee")
const SLEEVE := Color("#ffbd43")
const FLASH_OFFSET := Vector2(3, -4)

var _ok := 0
var _ng := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	root.borderless = true
	root.size = Vector2i(1920, 1080)
	var temp := "user://angle-corrections-%s/" % Time.get_ticks_usec()
	var art := temp + "art/"
	var work := temp + "work/"
	DirAccess.make_dir_recursive_absolute(art)
	DirAccess.make_dir_recursive_absolute(work)
	_make_png(art + "cuff.png", Vector2i(8, 8), Rect2i(0, 0, 8, 8), CUFF)
	_make_png(art + "far.png", Vector2i(16, 18), Rect2i(0, 0, 16, 18), FAR)
	_make_png(art + "sleeve.png", Vector2i(32, 32), Rect2i(4, 4, 5, 5), SLEEVE)
	var initial := Model.specimen()
	initial.parts[0].erase("angle_correction")
	initial.parts[1].mesh_topology.vertices[0].erase("angle_correction")
	var source := art + "motion.json"
	_check(Rig.save_file(source, initial) == OK, "補正が入っていない袖の作品を用意する")
	var path := await _author(source, work + "motion.json", temp + "receiver/")
	if not path.is_empty():
		await _battle(path, initial)
	_remove_folder(temp)
	print("袖の角度補正　成功 %d、失敗 %d" % [_ok, _ng])
	quit(int(_ng > 0))


func _author(source: String, output: String, receiver: String) -> String:
	var editor = load("res://scenes/editor.tscn").instantiate()
	root.add_child(editor)
	await process_frame
	editor.set_mode("motion_maker")
	var maker: Maker = editor.motion_maker
	maker._load_draft(source)
	var tabs := maker.find_child("MotionPartTabs", true, false) as TabContainer
	tabs.current_tab = 1
	var list := maker.find_child("MotionPartList", true, false) as ItemList
	_select_part(list, "cuff")
	if not _check(_press(maker, "MotionAngleEdit"), "画像の前後から画像全体の角度曲線を開く"):
		editor.free()
		return ""
	await process_frame
	var whole := maker.find_child("MotionAngleCorrectionDialog", true, false) as ConfirmationDialog
	if not _check(whole != null and whole.visible, "画像全体のずれと局所角度を数値で入力できる"):
		editor.free()
		return ""
	_choose(whole, "MotionAngleDriver", "elbow")
	var enabled := whole.find_child("MotionAngleEnabled", true, false) as CheckButton
	enabled.button_pressed = true
	var end := whole.find_child("MotionAngleKey1", true, false) as SpinBox
	end.value = 0
	_check(whole.get_ok_button().disabled, "同じ角度がある曲線は適用できない")
	end.value = 90
	(whole.find_child("MotionAngleOffset1_0", true, false) as SpinBox).value = 32
	_choose(whole, "MotionAngleEase0", "in")
	whole.get_ok_button().pressed.emit()
	await process_frame
	_check(maker._undo.size() == 1 and maker.draft.parts[0].angle_correction.bone == "elbow",
		"選んだ骨とパーツ全体の曲線を一回分の編集にする")
	_select_part(list, "sleeve")
	_choose(maker, "MotionAngleTarget", "0")
	_press(maker, "MotionAngleEdit")
	await process_frame
	var vertex := maker.find_child("MotionAngleCorrectionDialog", true, false) as ConfirmationDialog
	if not _check(vertex != null and vertex.title.ends_with("1"), "袖の任意メッシュから頂点1を選ぶ"):
		editor.free()
		return ""
	_choose(vertex, "MotionAngleDriver", "elbow")
	(vertex.find_child("MotionAngleEnabled", true, false) as CheckButton).button_pressed = true
	(vertex.find_child("MotionAngleOffset1_1", true, false) as SpinBox).value = -50
	_choose(vertex, "MotionAngleEase0", "in")
	vertex.get_ok_button().pressed.emit()
	await process_frame
	var updated := maker.draft.duplicate(true)
	_check(maker._undo.size() == 2 and maker.draft.parts[1].mesh_topology.vertices[0].angle_correction.keys[1][1][1] == -0.5,
		"頂点の縦ずれ50%を画像に対する割合で保存する")
	maker.undo()
	_check(not maker.draft.parts[1].mesh_topology.vertices[0].has("angle_correction")
		and maker.draft.parts[0].has("angle_correction"), "Undo 1回で頂点だけを戻す")
	maker.redo()
	_check(maker.draft == updated, "Redo で頂点の曲線を戻す")
	_press(maker, "MotionAngleEdit")
	await process_frame
	var canceled := maker.find_child("MotionAngleCorrectionDialog", true, false) as ConfirmationDialog
	if canceled != null:
		(canceled.find_child("MotionAngleOffset1_1", true, false) as SpinBox).value = 12
		canceled.canceled.emit()
	await process_frame
	_check(maker.draft == updated and maker._undo.size() == 2, "キャンセルは数値も履歴も変更しない")

	_choose(maker, "MotionEditPhase", "motion")
	_select_part(list, "sleeve")
	_choose(maker, "MotionAngleTarget", "0")
	await process_frame
	_drag_time(maker._timeline, 0.0, 0.5)
	var readout := maker.find_child("MotionAngleReadout", true, false) as Label
	_check(readout != null and readout.text.contains("45.0°") and readout.text.contains("90.0°"),
		"時間軸を45度まで動かすと読み取った角度と曲線範囲が分かる")
	var midpoint := Vector2(6, -30)
	_check(_near(await _studio_pixel(maker, midpoint), CUFF), "45度の途中で袖口の画像がイージング分だけ移る")
	_drag_time(maker._timeline, 0.5, 1.0)
	var stretched := Vector2(-14, -48)
	_check(_near(await _studio_pixel(maker, Vector2(32, -30)), CUFF)
		and _near(await _studio_pixel(maker, stretched), SLEEVE), "90度では袖口と選んだ頂点の布を実画素で確認できる")
	var toggle := maker.find_child("MotionAnglePreview", true, false) as CheckButton
	toggle.button_pressed = false
	_check(not _near(await _studio_pixel(maker, stretched), SLEEVE) and maker.draft == updated
		and maker.current_pose().parts[0].transform.origin == Vector2(0, -30),
		"下見のスイッチで同じ時刻の補正前を比較し、データと履歴を保つ")
	toggle.button_pressed = true
	_drag_time(maker._timeline, 1.0, 0.5)
	_check(_near(await _studio_pixel(maker, midpoint), CUFF), "逆にドラッグすると同じ45度の画素に戻る")
	_drag_time(maker._timeline, 0.5, 1.0)
	maker._change_facing("far")
	_check(_near(await _studio_pixel(maker, Vector2(32, -30)), FAR),
		"奥向きでも独自の支点を持つ袖口が同じ角度の補正を受ける")
	maker._change_facing("near")
	await _verify_seam(maker, list)
	var capture := OS.get_environment("VAHREN_ANGLE_CORRECTIONS_CAPTURE")
	if not capture.is_empty():
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(capture)
	maker._save_to(output)
	_check(DirAccess.rename_absolute(output.get_base_dir(), receiver.trim_suffix("/")) == OK,
		"保存した作品とPNGのフォルダを新しい場所へ移す")
	var relocated := receiver + output.get_file()
	maker._load_draft(relocated)
	_check(maker.document_path == relocated
		and _near(await _studio_pixel_at(maker, 1.0, Vector2(32, -30)), CUFF)
		and _near(await _studio_pixel(maker, stretched), SLEEVE), "移設版を開き直して両方の補正を描く")
	editor.free()
	return relocated if FileAccess.file_exists(relocated) else ""


# 既存の局所キーだけを読み込んだ別の姿勢を使い、数値欄と画素を照合する。
func _verify_seam(maker: Maker, list: ItemList) -> void:
	var original := maker.draft
	var draft := original.duplicate(true)
	draft.bones[1].rotation = 30
	draft.clips.idle.tracks.elbow.rotation = [[0, 210.0]]
	draft.parts[0].angle_correction.keys = [[-180, [-24, 0], "linear"], [180, [24, 0], "linear"]]
	maker.draft = draft
	_select_part(list, "cuff")
	var angle := maker.find_child("MotionAngleReadout", true, false) as Label
	_check(angle != null and angle.text.contains("elbow  180.0°")
		and _near(await _studio_pixel(maker, Vector2(24, -30)), CUFF),
		"局所210°と基準30°の差を正の180°と表示し、その端の画像を描く")
	maker.draft = original
	_select_part(list, "sleeve")
	_choose(maker, "MotionAngleTarget", "0")


func _battle(path: String, initial: Dictionary) -> void:
	var map: Dictionary = Loader.load_json("res://data/maps/town_workshop.json")
	map.height.fill("08".repeat(int(map.size[0])))
	map.terrain.fill("g".repeat(int(map.size[0])))
	map.objects.clear()
	map.gimmicks.clear()
	var map_path := path.get_base_dir().path_join("map.json")
	var output := FileAccess.open(map_path, FileAccess.WRITE)
	output.store_string(JSON.stringify(map))
	output.close()
	var stage: Dictionary = Loader.load_json("res://data/stage_motion.json")
	stage.map = map_path
	stage._seed = 919
	var skill := Skill.homing_shot("袖の補正と発射点")
	skill.reach = 8.0
	skill.projectile_muzzle = {"bone":"muzzle", "offset_x":FLASH_OFFSET.x, "offset_y":FLASH_OFFSET.y}
	var caster: Dictionary = Loader.load_json("res://data/units.json").archer.duplicate(true)
	caster.cooldown = 1.0
	stage.unit_defs = {"angle_archer":caster}
	stage.squads = [
		{"team":0, "leader":"angle_archer", "leader_motion":path, "leader_skill":skill,
			"x":6.5, "y":8.5, "facing":[1,0], "hold":true, "troops":[]},
		{"team":1, "leader":"archer", "leader_motion":path,
			"x":12.5, "y":9.5, "facing":[-1,0], "hold":true, "troops":[]},
	]
	var bridge := root.get_node("Bridge")
	bridge.battle_request = {"stage":stage}
	var game = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(game)
	bridge.battle_request.clear()
	game.paused = true
	game.set_process(false)
	var view = game.view
	var sim = game.sim
	if not _check(sim != null and sim.n == 2 and view._muzzle_layer != null, "移設版を割り当てた通常戦闘を開く"):
		game.free()
		return
	sim.set_auto(0, false)
	sim.set_auto(1, false)
	var near: Vector2 = view.foot_of(0)
	var far: Vector2 = view.foot_of(1)
	game.camera.position = (near + far) / 2.0 - Vector2(0, 25)
	game.camera.zoom = Vector2.ONE * 4.0
	game.camera.force_update_scroll()
	view.cull_rect = Rect2(game.camera.position - Vector2(500, 400), Vector2(1000, 800))
	game.hud.hide()
	game.minimap.hide()
	view.advance(0.0)
	var cam: Transform2D = view.get_canvas_transform()
	_check(_near(await _pixel(cam * (near + Vector2(0, -30))), CUFF), "通常戦闘の基準角度では補正のずれがない")
	view.advance(0.5)
	_check(_near(await _pixel(cam * (near + Vector2(6, -30))), CUFF), "通常戦闘の45度も同じイージングを描く")
	view.advance(0.5)
	_check(_near(await _pixel(cam * (near + Vector2(32, -30))), CUFF)
		and _near(await _pixel(cam * (near + Vector2(-14, -48))), SLEEVE)
		and _near(await _pixel(cam * (far + Vector2(-32, -30))), FAR),
		"通常戦闘の90度で手前・奥の袖口と、曲げた袖の頂点を描く")
	sim.order_attack(0, 1)
	var observed := false
	for tick in 120:
		sim.step()
		view.on_step()
		view.advance(sim.dt)
		var launches: PackedFloat32Array = sim.native.get_projectile_launches()
		for i in range(0, launches.size(), 6):
			if int(launches[i]) != 0:
				continue
			var flashes: Array = view._muzzle_layer.flashes
			if flashes.is_empty():
				continue
			var flash: Dictionary = flashes.back()
			var state: Dictionary = view._rig_view._states[0]
			var pose := Rig.sample_locomotion(initial, state.time, flash.facing, state.walk_weight)
			var expected: Vector2 = pose.bones.muzzle * FLASH_OFFSET
			if flash.direction.x < flash.direction.y:
				expected.x *= -1
			observed = true
			var point: Vector2 = flash.ground_point + expected
			_check(flash.found_bone and Vector2(flash.bone_point).is_equal_approx(point)
				and _near(await _pixel(cam * point), Color.WHITE), "実発射の光は元作品と同じ骨の位置に出る")
			break
		if observed:
			break
	_check(observed, "補正がある作品を使って実発射した")
	for player: AudioStreamPlayer in game.find_children("*", "AudioStreamPlayer", true, false):
		player.stop()
		player.stream = null
	await create_timer(0.2).timeout
	game.free()


func _drag_time(timeline: Control, from: float, to: float) -> void:
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = true
	press.position = Vector2(timeline._x(from), 10)
	timeline._gui_input(press)
	var drag := InputEventMouseMotion.new()
	drag.position = Vector2(timeline._x(to), 10)
	drag.button_mask = MOUSE_BUTTON_MASK_LEFT
	timeline._gui_input(drag)
	press.position = drag.position
	press.pressed = false
	timeline._gui_input(press)


func _studio_pixel_at(maker: Maker, seconds: float, point: Vector2) -> Color:
	maker.seek(seconds)
	return await _studio_pixel(maker, point)


func _studio_pixel(maker: Maker, point: Vector2) -> Color:
	var canvas: Control = maker._canvas
	return await _pixel(canvas.get_global_transform_with_canvas() * canvas._view() * point)


func _pixel(point: Vector2) -> Color:
	await process_frame
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	var scale := Vector2(image.get_size()) / root.get_visible_rect().size
	var where := Vector2i(point * scale)
	return image.get_pixelv(where) if Rect2i(Vector2i.ZERO, image.get_size()).has_point(where) else Color.TRANSPARENT


func _near(a: Color, b: Color) -> bool:
	return Vector3(a.r - b.r, a.g - b.g, a.b - b.b).length() < 0.14


func _choose(parent: Node, control: String, id: String) -> void:
	var field := parent.find_child(control, true, false) as OptionButton
	if field == null:
		return
	for row in field.item_count:
		if field.get_item_metadata(row) == id:
			field.select(row)
			field.item_selected.emit(row)
			return


func _select_part(list: ItemList, id: String) -> void:
	list.deselect_all()
	for row in list.item_count:
		if list.get_item_metadata(row) == id:
			list.select(row)
			list.multi_selected.emit(row, true)
			return


func _press(parent: Node, id: String) -> bool:
	var button := parent.find_child(id, true, false) as Button
	if button == null or button.disabled:
		return false
	button.pressed.emit()
	return true


func _make_png(path: String, size: Vector2i, surface: Rect2i, ink: Color) -> void:
	var image := Image.create_empty(size.x, size.y, false, Image.FORMAT_RGBA8)
	image.fill_rect(surface, ink)
	image.save_png(path)


func _remove_folder(folder: String) -> void:
	for child in DirAccess.get_directories_at(folder):
		_remove_folder(folder.path_join(child))
	for file in DirAccess.get_files_at(folder):
		DirAccess.remove_absolute(folder.path_join(file))
	DirAccess.remove_absolute(folder)


func _check(condition: bool, description: String) -> bool:
	if condition:
		_ok += 1
		print("OK  ", description)
	else:
		_ng += 1
		print("NG  ", description)
	return condition
