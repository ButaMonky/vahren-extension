# 別作品の姿勢を骨対応で移し、今の作品へ登録する操作を確認する。
extends "res://tests/editor_motion_clip_reuse.gd"

const POSE_SOURCE := "灯を掲げる"
const POSE_TARGET := "門で合図する"
const SAMPLE_AT := 0.6


# 同じ元データで取消し・上書き拒否・登録・再読込・貼り付けを試す。
func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(1920, 1080)
	var data := _source()
	data.saved_poses = {POSE_SOURCE: Rig.local_pose(data, "walk", SAMPLE_AT)}
	data.saved_poses[POSE_SOURCE]["removed_bone"] = data.saved_poses[POSE_SOURCE].arm.duplicate()
	var folder := "user://motion-pose-transfer-%d/" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(folder))
	var source := folder + "source.json"
	var target := folder + "target.json"
	var dest := _destination()
	dest.bones[1].scale_x = 1.5
	dest.bones[1].scale_y = 1.5
	dest.saved_poses = {POSE_SOURCE: Rig.local_pose(dest, "idle", 0.0)}
	var src_status := Rig.save_file(source, data)
	var dst_status := Rig.save_file(target, dest)
	if _check(src_status == OK and dst_status == OK, "移し元と移し先の作品を保存 %s %s %s %s" % [src_status, dst_status, Rig.validate(data), Rig.validate(dest)]):
		var editor: Node = load("res://scenes/editor.tscn").instantiate()
		root.add_child(editor)
		await process_frame
		editor.set_mode("motion_maker")
		await process_frame
		var maker: Maker = editor.motion_maker
		maker._load_draft(target)
		maker._phase.select(1)
		maker._phase.item_selected.emit(1)
		await _try_pose(maker, data, source, target)
		editor.queue_free()
		await process_frame
	for file in DirAccess.get_files_at(folder):
		DirAccess.remove_absolute(folder + file)
	DirAccess.remove_absolute(folder)
	print("別作品の姿勢　成功 %d、失敗 %d" % [_ok, _ng])
	quit(int(_ng != 0))


# 実際のボタンと選択窓を通し、対象の姿勢と履歴だけが増えるか確かめる。
func _try_pose(maker: Maker, source_data: Dictionary, source_path: String, target_path: String) -> void:
	var baseline: Dictionary = maker.draft.duplicate(true)
	var source_bytes := FileAccess.get_file_as_bytes(source_path)
	var open := maker.find_child("MotionPoseImport", true, false) as Button
	if not _check(open != null and open.is_visible_in_tree(), "姿勢一覧から別作品を開ける"):
		return
	open.pressed.emit()
	for window: FileDialog in maker.find_children("*", "FileDialog", false, false):
		window.file_selected.emit(ProjectSettings.globalize_path(source_path))
		break
	await process_frame
	var dialog := maker.get_node_or_null("MotionPoseImportDialog") as ConfirmationDialog
	if not _check(dialog != null, "骨の対応の窓が開く"):
		return
	var note := dialog.find_child("MotionRetargetStatus", true, false) as Label
	_check(dialog.get_ok_button().disabled and note.text.contains("未割当"), "不足する骨の対応を案内")
	_choose(dialog, "MotionRetargetBone_hip", "base")
	_choose(dialog, "MotionRetargetBone_arm", "wrist")
	_choose(dialog, "MotionRetargetBone_leg", "wrist")
	_check(dialog.get_ok_button().disabled and note.text.contains("重複"), "同じ骨へ重ねる対応を拒否")
	_choose(dialog, "MotionRetargetBone_leg", "shin")
	var name_field := dialog.find_child("MotionRetargetName", true, false) as LineEdit
	name_field.text = POSE_SOURCE
	name_field.text_changed.emit(name_field.text)
	_check(dialog.get_ok_button().disabled and note.text.contains("同じ名前"), "同名の姿勢を上書きせず案内")
	name_field.text = POSE_TARGET
	name_field.text_changed.emit(name_field.text)
	_check(not dialog.get_ok_button().disabled and note.text.contains("1 本"), "なくなった骨の数を表示し、残りを移せる")
	var capture := OS.get_environment("VAHREN_POSE_TRANSFER_CAPTURE")
	if not capture.is_empty() and DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		_check(root.get_texture().get_image().save_png(capture) == OK, "骨の対応表の実画面を保存")
	var button_end := dialog.get_ok_button().get_global_rect().end
	print("対応窓 %s / 画面 %s、適用ボタン %s" % [dialog.size, root.size, button_end])
	_check(dialog.size.y < root.size.y - 120 and button_end.y <= dialog.size.y, "適用ボタンを含め、対応表が画面内に収まる")
	dialog.confirmed.emit()
	await process_frame
	var pose: Dictionary = maker.draft.get("saved_poses", {}).get(POSE_TARGET, {})
	_check(pose.size() == 3 and baseline.clips == maker.draft.clips and maker._undo.size() == 1,
		"元の動きへ書き込まず、姿勢だけを履歴一件で登録")
	if pose.is_empty():
		return
	var state: Dictionary = maker.draft.duplicate(true)
	maker.undo()
	_check(maker.draft == baseline, "取り消し一回で登録だけを除く")
	maker.redo()
	_check(maker.draft == state, "やり直しで登録を復元")
	maker._save_to(target_path)
	maker._load_draft(target_path, false)
	var picker := maker.find_child("MotionPosePicker", true, false) as OptionButton
	_choose(maker, "MotionPosePicker", POSE_TARGET)
	maker.seek(SAMPLE_AT)
	var paste := maker.find_child("MotionPoseApplyAll", true, false) as Button
	if not _check(picker != null and paste != null, "読み直して姿勢を選べる"):
		return
	paste.pressed.emit()
	var final := Rig.local_pose(maker.draft, maker.clip_id, SAMPLE_AT)
	var transformed: Dictionary = Rig.sample(maker.draft, maker.clip_id, SAMPLE_AT).bones
	var rest: Dictionary = Rig.sample(baseline, "", 0.0).bones
	var old_rest: Dictionary = Rig.sample(source_data, "", 0.0).bones
	var old_pose: Dictionary = Rig.sample(source_data, "walk", SAMPLE_AT).bones
	var equal := true
	for id: String in LINKS:
		var expected: Transform2D = rest[LINKS[id]] * (old_rest[id] as Transform2D).affine_inverse() * old_pose[id]
		var actual: Transform2D = transformed[LINKS[id]]
		# 32ビットの座標変換とJSONの往復を通した差も、軸と位置ごとに確かめる。
		equal = equal and actual.x.distance_to(expected.x) < 0.00001 and actual.y.distance_to(expected.y) < 0.00001
		equal = equal and actual.origin.distance_to(expected.origin) < 0.0001
		for channel: String in Rig.CHANNELS:
			equal = equal and absf(float(final[LINKS[id]][channel]) - float(pose[LINKS[id]][channel])) < 0.00000001
	_check(equal, "異なる基準角度・倍率・位置でも貼り付け後の相対変形を保つ")
	_check(maker.draft.saved_poses[POSE_SOURCE] == baseline.saved_poses[POSE_SOURCE]
		and FileAccess.get_file_as_bytes(source_path) == source_bytes, "移し元と既存の同名姿勢を保つ")
