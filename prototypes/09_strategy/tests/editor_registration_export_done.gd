# 書き出して登録に成功したあと、今回作ったフォルダーを示す完了の窓が出ることを確かめる（#1172）。
extends SceneTree

const Registration := preload("res://scripts/strategy/game_registration_editor.gd")
const SOURCE := "res://data/strategy/wanderer_snow_trial.json"
var passed := 0
var failed := 0
var opened: Array[String] = []
var copied: Array[String] = []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	var folder := ProjectSettings.globalize_path("user://export_done_trial")
	DirAccess.make_dir_recursive_absolute(folder)
	var ids: Array[String] = []
	var paths: Array[String] = []
	for round in 2:
		var host := Node.new()
		root.add_child(host)
		var form := Registration.new()
		host.add_child(form)
		form.open_folder = func(path: String) -> void: opened.append(path)
		form.copy_text = func(text: String) -> void: copied.append(text)
		form.popup_centered()
		await process_frame
		form._title_field.text = "完了試験"
		form.add_scenario(SOURCE)
		for entry: Dictionary in form._role_inputs:
			if entry.row.kind == "faction":
				entry.id_field.text = "role_a"
				break
		form.registered.connect(func(game_id: String) -> void: ids.append(game_id))
		_check(form.submit(folder), "登録に成功する：" + form._problem.text)
		await process_frame
		await process_frame
		var done := host.get_node_or_null("GameRegistrationDone") as AcceptDialog
		if not _check(done != null and done.visible and not form.visible, "登録画面が閉じても完了の窓が見える"):
			host.free()
			continue
		var shown: String = done.get_meta("folder")
		paths.append(shown)
		_check(FileAccess.file_exists(shown.path_join("game.json")), "指す場所に今回の game.json がある")
		_check(shown.get_base_dir() == folder.simplify_path(), "保存先の直下のフォルダーである")
		var text: String = done.get_node("GameRegistrationDoneText").text if done.find_child("GameRegistrationDoneText", true, false) == null else done.find_child("GameRegistrationDoneText", true, false).text
		_check(text.contains("完了試験") and text.contains(shown), "作品名とフォルダーを表示する")
		done.find_child("GameRegistrationDoneOpen", true, false).pressed.emit()
		_check(opened == [shown], "［フォルダーを開く］が差し替えた関数を呼ぶ")
		done.find_child("GameRegistrationDoneCopy", true, false).pressed.emit()
		_check(copied == [shown], "［場所をコピー］がコピー関数を呼ぶ")
		done.hide()
		host.free()
		opened.clear()
		copied.clear()
	_check(paths.size() == 2 and paths[0] != paths[1], "2回目は別のフォルダーを指す")
	# 既定のコピーは実際のクリップボードに入る（使えない環境では確認を省く）
	Registration._default_copy_text("試験の場所")
	if DisplayServer.has_feature(DisplayServer.FEATURE_CLIPBOARD) and DisplayServer.get_name() != "headless":
		_check(DisplayServer.clipboard_get() == "試験の場所", "既定のコピーがクリップボードに入る")
	for game_id: String in ids:
		DirAccess.remove_absolute(ProjectSettings.globalize_path("user://registered_games/%s.json" % game_id))
	_remove_tree(folder)
	print("書き出し完了の窓：成功 %d／失敗 %d" % [passed, failed])
	quit(1 if failed > 0 else 0)


func _check(ok: bool, label: String) -> bool:
	if ok:
		passed += 1
	else:
		failed += 1
		print("失敗：", label)
	return ok


func _remove_tree(path: String) -> void:
	for sub: String in DirAccess.get_directories_at(path):
		_remove_tree(path.path_join(sub))
	for file: String in DirAccess.get_files_at(path):
		DirAccess.remove_absolute(path.path_join(file))
	DirAccess.remove_absolute(path)
