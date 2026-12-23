# 顔のキーをまとめて打つ窓を、作者画面で操作する（#1116）。
extends "res://tests/check_portrait_expression_axes.gd"

const FaceKeys := preload("res://scripts/strategy/cutscene_face_keys.gd")


func _run() -> void:
	var folder := "user://face-keys-%s" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(folder)
	var path := folder.path_join("actor.json")
	if not _check(_save_art(path), "顔の素材を保存"):
		_finish()
		return
	var rig: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
	rig.expressions = {"smile": {"eye_art": "mouth.png"}}
	rig.mouths = {"a": {"mouth_art": "eye.png"}}
	_check(Rig.save_file(path, rig) == OK, "表情と口の形を足す")
	# 開始が 0 でない帯と、分割した後ろの帯。
	var shot := {"duration": 4.0, "tracks": [
		{"id": "actor", "kind": "portrait", "source": path, "start": 1.0, "end": 3.0,
			"properties": {"clip": "body", "x": 920.0, "y": 500.0, "scale": 8.0, "gaze_motion": "gaze"},
			"keys": {"blink_progress": [[0.0, 7.0]]}},
		{"id": "bare", "kind": "portrait", "source": folder.path_join("eye.png"), "start": 0.0, "end": 4.0,
			"properties": {"x": 100.0, "y": 100.0}},
	]}
	var editor := Editor.new()
	editor.initial_data = Loader.load_json("res://data/strategy/city_workshop.json")
	editor.initial_data.events[0].nodes[0].shot = shot
	root.add_child(editor)
	editor._open_events()
	var workbench: Control = editor.get_child(editor.get_child_count() - 1)._shot
	workbench.select_track(0)
	workbench.seek(1.5)
	await process_frame
	await process_frame
	var button := workbench.find_child("StoryFaceKeysOpen", true, false) as Button
	if not _check(button != null and not button.disabled, "帯の中ではボタンを押せる"):
		_finish()
		return
	workbench.seek(0.5)
	await process_frame
	await process_frame
	_check(button.disabled and button.tooltip_text.contains("帯の外"), "帯の外は理由を出して止める")
	workbench.seek(1.5)
	await process_frame
	await process_frame
	_check(not button.disabled, "帯の中へ戻すと押せる")
	var track: Dictionary = workbench.shot.tracks[0]
	track.locked = true
	_check(FaceKeys.problem(workbench, track).contains("ロック"), "ロック中は止める")
	track.erase("locked")
	_check(FaceKeys.problem(workbench, workbench.shot.tracks[1]).contains("骨の無い"), "骨の無い絵は止める")

	var original: Dictionary = track.keys.duplicate(true)
	var history: int = workbench.get_edit_history().position
	var dialog := await _open(workbench)
	if dialog == null:
		_finish()
		return
	_check(dialog.get_ok_button().disabled, "何も選ばないと打てない")
	_check(dialog.find_child("FaceKeysUse_blink_progress", true, false).disabled
		and not dialog.find_child("FaceKeysUse_gaze_progress", true, false).disabled, "動きが未指定の行は選べない")
	_check(dialog.find_child("FaceKeysUse_clip", true, false) != null
		and dialog.find_child("FaceKeysUse_mouth_open_progress", true, false) != null, "素材の項目の行が出る")
	_set_row(dialog, "facing", "奥")
	_set_row(dialog, "expression", "smile")
	_set_row(dialog, "gaze_progress", 80.0)
	(dialog.find_child("FaceKeysDuration", true, false) as SpinBox).value = 0.2
	await process_frame
	await process_frame
	dialog.get_ok_button().pressed.emit()
	await process_frame
	track = workbench.shot.tracks[0]
	_check(track.keys.size() == 4 and track.keys.blink_progress == original.blink_progress, "3項目だけに打つ")
	_check(track.keys.facing == [[0.5, "far", "step"]] and track.keys.expression == [[0.5, "smile", "step"]], "再生位置に打つ")
	_check(track.keys.gaze_progress.size() == 2 and is_equal_approx(track.keys.gaze_progress[0][0], 0.5)
		and is_equal_approx(track.keys.gaze_progress[1][0], 0.7) and track.keys.gaze_progress[1][1] == 80.0, "2つの時刻と値")
	var middle: Dictionary = Cuts.sample(workbench.shot, 1.6).portraits[0].pose
	_check(is_equal_approx(middle.gaze_progress, 40.0), "0.1秒後は途中の値")
	var made: Dictionary = track.keys.duplicate(true)
	_check(workbench.get_edit_history().position == history + 1 and workbench.undo_edit()
		and workbench.shot.tracks[0].keys == original, "元に戻す1回で全部戻る")
	_check(workbench.redo_edit() and workbench.shot.tracks[0].keys == made, "やり直せる")

	var saved := folder.path_join("scenario.json")
	var doc := Author.new()
	if _check(editor.doc.save(saved) == OK and doc.open(saved) == OK, "保存して開き直す"):
		var loaded: Dictionary = doc.data.events[0].nodes[0].shot.tracks[0].keys
		_check(loaded.facing[0][1] == "far" and loaded.expression[0][1] == "smile"
			and loaded.gaze_progress.size() == 2 and loaded.gaze_progress[1][1] == 80.0, "読み直しても同じ")

	# 打ったキーを1つだけ動かす。
	workbench.select_track(0)
	workbench.channel = "gaze_progress"
	workbench._key_selection.clear()
	workbench._key_selection[["actor", "gaze_progress", float(made.gaze_progress[1][0])]] = true
	workbench._rebuild()
	await process_frame
	var move := workbench.find_child("StoryKeyMove", true, false) as Button
	if _check(move != null, "キーの移動ボタン"):
		(workbench.find_child("StoryKeyShift", true, false) as SpinBox).value = 0.1
		move.pressed.emit()
		var keys: Dictionary = workbench.shot.tracks[0].keys
		_check(is_equal_approx(keys.gaze_progress[1][0], 0.8) and keys.gaze_progress[0] == made.gaze_progress[0]
			and keys.facing == made.facing, "1つだけ動く")

	# 分割した後ろの帯でも再生位置に入る。
	workbench.select_track(0)
	workbench.seek(2.0)
	workbench._split_current_track()
	await process_frame
	var back := -1
	for i in workbench.shot.tracks.size():
		var item: Dictionary = workbench.shot.tracks[i]
		if item.kind == "portrait" and item.id != "bare" and is_equal_approx(float(item.start), 2.0):
			back = i
	if _check(back >= 0, "帯を分割"):
		workbench.select_track(back)
		workbench.seek(2.5)
		await process_frame
		var second := await _open(workbench)
		if second != null:
			_set_row(second, "mouth", "a")
			second.get_ok_button().pressed.emit()
			await process_frame
			var part: Dictionary = workbench.shot.tracks[back]
			_check(is_equal_approx(float(part.keys.mouth[0][0]) + Cuts.key_origin(part), 2.5), "分割した帯の再生位置に入る")
	editor.queue_free()
	await process_frame
	_finish()


func _finish() -> void:
	print("顔のキーの画面　成功 %d、失敗 %d" % [passed, failed])
	quit(1 if failed else 0)


func _open(workbench: Control) -> ConfirmationDialog:
	var button := workbench.find_child("StoryFaceKeysOpen", true, false) as Button
	if button != null:
		button.pressed.emit()
	await process_frame
	var dialog := workbench.find_child("StoryFaceKeysDialog", false, false) as ConfirmationDialog
	if dialog == null:
		for child in workbench.get_children():
			if child is ConfirmationDialog and child.title == "顔のキーをまとめて打つ":
				dialog = child
	_check(dialog != null, "窓が開く")
	return dialog


func _set_row(dialog: ConfirmationDialog, prop: String, value: Variant) -> void:
	var use := dialog.find_child("FaceKeysUse_" + prop, true, false) as CheckBox
	var input := dialog.find_child("FaceKeysValue_" + prop, true, false)
	if not _check(use != null and input != null, "行がある " + prop):
		return
	use.button_pressed = true
	if input is OptionButton:
		_check(_pick(input, value), "選択肢 " + prop)
	else:
		input.value = value
