# 声から口のキーを打つ窓を、作者画面で操作する（#1125）。
extends "res://tests/check_portrait_expression_axes.gd"

const Lip := preload("res://scripts/strategy/cutscene_lip_sync.gd")
const Wav := preload("res://tests/check_cutscene_lip_sync.gd")


func _run() -> void:
	var folder := "user://lip-sync-%s" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(folder)
	var path := folder.path_join("actor.json")
	if not _check(_save_art(path), "顔の素材を保存"):
		_finish()
		return
	var plain := folder.path_join("plain.json")
	_check(_save_art(plain), "口の無い素材")
	var rig: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
	rig.mouths = {"a": {"mouth_art": "eye.png"}}
	_check(Rig.save_file(path, rig) == OK, "口の形を足す")
	var bare: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(plain))
	bare.erase("mouths")
	_check(Rig.save_file(plain, bare) == OK, "口の形を外す")
	var sound := folder.path_join("voice.wav")
	Wav.make_wav(sound, [[0.5, 0.0], [0.5, 0.8], [0.5, 0.0]])
	var shot := {"duration": 8.0, "tracks": [
		{"id": "actor", "kind": "portrait", "name": "灯", "source": path, "start": 1.0, "end": 7.0,
			"properties": {"clip": "body", "x": 920.0, "y": 500.0, "scale": 8.0},
			"keys": {"mouth": [[0.0, "a", "step"], [1.75, "a", "step"], [5.0, "a", "step"]]}},
		{"id": "plain", "kind": "portrait", "source": plain, "start": 0.0, "end": 8.0,
			"properties": {"clip": "body", "x": 100.0, "y": 100.0}},
		{"id": "other", "kind": "text", "speaker": "影", "voice": sound, "start": 0.0, "end": 1.0,
			"properties": {"text": "だれ"}},
		{"id": "line", "kind": "text", "speaker": "灯", "voice": sound, "start": 2.0, "end": 5.0,
			"properties": {"text": "こんにちは"}},
	]}
	var editor := Editor.new()
	editor.initial_data = Loader.load_json("res://data/strategy/city_workshop.json")
	editor.initial_data.events[0].nodes[0].shot = shot
	root.add_child(editor)
	editor._open_events()
	var workbench: Control = editor.get_child(editor.get_child_count() - 1)._shot
	workbench.select_track(1)
	await process_frame
	var button := workbench.find_child("StoryLipSyncOpen", true, false) as Button
	_check(button != null and button.disabled and button.tooltip_text.contains("口の素材"), "口の無い素材は理由を出す")
	workbench.select_track(0)
	await process_frame
	await process_frame
	button = workbench.find_child("StoryLipSyncOpen", true, false) as Button
	if not _check(button != null and not button.disabled, "ボタンを押せる"):
		_finish()
		return
	var original: Dictionary = workbench.shot.tracks[0].keys.duplicate(true)
	var history: int = workbench.get_edit_history().position
	var dialog := await _open(workbench)
	if dialog == null:
		_finish()
		return
	var picker := dialog.find_child("LipSyncVoice", true, false) as OptionButton
	_check(picker.get_item_text(picker.selected).contains("灯"), "話し手が同じ台詞を最初に選ぶ")
	var info := dialog.find_child("LipSyncInfo", true, false) as Label
	_check(info.text.contains("置き換えます") and not dialog.get_ok_button().disabled, "数を出す " + info.text)
	dialog.get_cancel_button().pressed.emit()
	await process_frame
	await process_frame
	_check(workbench.shot.tracks[0].keys == original and workbench.get_edit_history().position == history,
		"やめると変わらない")
	dialog = await _open(workbench)
	if dialog == null:
		_finish()
		return
	dialog.get_ok_button().pressed.emit()
	await process_frame
	var keys: Array = workbench.shot.tracks[0].keys.mouth
	var made: Dictionary = workbench.shot.tracks[0].keys.duplicate(true)
	_check(keys.size() == 5 and keys[0] == [0.0, "a", "step"] and keys[-1] == [5.0, "a", "step"], "外のキーは残る %s" % str(keys))
	_check(keys.size() == 5 and keys[1] == [1.0, "", "step"] and keys[2] == [1.5, "a", "step"]
		and keys[3] == [2.0, "", "step"], "声に合わせて打つ")
	_check(workbench.get_edit_history().position == history + 1 and workbench.undo_edit()
		and workbench.shot.tracks[0].keys == original, "元に戻す1回で全部戻る")
	_check(workbench.redo_edit() and workbench.shot.tracks[0].keys == made, "やり直せる")
	var saved := folder.path_join("scenario.json")
	var doc := Author.new()
	if _check(editor.doc.save(saved) == OK and doc.open(saved) == OK, "保存して開き直す"):
		var loaded: Array = doc.data.events[0].nodes[0].shot.tracks[0].keys.mouth
		_check(loaded.size() == 5 and loaded[2][1] == "a" and is_equal_approx(loaded[2][0], 1.5), "読み直しても同じ")

	# 読めない形式は波形の理由を出す。
	workbench.shot.tracks[3].voice = folder.path_join("voice.flac")
	workbench.select_track(0)
	await process_frame
	dialog = await _open(workbench)
	if dialog != null:
		info = dialog.find_child("LipSyncInfo", true, false)
		_check(info.text.contains("波形なし") and dialog.get_ok_button().disabled, "読めない理由 " + info.text)
		dialog.get_cancel_button().pressed.emit()
	editor.queue_free()
	await process_frame
	_finish()


func _finish() -> void:
	print("口のキーの画面　成功 %d、失敗 %d" % [passed, failed])
	quit(1 if failed else 0)


func _open(workbench: Control) -> ConfirmationDialog:
	var button := workbench.find_child("StoryLipSyncOpen", true, false) as Button
	if button != null:
		button.pressed.emit()
	var dialog: ConfirmationDialog
	for child in workbench.get_children():
		if child is ConfirmationDialog and child.title == Lip.TITLE and not child.is_queued_for_deletion():
			dialog = child
	for _i in 30:
		await process_frame
	_check(dialog != null, "窓が開く")
	return dialog
