# 動きの複製と骨の対応表を通し、元のキーと基準姿勢を保った移し替えを調べる。
extends SceneTree

const Rig := preload("res://scripts/motion_rig.gd")
const Maker := preload("res://scripts/editor/motion_maker.gd")
const Loader := preload("res://scripts/data_loader.gd")
const Skill := preload("res://scripts/combat_skill.gd")
const FOOT_INK := Color("#fd4fcb")
const FOOT_AT_REST := Vector2(0, -2)
const MUZZLE_PIXEL := Vector2(14, -7)
const SOURCE := "res://scripts/editor/motion_clip_retarget.gd"
const LINKS := {"hip":"base", "arm":"wrist", "leg":"shin"}

var _ok := 0
var _ng := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if not _check(FileAccess.file_exists(SOURCE), "対応を指定して歩きを移せる"):
		_finish()
		return
	_model(load(SOURCE))
	if DisplayServer.get_name() != "headless":
		await _author()
	_finish()


func _model(retarget: Variant) -> void:
	var source := _source()
	var destination := _destination()
	var before := source.duplicate(true)
	var original := destination.duplicate(true)
	var result: Dictionary = retarget.build(source, "walk", destination, LINKS)
	if not _check(result.problem.is_empty() and not result.clip.is_empty(), "基準の異なる腕と脚の歩きを作る"):
		print(result.problem)
		return
	_check(source == before and destination == original, "元と移し先を計算処理から変更しない")
	_check(result.clip.duration == 1.0 and result.clip.loop == false
		and result.clip.tracks.wrist.rotation[0][2] == "curve"
		and result.clip.tracks.wrist.rotation[0][3] == source.clips.walk.tracks.arm.rotation[0][3],
		"時間とベジェの持ち手を維持する")
	destination.clips["walk"] = result.clip
	var equal := true
	for time in [0.0, 0.25, 0.6, 1.0, 0.25]:
		var old: Dictionary = Rig.sample(source, "walk", time).bones
		var origin: Dictionary = Rig.sample(source, "", 0.0).bones
		var current: Dictionary = Rig.sample(destination, "walk", time).bones
		var rest: Dictionary = Rig.sample(destination, "", 0.0).bones
		for id: String in ["arm", "leg"]:
			var next: Transform2D = rest[LINKS[id]] * (origin[id] as Transform2D).affine_inverse() * old[id]
			equal = equal and next.is_equal_approx(current[LINKS[id]])
	_check(equal, "移し先の基準姿勢に対する相対変形が両端・途中・巻き戻しで一致する")
	_check(result.clip.tracks.shin.has("x") and result.clip.tracks.shin.has("y"),
		"基準角度が違う時は1本の位置キーを両軸へ移す")
	var missing := LINKS.duplicate()
	missing.erase("leg")
	_check(retarget.build(source, "walk", destination, missing).problem.contains("未割当"),
		"未割当の骨を報告する")
	missing = LINKS.duplicate()
	missing.erase("hip")
	_check(retarget.build(source, "walk", destination, missing).problem.contains("hip"),
		"親の対応も未割当と表示する")
	var duplicate := LINKS.duplicate()
	duplicate.leg = "wrist"
	_check(retarget.build(source, "walk", destination, duplicate).problem.contains("重複"),
		"移し先の骨が重複する対応を拒否する")
	var wrong_parent := destination.duplicate(true)
	wrong_parent.bones[2].parent = "wrist"
	_check(retarget.build(source, "walk", wrong_parent, LINKS).problem.contains("親"),
		"対応する親が違う骨を拒否する")
	var uneven := destination.duplicate(true)
	uneven.bones[2].scale_x = 2
	_check(retarget.build(source, "walk", uneven, LINKS).problem.contains("拡縮"),
		"異なる倍率から生じるせん断を拒否する")
	uneven.bones[2].scale_x = -1
	_check(retarget.build(source, "walk", uneven, LINKS).problem.contains("反転"),
		"反転した基準の骨を理由付きで拒否する")
	var separate := source.duplicate(true)
	separate.clips.walk.tracks.leg["x"] = [[0.0, 0.0, "step"], [1.0, 2.0]]
	_check(retarget.build(separate, "walk", destination, LINKS).problem.contains("補間"),
		"別々に補間する位置軸を混ぜる変換は理由を出して止める")
	var quarter := destination.duplicate(true)
	quarter.bones[2].rotation = 90
	_check(retarget.build(separate, "walk", quarter, LINKS).problem.is_empty(),
		"90度だけ違う軸は独立した補間のまま入れ替える")
	separate.clips.walk.tracks.leg["x"][0][2] = "in"
	_check(retarget.build(separate, "walk", destination, LINKS).problem.is_empty(),
		"同時刻・同補間の位置2軸を混ぜる")
	var spear := source.duplicate(true)
	spear.clips.walk.spear = {"bone":"arm", "from":[0,0], "to":[12,0],
		"hit_start":0.2, "hit_end":0.4, "keys":[[0,0], [1,1]]}
	_check(retarget.build(spear, "walk", destination, LINKS).problem.contains("槍"),
		"槍の部品や当たり時刻を勝手に移さない")


func _source() -> Dictionary:
	return {"format":"vahren-motion", "version":1, "name":"元の骨組み", "parts":[],
		"bones":[{"id":"hip"}, {"id":"arm", "parent":"hip", "x":4, "y":-20},
			{"id":"leg", "parent":"hip", "x":0, "y":12}],
		"clips":{"walk":{"duration":1.0, "loop":false, "tracks":{
			"arm":{"rotation":[[0.0, 0.0, "curve", [0.15, 0.2, 0.8, 0.85]], [1.0, 40.0]]},
			"leg":{"y":[[0.0, 12.0, "in"], [1.0, 8.0]]}}}}}


func _destination() -> Dictionary:
	return {"format":"vahren-motion", "version":1, "name":"移し先の骨組み", "parts":[],
		"bones":[{"id":"base"}, {"id":"wrist", "parent":"base", "x":8, "y":-36, "rotation":-25},
			{"id":"shin", "parent":"base", "x":2, "y":24, "rotation":30}],
		"clips":{"idle":{"duration":1.0, "loop":false, "blend_seconds":0.8, "tracks":{
			"wrist":{"rotation":[[0.0, -25.0, "out"], [1.0, -10.0]]}}},
			"walk":{"duration":2.0, "tracks":{}}}}


# 作者画面の実際のボタン、ファイル選択と対応表を通す。
func _author() -> void:
	root.mode = Window.MODE_WINDOWED
	root.borderless = true
	root.size = Vector2i(1920, 1080)
	var folder := "user://motion-clip-reuse-%s/" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(folder)
	var from := folder + "from.json"
	var to := folder + "to.json"
	var destination := _destination()
	_write_battle_art(folder, destination)
	if not _check(Rig.save_file(from, _source()) == OK and Rig.save_file(to, destination) == OK,
			"別々の骨組みの2作品を用意する"):
		return
	var editor = load("res://scenes/editor.tscn").instantiate()
	root.add_child(editor)
	await process_frame
	editor.set_mode("motion_maker")
	await process_frame
	var maker: Maker = editor.motion_maker
	maker._load_draft(to)
	maker._phase.select(1)
	maker._phase.item_selected.emit(1)
	if await _duplicate(maker):
		await _transfer(maker, from, to)
	editor.queue_free()
	await process_frame
	if _ng == 0:
		await _battle(folder, to)
	for file in DirAccess.get_files_at(folder):
		DirAccess.remove_absolute(folder + file)
	DirAccess.remove_absolute(folder)


func _duplicate(maker: Maker) -> bool:
	var original := maker.draft.duplicate(true)
	var old_clip := maker.current_clip().duplicate(true)
	var button := maker.find_child("MotionClipCopy", true, false) as Button
	if not _check(button != null and not button.disabled, "待機で複製を開く"):
		return false
	button.pressed.emit()
	var dialog := maker.get_node_or_null("MotionClipCopyDialog") as ConfirmationDialog
	if not _check(dialog != null, "複製に名前を入力できる"):
		return false
	var name_field := dialog.find_child("MotionClipCopyName", true, false) as LineEdit
	name_field.text = "walk"
	name_field.text_changed.emit(name_field.text)
	_check(dialog.get_ok_button().disabled and maker.draft == original, "名前の衝突を拒否する")
	name_field.text = "待機の差分"
	name_field.text_changed.emit(name_field.text)
	_check(not dialog.get_ok_button().disabled, "別名で複製できる")
	dialog.confirmed.emit()
	await process_frame
	_check(maker.clip_id == "待機の差分" and maker.current_clip() == old_clip
		and maker._undo.size() == 1, "コピーを選び、1回の履歴にする")

	var duration := maker.find_child("MotionClipDuration", true, false) as SpinBox
	duration.value = 1.5
	_check(maker.current_clip().duration == 1.5 and maker.draft.clips.idle == old_clip,
		"コピーを編集しても待機のキーと長さは変わらない")
	maker.undo()
	maker.undo()
	_check(maker.draft == original and maker.clip_id == "idle", "複製のUndoで名前と選択が元へ戻る")
	maker.redo()
	maker.redo()
	_choose(maker, "MotionClipChoice", "待機の差分")
	_check(maker.current_clip().duration == 1.5 and maker.draft.clips.idle == old_clip,
		"Redoで独立した動きと設定を戻せる")
	return _ng == 0


func _transfer(maker: Maker, source_path: String, target_path: String) -> void:
	var before := maker.draft.duplicate(true)
	var history := maker._undo.size()
	var import := maker.find_child("MotionClipImport", true, false) as Button
	import.pressed.emit()
	for dialog: FileDialog in maker.find_children("*", "FileDialog", false, false):
		dialog.file_selected.emit(ProjectSettings.globalize_path(source_path))
		break
	await process_frame
	var dialog := maker.get_node_or_null("MotionClipImportDialog") as ConfirmationDialog
	if not _check(dialog != null, "別作品をファイル選択から読み込む"):
		return
	var note := dialog.find_child("MotionRetargetStatus", true, false) as Label
	_check(dialog.get_ok_button().disabled and note.text.contains("未割当"), "対応を選ぶまでは書き込めない")
	_choose(dialog, "MotionRetargetBone_hip", "base")
	_choose(dialog, "MotionRetargetBone_arm", "wrist")
	_choose(dialog, "MotionRetargetBone_leg", "wrist")
	_check(dialog.get_ok_button().disabled and note.text.contains("重複")
		and maker.draft == before and maker._undo.size() == history,
		"2本を同じ骨に選んでも元の動きと履歴を保つ")
	_choose(dialog, "MotionRetargetBone_leg", "shin")
	var row := dialog.find_child("MotionRetargetBone_leg", true, false).get_parent()
	_check((row.get_child(2) as Label).text.contains("+30"), "脚の基準角度の差を対応表に表示する")
	_choose(dialog, "MotionRetargetDestination", "walk")
	_check(dialog.get_ok_button().disabled and note.text.contains("上書き"), "書き込み先の既存の歩きを明示的に選ぶ")
	var replace := dialog.find_child("MotionRetargetReplace", true, false) as CheckButton
	replace.button_pressed = true
	_check(not dialog.get_ok_button().disabled, "対応と書き込み先を指定して適用できる")
	var capture := OS.get_environment("VAHREN_MOTION_CLIP_REUSE_CAPTURE")
	if not capture.is_empty():
		await process_frame
		await RenderingServer.frame_post_draw
		dialog.get_texture().get_image().save_png(capture)
	dialog.confirmed.emit()
	await process_frame
	_check(maker.clip_id == "walk" and maker.draft.clips.walk != before.clips.walk
		and maker.draft.clips.idle == before.clips.idle and maker.draft.clips["待機の差分"] == before.clips["待機の差分"]
		and maker.draft.parts == before.parts and maker._undo.size() == history + 1,
		"適用の履歴は1回、移し先の歩きと選択だけを変える")
	maker.undo()
	_check(maker.draft == before, "Undoで歩きの上書きを戻す")
	maker.redo()
	maker._save_to(target_path)
	maker._load_draft(target_path)
	_check(maker.draft.clips.walk.tracks.has("wrist") and maker.draft.clips.walk.tracks.has("shin")
		and maker.draft.clips["待機の差分"].duration == 1.5
		and maker.draft.clips.idle.duration == 1.0,
		"保存して開き直しても歩きと複製した待機を選べる")
	_check(Rig.load_file(source_path).clips.walk.tracks.has("arm"), "元作品には元の骨で歩きを保存したまま")


func _choose(parent: Node, control_name: String, id: String) -> void:
	var control := parent.find_child(control_name, true, false) as OptionButton
	for i in control.item_count:
		if control.get_item_metadata(i) == id:
			control.select(i)
			control.item_selected.emit(i)
			return


# 休止時に足の真ん中が地面の2px上に来るよう、移し先の足の絵を組み立てる。
func _write_battle_art(folder: String, document: Dictionary) -> void:
	var foot := Image.create_empty(5, 5, false, Image.FORMAT_RGBA8)
	foot.fill(FOOT_INK)
	foot.save_png(folder + "foot.png")
	var stance: Transform2D = Rig.sample(document, "", 0.0).bones.shin
	var at := stance.affine_inverse() * FOOT_AT_REST
	document.parts.append({"id":"foot", "bone":"shin", "image":"foot.png", "x":at.x, "y":at.y, "pivot":[2.5, 2.5]})
	var body := Image.create_empty(8, 30, false, Image.FORMAT_RGBA8)
	body.fill(Color("#c7a974"))
	body.save_png(folder + "body.png")
	document.parts.append({"id":"body", "bone":"base", "image":"body.png", "x":3, "y":-6, "pivot":[4, 30]})


func _battle(folder: String, path: String) -> void:
	var map: Dictionary = Loader.load_json("res://data/maps/town_workshop.json")
	map.height.fill("08".repeat(int(map.size[0])))
	map.terrain.fill("g".repeat(int(map.size[0])))
	map.objects.clear()
	map.gimmicks.clear()
	var map_path := folder + "map.json"
	var writer := FileAccess.open(map_path, FileAccess.WRITE)
	if not _check(writer != null, "試験地図を書き出す"):
		return
	writer.store_string(JSON.stringify(map))
	writer.close()
	var stage: Dictionary = Loader.load_json("res://data/stage_motion.json")
	stage.map = map_path
	stage._seed = 919
	var skill := Skill.homing_shot("発射位置の比較")
	skill.reach = 3.2
	skill.projectile_muzzle = {"bone":"wrist", "offset_x":MUZZLE_PIXEL.x, "offset_y":MUZZLE_PIXEL.y}
	var caster: Dictionary = Loader.load_json("res://data/units.json").archer.duplicate(true)
	caster.cooldown = 2.0
	stage.unit_defs = {"transfer_archer":caster}
	stage.squads[0].leader = "transfer_archer"
	stage.squads[0].leader_motion = path
	stage.squads[0].leader_skill = skill
	stage.squads[1].x = 16.5
	stage.squads[1].hold = true
	var bridge := root.get_node("Bridge")
	bridge.battle_request = {"stage":stage}
	var game = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(game)
	bridge.battle_request.clear()
	game.paused = true
	game.set_process(false)
	var sim = game.sim
	var view = game.view
	if not _check(sim != null and view._muzzle_layer != null, "保存した動きと発射点を持つ通常戦闘を開く"):
		game.queue_free()
		await process_frame
		return
	sim.set_auto(0, false)
	sim.set_auto(1, false)
	var start: Vector2 = view.foot_of(0)
	game.camera.position = start + Vector2(60, -25)
	game.camera.zoom = Vector2.ONE * 5.0
	game.camera.force_update_scroll()
	view.cull_rect = Rect2(game.camera.position - Vector2(500, 400), Vector2(1000, 800))
	game.hud.hide()
	game.minimap.hide()
	view.advance(0.0)
	var rest := await _screen_pixel(view, start + FOOT_AT_REST)
	_check(_rgb_near(rest, FOOT_INK), "歩く前は描いた足が地面に接している")
	sim.order_move(0, Vector2(9.5, 13.5))

	var contact := false
	var shot := false
	for step in 160:
		sim.step()
		view.on_step()
		view.advance(sim.dt)
		var state: Dictionary = view._rig_view._states[0]
		var time: float = state.time
		var walk: float = state.walk_weight
		if not contact and time > 0.76 and walk > 0.98 and bool(state.walking):
			var rise := -4.0 * pow(minf(time, 1.0), 3.0)
			var offset := Vector2(0, rise).rotated(deg_to_rad(30.0))
			if sim.facing[0].x < sim.facing[0].y:
				offset.x *= -1.0
			var pixel := await _screen_pixel(view, view.foot_of(0) + FOOT_AT_REST + offset)
			contact = _rgb_near(pixel, FOOT_INK)
			if not contact:
				var rig: Dictionary = sim.motion_rigs[sim.utype[0]].data
				var pose := Rig.sample_locomotion(rig, time, "near", walk)
				print("足の画像の試験　時刻 %.3f、足元 %s、予想の足のずれ %s、描画の足 %s、画素 %s" % [
					time, view.foot_of(0), FOOT_AT_REST + offset, pose.parts[0].transform.origin, pixel])
			_check(contact and absf(offset.y) > 1.0, "移した脚が動いた刻みに、画面の足が計算した高さへ移る")
			if not contact:
				break
			sim.order_attack(0, 1)
		var actual: PackedFloat32Array = sim.native.get_projectile_launches()
		for i in range(0, actual.size(), 6):
			if shot or int(actual[i]) != 0:
				continue
			var events: Array = view._muzzle_layer.flashes
			if events.is_empty():
				continue
			var flash: Dictionary = events.back()
			var pose: Dictionary = Rig.local_pose(_source(), "walk", time).arm
			var idle: Dictionary = Rig.local_pose(_destination(), "idle", time).wrist
			var angle := lerp_angle(deg_to_rad(idle.rotation), deg_to_rad(-25.0 + pose.rotation), walk)
			var expected := Vector2(8, -36) + MUZZLE_PIXEL.rotated(angle)
			if flash.direction.x < flash.direction.y:
				expected.x *= -1.0
			var origin: Vector2 = flash.ground_point
			var precise: bool = Vector2(flash.bone_point).is_equal_approx(origin + expected)
			var ink := await _screen_pixel(view, origin + expected)
			shot = _check(walk > 0.0 and flash.found_bone and precise and _rgb_near(ink, Color.WHITE),
				"実発射の光が、移した歩きで動いている受け取り側の手の骨に付く")
			break
		if contact and shot:
			break
	_check(contact and shot, "同じ通常戦闘で歩行から骨の発射位置まで再現する")
	for player: AudioStreamPlayer in game.find_children("*", "AudioStreamPlayer", true, false):
		player.stop()
		player.stream = null
	await create_timer(0.2).timeout
	game.queue_free()
	await process_frame


func _screen_pixel(view: Node2D, world_at: Vector2) -> Color:
	await process_frame
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	var at := (view.get_canvas_transform() * world_at) * Vector2(image.get_size()) / root.get_visible_rect().size
	return image.get_pixelv(Vector2i(at))


func _rgb_near(a: Color, b: Color) -> bool:
	return Vector3(a.r - b.r, a.g - b.g, a.b - b.b).length() < 0.22


func _check(ok: bool, description: String) -> bool:
	if ok:
		_ok += 1
	else:
		_ng += 1
		print("NG: " + description)
	return ok


func _finish() -> void:
	print("動きの複製と移し替え　成功 %d、失敗 %d" % [_ok, _ng])
	quit(int(_ng > 0))
