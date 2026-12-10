# 別名保存を混ぜず、古い復元候補と一括削除の境目を実画面で確かめる。
extends "res://tests/editor_recovery_list_ux.gd"


func _run() -> void:
	var folder := ProjectSettings.globalize_path("user://saved-history-%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()])
	var manual := folder.path_join("manual")
	var automatic := folder.path_join("automatic")
	for path: String in [manual, automatic]:
		DirAccess.make_dir_recursive_absolute(path)
	var editor: Node = load("res://scenes/editor.tscn").instantiate()
	root.add_child(editor)
	for i in 3:
		await process_frame
	editor.new_tab(24, 16)
	editor._height_ui.settings.autosave_enabled = false
	var a := folder.path_join("valley.work.json")
	var b := folder.path_join("ridge.work.json")
	var c := folder.path_join("coast.work.json")
	check("素材を使わない試験用の作業地図を保存", editor._save(a))
	var valid := FileAccess.get_file_as_string(a)
	var damaged: Dictionary = JSON.parse_string(valid)
	damaged.editor_layers = {"codec": "unknown"}
	var broken := JSON.stringify(damaged)
	var a_old := _version(manual, "z-10-1", a, valid, valid)
	var a_new := _version(manual, "a-20-1", folder + "/./valley.work.json", broken, valid)
	var b_one := _version(manual, "z-30-1", b, valid, valid)
	var c_old := _version(manual, "c-15-1", c, valid, valid)
	var c_new := _version(manual, "c-25-1", c, valid, valid)
	var service = editor.autosave
	service.directory = manual
	service.open_list(false)
	await process_frame
	var dialog: AcceptDialog = service.recovery
	var list := dialog.find_child("RecoveryList", true, false) as ItemList
	var toggle := dialog.find_child("RecoveryShowOlder", true, false) as CheckButton
	var prune := dialog.find_child("RecoveryPrune", true, false) as Button
	var prune_confirm := dialog.find_child("RecoveryPruneConfirm", true, false) as ConfirmationDialog
	check("開き直した谷をまとめ、別名で保存した尾根と海岸を分ける",
		list.item_count == 3 and _index_of(list, a_new) >= 0 and _index_of(list, a_old) < 0 and _index_of(list, b_one) >= 0)
	toggle.button_pressed = true
	check("古い版も表示すると全5件を個別に選べる", list.item_count == 5 and _index_of(list, a_old) >= 0)
	var capture := OS.get_environment("VAHREN_RECOVERY_HISTORY_CAPTURE")
	if not capture.is_empty() and DisplayServer.get_name() != "headless":
		await process_frame
		await RenderingServer.frame_post_draw
		check("復元履歴の画面を記録", root.get_texture().get_image().save_png(capture) == OK)
	prune.pressed.emit()
	await process_frame
	check("破損した谷の最新版を残す前提で古い版を捨てない",
		prune_confirm.visible and prune_confirm.dialog_text.contains("1件"))
	_write(c_new, broken)
	prune_confirm.hide()
	prune_confirm.confirmed.emit()
	check("確認を開いた後に海岸の最新版が壊れても古い版が残る", FileAccess.file_exists(c_old))
	_write(c_new, valid)
	prune.pressed.emit()
	await process_frame
	prune_confirm.hide()
	prune_confirm.confirmed.emit()
	check("照合できる海岸の古い版だけを捨て、谷・尾根は残す", not FileAccess.file_exists(c_old)
		and FileAccess.file_exists(c_new) and FileAccess.file_exists(a_old) and FileAccess.file_exists(b_one))
	var index := _index_of(list, a_old)
	if index >= 0:
		list.select(index)
		for button: Button in dialog.find_children("*", "Button", true, false):
			if button.text == "復元":
				button.pressed.emit()
				break
	await process_frame
	check("壊れた最新版を残したまま古い版を選び、名前のないタブへ復元",
		index >= 0 and editor.current_path.is_empty() and not is_instance_valid(service.recovery)
		and FileAccess.get_file_as_string(a) == valid)

	await _verify_retention(editor, a, b, automatic)
	editor.queue_free()
	await process_frame
	for path: String in [manual, automatic, folder]:
		for name: String in DirAccess.get_files_at(path):
			DirAccess.remove_absolute(path.path_join(name))
		DirAccess.remove_absolute(path)
	print("自動保存の履歴：成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed > 0))


func _verify_retention(editor: Node, a: String, b: String, directory: String) -> void:
	var service = editor.autosave
	service.directory = directory
	editor._height_ui.settings.autosave_keep = 1
	var tab: int = editor._read_tab(a, false)
	editor.layer_stack.add(editor)
	editor.layer_stack.set_property(editor, 1, "name", "谷の編集")
	await _capture(service)
	var first := _source_files(directory, a)
	check("谷の最初の自動保存がある", first.size() == 1)
	OS.delay_msec(3)
	check("同じタブで尾根へ別名保存できる", editor._save(b))
	editor.layer_stack.set_property(editor, 1, "name", "尾根の編集")
	await _capture(service)
	check("保持数1でも別名保存は元の谷を削除しない",
		_source_files(directory, a).size() == 1 and _source_files(directory, b).size() == 1)
	editor.close_tab(tab, true)
	OS.delay_msec(3)
	editor._read_tab(a, false)
	editor.layer_stack.add(editor)
	editor.layer_stack.set_property(editor, 1, "name", "開き直した谷")
	await _capture(service)
	var reopened := _source_files(directory, a)
	check("開き直した谷は同じ履歴として古い版だけを整理する",
		reopened.size() == 1 and reopened != first and _source_files(directory, b).size() == 1)


func _capture(service) -> void:
	service.capture()
	while service.worker and service.worker.is_alive():
		await process_frame
	service._process(0)


func _source_files(directory: String, source: String) -> Array:
	return Array(DirAccess.get_files_at(directory)).filter(func(name: String) -> bool:
		return name.ends_with(".work.json") and Autosave.describe(directory.path_join(name)).source == source)


func _version(folder: String, stem: String, source: String, content: String, original: String) -> String:
	var path := folder.path_join(stem + ".work.json")
	_write(path, content)
	_write(folder.path_join(stem + ".meta"), JSON.stringify({
		"name": source.get_file(), "source": source, "size": [24, 16], "sha256": original.sha256_text(),
	}))
	return path


func _index_of(list: ItemList, path: String) -> int:
	for i in list.item_count:
		if list.get_item_metadata(i) == path:
			return i
	return -1
