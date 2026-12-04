# 一覧・絵・能力の欄を、戦略地図の兵種制作から確認する。
extends SceneTree

const World := preload("res://scripts/strategy/strategy_map_editor.gd")
const MotionRig := preload("res://scripts/motion_rig.gd")
const Loader := preload("res://scripts/data_loader.gd")
const RIG := "res://library/共通/motions/workshop_spearman/motion.json"

var passed := 0
var failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.size = Vector2i(1920, 1080)
	var map := World.new()
	map.initial_data = Loader.load_json("res://data/strategy/city_workshop.json")
	root.add_child(map)
	await process_frame
	map._open_unit_roster()
	var editor := map.get_child(map.get_child_count() - 1) as AcceptDialog
	await process_frame
	await process_frame
	var list := editor.find_child("UnitRosterKind", true, false) as ItemList
	if not _check(list != null and list.item_count > 1, "左に一覧から選べる兵種が並ぶ"):
		map.queue_free()
		await process_frame
		_finish()
		return
	var picture := editor.find_child("RosterPreviewArt", true, false) as Control
	var facing := editor.find_child("RosterPreviewFacing", true, false) as OptionButton
	var motion := editor.find_child("RosterPreviewMotion", true, false) as OptionButton
	var duplicate := editor.find_child("UnitRosterDuplicate", true, false) as Button
	var remove := editor.find_child("UnitRosterDelete", true, false) as Button
	var defaults := _row(list, "soldier")
	_pick(list, defaults)
	_check(picture != null and picture.has_visual() and facing.disabled and motion.disabled,
		"動きの指定がない兵種は既存の絵1枚を出す")
	_check(remove.disabled and remove.tooltip_text.contains("内蔵"), "消せない理由をボタンに表示する")
	duplicate.pressed.emit()
	var new_id: String = list.get_item_metadata(list.get_selected_items()[0])
	_check(new_id.begins_with("custom_"), "複製を一覧で選んだまま表示する")
	var hp := editor.find_child("UnitHp", true, false) as SpinBox
	var difference := editor.find_child("UnitHpDelta", true, false) as Label
	hp.value += 2
	_check(difference.text == "+2", "複製時の体力との差を更新する")
	var savename := "user://roster-workspace-%d.json" % Time.get_ticks_usec()
	var restored := World.Document.new()
	_check(map.doc.save(savename) == OK and restored.open(savename) == OK
		and restored.data.unit_defs[new_id].authoring_stat_reference.hp == hp.value - 2,
		"保存と再読込でも複製元の比較値を保持する")
	DirAccess.remove_absolute(savename)
	map.doc.data.unit_defs[new_id].motion = RIG
	_pick(list, defaults)
	_pick(list, _row(list, new_id))
	_check(picture.has_visual() and not facing.disabled and not motion.disabled and motion.item_count >= 3,
		"ボーンを持つ兵種は動きと向きを選べる")
	facing.select(1)
	facing.item_selected.emit(1)
	motion.select(1)
	motion.item_selected.emit(1)
	await process_frame
	_check(picture.facing == "far" and picture.clip == "walk" and not picture.sample_pose().parts.is_empty(),
		"奥向き・歩きの姿勢を再生する")
	var note := editor.find_child("RosterPreviewSources", true, false) as Label
	var replay := editor.find_child("RosterReplayMotion", true, false) as Button
	motion.select(4)
	motion.item_selected.emit(4)
	_check(motion.text == "倒れる（未設定）" and note.text.contains("すぐ表示が消えます")
		and picture._defeat_finished() and replay.disabled, "未設定の動きを選ぶと実戦でどう表示されるか分かる")
	motion.select(3)
	motion.item_selected.emit(3)
	_check(motion.text == "被弾（未設定）" and note.text.contains("それまでの動き") and replay.disabled,
		"被弾の動きが無い場合も、ほかのファイルの不足と区別できる")
	motion.select(1)
	motion.item_selected.emit(1)
	var rig_path := "user://roster-broken-far-%d.json" % Time.get_ticks_usec()
	var rig := MotionRig.load_file(RIG)
	for part: Dictionary in rig.parts:
		part.image = MotionRig.image_path(RIG, part.image)
		part.image_far = "missing-roster-far.png"
	_check(MotionRig.save_file(rig_path, rig) == OK, "奥向きの部品だけが無い試験用の動きを作る")
	map.doc.data.unit_defs[new_id].motion = rig_path
	_pick(list, defaults)
	_pick(list, _row(list, new_id))
	_check(note.text.contains("兵種の画像を表示") and note.tooltip_text.contains("missing-roster-far.png")
		and picture._uses_chip(picture.sample_pose()), "奥向きに欠けた画像の場所と兵種の絵への代替を示す")
	facing.select(0)
	facing.item_selected.emit(0)
	_check(not note.tooltip_text.contains("missing-roster-far.png") and not picture._uses_chip(picture.sample_pose()),
		"手前向きには欠落の警告を出さず、ボーンの絵を描く")
	map.doc.data.unit_defs[new_id].motion = "user://missing-roster-rig.json"
	_pick(list, defaults)
	_pick(list, _row(list, new_id))
	_check(note.text.contains("動きのファイルを読めません") and note.tooltip_text.contains("missing-roster-rig.json")
		and picture._uses_chip(picture.sample_pose()), "動きの未指定と、指定したファイルの欠落を区別する")
	map.doc.data.unit_defs[new_id].motion = rig_path
	_pick(list, defaults)
	_pick(list, _row(list, new_id))
	facing.select(1)
	facing.item_selected.emit(1)
	DirAccess.remove_absolute(rig_path)

	var ready_path := "user://roster-reactions-%d.json" % Time.get_ticks_usec()
	var ready_rig := MotionRig.load_file(RIG)
	for part: Dictionary in ready_rig.parts:
		for key in ["image", "image_far"]:
			if not String(part.get(key, "")).is_empty():
				part[key] = MotionRig.image_path(RIG, part[key])
	var bone: String = ready_rig.bones[0].id
	ready_rig.clips["hit"] = {"duration": 0.25, "loop": false, "tracks": {}}
	ready_rig.clips["hit"].tracks[bone] = {"rotation": [[0.0, -20.0], [0.25, 0.0]]}
	ready_rig.clips["defeat"] = {"duration": 0.4, "loop": false, "tracks": {}}
	ready_rig.clips["defeat"].tracks[bone] = {"rotation": [[0.0, 0.0], [0.4, -85.0]]}
	var problem := MotionRig.validate(ready_rig)
	if not _check(problem.is_empty() and MotionRig.save_file(ready_path, ready_rig) == OK,
			"被弾と倒れる動きを持つ試験用のファイルを作る " + problem):
		map.queue_free()
		await process_frame
		_finish()
		return
	map.doc.data.unit_defs[new_id].motion = ready_path
	_pick(list, defaults)
	_pick(list, _row(list, new_id))
	motion.select(3)
	motion.item_selected.emit(3)
	var first: Dictionary = picture.sample_pose()
	picture.seconds = 0.29
	_check(first.bones != picture.sample_pose().bones and note.text.contains("待機に戻ります"),
		"被弾は繰り返さずに下見の待機へ戻る")
	motion.select(4)
	motion.item_selected.emit(4)
	var initial_pose: Dictionary = picture.sample_pose()
	picture._process(0.45)
	_check(picture._defeat_finished() and not picture.is_processing() and not replay.disabled,
		"倒れる動きは1回だけ再生して表示を消す")
	replay.pressed.emit()
	_check(not picture._defeat_finished() and picture.is_processing() and picture.sample_pose() == initial_pose,
		"最初からを押すと倒れる前の姿勢に戻る")
	picture._process(0.19)
	DirAccess.remove_absolute(ready_path)
	var capture := OS.get_environment("VAHREN_ROSTER_518_CAPTURE")
	if not capture.is_empty() and DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		_check(root.get_texture().get_image().save_png(capture) == OK, "画面写真を保存する")
	var old_size := editor.size
	_check(old_size.x >= 1200 and old_size.y >= 730, "能力と耐性を見やすい大きさで開く")
	editor.size = Vector2i(1310, 790)
	editor.confirmed.emit()
	await process_frame
	map._open_unit_roster()
	var again := map.get_child(map.get_child_count() - 1) as AcceptDialog
	await process_frame
	await process_frame
	_check(again.size == Vector2i(1310, 790), "変更した窓の大きさを次回に戻す")
	map.queue_free()
	await process_frame
	_finish()


func _row(list: ItemList, id: String) -> int:
	for i in list.item_count:
		if list.get_item_metadata(i) == id:
			return i
	return -1


func _pick(list: ItemList, row: int) -> void:
	list.select(row)
	list.item_selected.emit(row)


func _check(ok: bool, label: String) -> bool:
	if ok:
		passed += 1
	else:
		failed += 1
		push_error(label)
	return ok


func _finish() -> void:
	print("兵種の制作画面　成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed > 0))
