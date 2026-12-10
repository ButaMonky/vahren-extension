# 立ち絵を編集して地図に戻っても、空の帯を開こうとしない。
extends "res://tests/editor_harbor_lantern_intro.gd"

const TARGET := "明かりの中のユノ"
const Cases := preload("res://scripts/strategy/cutscene_sample.gd")
const MotionRig := preload("res://scripts/motion_rig.gd")
const Bench := preload("res://scripts/strategy/cutscene_editor.gd")


func _run() -> void:
	root.size = Vector2i(1920, 1080)
	node_added.connect(_use_inner_file_dialog)
	_folder = OS.get_temp_dir().path_join("story-close-%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()])
	for mode: String in ["control", "width", "rewind", "mask_commit", "mask_cancel"]:
		await _close_after(mode)
	await _motion_boundaries()
	if _failed == 0:
		_remove_tree(_folder)
	print("立ち絵編集から地図へ　成功 %d、失敗 %d" % [_passed, _failed])
	quit(int(_failed != 0 or _passed < 30))


func _close_after(mode: String) -> void:
	var folder := _folder.path_join(mode)
	DirAccess.make_dir_recursive_absolute(folder.path_join("assets"))
	var path := folder.path_join("intro.json")
	var art := folder.path_join(ART)
	if not _check(_copy(SOURCE, path) and _copy(SOURCE.get_base_dir().path_join(ART), art),
			mode + "：作品の独立コピー"):
		return
	var fixture := HarborEditor.Document.new()
	if not _check(fixture.open(path) == OK, mode + "：準備用の厳格読込"):
		return
	var tracks: Array = _tracks(fixture)
	var index := tracks.find_custom(func(t: Dictionary) -> bool: return t.id == TARGET)
	if not _check(index >= 0, mode + "：立ち絵の帯を取得"):
		return
	var changed_mask := folder.path_join("assets/replacement.png")
	if mode.begins_with("mask_"):
		var mask := Cases.MASK_DEFAULTS.duplicate()
		mask.kind = "png_alpha"
		mask.source = art
		tracks[index].mask = mask
		var bitmap := Image.create_empty(16, 16, false, Image.FORMAT_RGBA8)
		bitmap.fill(Color.WHITE)
		if not _check(bitmap.save_png(changed_mask) == OK and fixture.save(path) == OK,
				mode + "：有効なマスクと交換用PNG"):
			return
	var editor := HarborEditor.new()
	root.add_child(editor)
	await _exercise(editor, path, changed_mask, mode)
	editor.queue_free()
	await process_frame


func _exercise(editor: Control, path: String, changed_mask: String, mode: String) -> void:
	if not _check(_press(editor, "開く…") and _last_file(editor) != null, mode + "：作者の開くボタン"):
		return
	_last_file(editor).file_selected.emit(path)
	await process_frame
	if not _check(not editor.doc.repairing_assets and _press(editor, "イベントを作る"),
			mode + "：制作画面を開く"):
		return
	var panel := editor.get_child(editor.get_child_count() - 1)
	var work: Control = panel._shot
	await process_frame
	var index: int = work.shot.tracks.find_custom(func(t: Dictionary) -> bool: return t.id == TARGET)
	if not _check(index >= 0, mode + "：制作画面の立ち絵の帯"):
		return
	work.select_track(index)
	work.seek(3.45)
	var before: Dictionary = work._current().duplicate(true)
	var others := _other_portraits(work.shot.tracks).duplicate(true)
	if mode != "control":
		_show_settings(work)
	if mode == "width" or mode == "rewind":
		var width := work.find_child("PortraitFrameWidth", true, false) as SpinBox
		if not _check(width != null, mode + "：枠幅の入力がある"):
			return
		width.value = 480
		if mode == "rewind":
			work.seek(5.9)
			work.seek(3.45)
		_check(float(work._current().frame.width) == 480, mode + "：枠幅を変更")
	elif mode.begins_with("mask_"):
		if not await _choose_mask(work, changed_mask, mode):
			return
		var selected: Dictionary = work._current()
		_check(FileAccess.get_sha256(str(selected.mask.source)) == FileAccess.get_sha256(changed_mask)
			if mode == "mask_commit" else selected == before, mode + "：確定だけがマスクを変更")
	await process_frame
	var wanted: Dictionary = work._current().duplicate(true)
	var button: Button = work._motion_edit_button
	if mode in ["width", "rewind", "mask_commit"]:
		_check(is_instance_valid(button), mode + "：閉じる前に動き編集のボタンが存在")
	if not _check(_press(panel, "地図に戻る"), mode + "：実際に地図に戻るボタンを押す"):
		return
	_check(work._current().is_empty(), mode + "：帯の選択が空になる")
	# 退場のリサイズが同じフレームに来ても、空の帯を読まずに非表示・無効にする。
	if is_instance_valid(button):
		work._sync_preview_bounds()
		_check(not button.visible and button.disabled, mode + "：空選択のボタンは非表示・無効")
	await process_frame
	await process_frame
	_check(not is_instance_valid(panel), mode + "：演出画面が閉じる")
	editor._quick_save()
	await process_frame
	var opened := HarborEditor.Document.new()
	if _check(opened.open(path) == OK, mode + "：通常保存を厳格に開く"):
		var contents := _tracks(opened)
		var saved_index: int = contents.find_custom(func(t: Dictionary) -> bool: return t.id == TARGET)
		if not _check(saved_index >= 0, mode + "：再読込に対象の立ち絵がある"):
			return
		var saved: Dictionary = contents[saved_index]
		_check(saved.id == TARGET and saved.get("frame", {}) == wanted.get("frame", {}),
			mode + "：枠を保持")
		_check(str(saved.get("mask", {}).get("source", "")).get_file()
			== str(wanted.get("mask", {}).get("source", "")).get_file(), mode + "：マスクの選択を保持")
		_check(_other_portraits(contents) == others, mode + "：別の立ち絵は不変")


func _choose_mask(work: Control, path: String, mode: String) -> bool:
	var choose := work.find_child("StoryMaskChoose", true, false) as Button
	if choose == null:
		var section := work.find_child("StoryMaskSection", true, false) as Button
		if section != null:
			section.pressed.emit()
			await process_frame
		choose = work.find_child("StoryMaskChoose", true, false) as Button
	if not _check(choose != null, mode + "：マスクの選択ボタン"):
		return false
	choose.pressed.emit()
	await process_frame
	var chooser := work.find_child("StoryMaskPngDialog", true, false) as FileDialog
	if not _check(chooser != null, mode + "：PNGを選ぶ窓を開く"):
		return false
	if mode == "mask_commit":
		chooser.file_selected.emit(path)
	else:
		chooser.canceled.emit()
	await process_frame
	return true


func _show_settings(work: Control) -> void:
	if work.find_child("StoryEditMotion", true, false) != null:
		return
	for button: Button in work._fields.find_children("*", "Button", true, false):
		if button.text.contains("素材と時間"):
			button.pressed.emit()
			return


func _tracks(doc: RefCounted) -> Array:
	return doc.data.events[0].nodes[0].shot.tracks


func _other_portraits(tracks: Array) -> Array:
	return tracks.filter(func(t: Dictionary) -> bool: return t.kind == "portrait" and t.id != TARGET)


func _motion_boundaries() -> void:
	var folder := _folder.path_join("motion")
	DirAccess.make_dir_recursive_absolute(folder)
	var art := folder.path_join("actor.png")
	var rig := folder.path_join("actor.json")
	if not _check(_copy(SOURCE.get_base_dir().path_join(ART), art) and MotionRig.save_file(rig, {
			"format": MotionRig.FORMAT, "version": MotionRig.VERSION, "name": "終了時刻の対照",
			"bones": [{"id": "root"}],
			"parts": [{"id": "actor", "bone": "root", "image": "actor.png"}],
			"clips": {"idle": {"duration": 1.0, "tracks": {}}}
		}) == OK, "動き編集用の有効なJSON素材"):
		return
	var work := Bench.new()
	root.add_child(work)
	work.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var track := {"id": "rig", "kind": "portrait", "source": rig, "start": 0.25, "end": 0.75,
		"properties": {"clip":"idle"}, "keys": {}}
	work.edit_shot({"duration": 1.0, "tracks": [track]})
	work.select_track(0)
	_show_settings(work)
	await process_frame
	for point: Array in [[0.17, false], [0.25, true], [0.5, true], [0.75, false], [0.82, false]]:
		work.seek(point[0])
		var button := work.find_child("StoryEditMotion", true, false) as Button
		_check(button != null and button.visible and (not button.disabled) == point[1],
			"動き編集の帯内・帯外・終了の判定 %s" % str(point))
	work.end_edit_session()
	track.end = 1.0
	work.edit_shot({"duration": 1.0, "tracks": [track]})
	work.select_track(0)
	_show_settings(work)
	await process_frame
	work.seek(1.0)
	var final_button := work.find_child("StoryEditMotion", true, false) as Button
	_check(final_button != null and final_button.visible and not final_button.disabled,
		"編集を開き直すと動き編集が戻り、演出全体の終点は有効")
	work.queue_free()
	await process_frame
