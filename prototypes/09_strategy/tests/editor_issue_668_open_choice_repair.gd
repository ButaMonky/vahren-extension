# 保存済みの参照切れを通常の制作画面で開き、別名保存できるところまで直す。
extends SceneTree

const Document := preload("res://scripts/strategy/scenario_authoring.gd")
const Editor := preload("res://scripts/strategy/strategy_map_editor.gd")
const Flow := preload("res://scripts/strategy/scenario_event.gd")
const Loader := preload("res://scripts/data_loader.gd")
const Menu := preload("res://tests/strategy_menu_test_input.gd")

var _passed := 0
var _failed := 0
var _played := false
var _folder := ""


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_folder = ProjectSettings.globalize_path("user://choice-repair-%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()])
	if not _check(DirAccess.make_dir_recursive_absolute(_folder) == OK, "試験用フォルダーを用意する"):
		quit(1)
		return
	var data: Dictionary = Loader.load_json("res://data/strategy/city_workshop.json")
	data.events = [{"id": "start", "name": "門", "start": "choice", "nodes": [
		{"id": "choice", "title": "出発", "text": "どうする？", "kind": "choice",
			"options": [{"label": "出撃", "value": "go", "next": "gone"},
				{"label": "待機", "value": "wait", "next": "wait"}]},
		{"id": "end", "kind": "end", "title": "出撃の結末", "text": ""},
		{"id": "wait", "kind": "end", "title": "待機の結末", "text": ""}]}]
	data.intro_events = {"blue": "start", "red": "start"}
	var broken := _folder.path_join("broken.json")
	_write(broken, data)
	var old_hash := FileAccess.get_sha256(broken)
	_check(Document.new().open(broken) == ERR_INVALID_DATA and not Flow.new().start(data.events[0]),
		"通常の読込とイベントの再生は欠落を拒否する")
	var editor := Editor.new()
	editor.initial_data = Loader.load_json("res://data/strategy/city_workshop.json")
	editor.play_requested.connect(func(_data: Dictionary): _played = true)
	root.add_child(editor)
	await process_frame
	var old := editor.doc
	await _choose(editor, "開く…", FileDialog.FILE_MODE_OPEN_FILE, broken)
	if _check(editor.doc != old and editor._path == broken, "ファイルメニューから参照切れの作品を開く"):
		_check(editor._project_issues.visible, "行き先の欠けた作品は開いた直後に検査を表示する")
		await _repair(editor, broken, old_hash)
		await _reject_invalid_files(editor, data)
	editor.free()
	print("保存済み作品の選択肢の修復　成功 %d、失敗 %d" % [_passed, _failed])
	quit(int(_failed != 0))


# 普段の検査から行き先を直す。直るまでは通常保存、配布、下見を止める。
func _repair(editor: Control, broken: String, old_hash: String) -> void:
	var document = editor.doc
	var blocked := _folder.path_join("blocked.json")
	var output := _folder.path_join("package")
	_check(document.save(blocked) == ERR_INVALID_DATA and not FileAccess.file_exists(blocked),
		"修復前は通常保存できない")
	_check(document.export_portable(output) == ERR_INVALID_DATA and not DirAccess.dir_exists_absolute(output),
		"修復前は作品を書き出せない")
	_check(_press(editor, "試遊") and not _played and "つながる場面" in editor._status.text,
		"修復前は試遊を開始しない")
	_check(Menu.press_item(editor, "作品の検査…"), "作品の検査を開く")
	var rows := editor.find_child("StrategyProjectIssues", true, false) as ItemList
	var index := -1
	for i in rows.item_count:
		var issue: Dictionary = rows.get_item_metadata(i)
		if issue.get("choice_index", -1) == 0:
			index = i
			break
	if not _check(index >= 0, "開いた作品の選択肢を検査に表示する"):
		return
	rows.select(index)
	_press(rows.get_window(), "問題の場所へ")
	await process_frame
	await process_frame
	var events := editor.get_child(editor.get_child_count() - 1)
	var picker := events.find_child("EventChoiceDestination1", true, false) as OptionButton
	if not _check(picker != null and picker.has_focus(), "検査結果の選んだ先を開く"):
		return
	_check(_press(events, "冒頭から下見") and "つながる場面" in events._status.text,
		"修復前は章の下見も止まる")
	for i in picker.item_count:
		if picker.get_item_text(i).ends_with("出撃の結末"):
			picker.select(i)
			picker.item_selected.emit(i)
			break
	var options: Array = events._node().options
	_check(options[0].next == "end" and options[1].next == "wait", "修復した行以外の行き先を保つ")
	_press(events, "地図に戻る")
	await process_frame
	_check(Menu.press_item(editor, "作品の検査…"), "修復後に作品を検査し直す")
	var stale := false
	for i in rows.item_count:
		var issue: Dictionary = rows.get_item_metadata(i)
		if issue.get("id") == "start" and issue.has("choice_index"):
			stale = true
	_check(not stale, "再検査で選択肢の欠落が消える")
	var saved := _folder.path_join("fixed.json")
	await _choose(editor, "名前を付けて保存…", FileDialog.FILE_MODE_SAVE_FILE, saved)
	var reopened := Document.new()
	_check(reopened.open(saved) == OK and FileAccess.get_sha256(broken) == old_hash,
		"別名で保存した修復版を厳格に開け、元は同じバイトのまま")
	_check(reopened.export_portable(output) == OK and Document.new().open(output.path_join("シナリオ.json")) == OK,
		"修復版を配布用に書き出し、厳格な読込を通す")
	var old = editor.doc
	await _choose(editor, "開く…", FileDialog.FILE_MODE_OPEN_FILE, saved)
	_check(editor.doc != old and editor._path == saved and _press(editor, "試遊") and _played,
		"制作画面でも再読込後に試遊を開始する")


# 編集用の例外で、不正データや別種の参照切れまで開かない。
func _reject_invalid_files(editor: Control, data: Dictionary) -> void:
	var old = editor.doc
	var bad := _folder.path_join("bad.json")
	var damaged := data.duplicate(true)
	for value: Variant in [0, "", null]:
		damaged.events[0].nodes[0].options[0].next = value
		_write(bad, damaged)
		await _choose(editor, "開く…", FileDialog.FILE_MODE_OPEN_FILE, bad)
		_check(editor.doc == old, "選択肢の型不正や空欄は読込を拒否する")
	damaged.events[0].nodes[0].options[0].next = "gone"
	damaged.events[0].nodes.append({"id": "branch", "kind": "branch", "lua": "return true", "yes": "end", "no": "missing_branch"})
	_write(bad, damaged)
	await _choose(editor, "開く…", FileDialog.FILE_MODE_OPEN_FILE, bad)
	_check(editor.doc == old, "分岐の欠落も混じる作品は開かない")


func _choose(editor: Control, title: String, mode: FileDialog.FileMode, path: String) -> void:
	if not Menu.press_item(editor, title):
		_check(false, "ファイルメニューを操作できる: " + title)
		return
	await process_frame
	for chooser: FileDialog in editor.find_children("*", "FileDialog", true, false):
		if chooser.visible and chooser.file_mode == mode:
			chooser.file_selected.emit(path)
			await process_frame
			return
	_check(false, "ファイル選択窓を開ける: " + title)


func _write(path: String, data: Dictionary) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(JSON.stringify(data))
	file.close()


func _press(parent: Node, caption: String) -> bool:
	for button: Button in parent.find_children("*", "Button", true, false):
		if button.text == caption and button.is_visible_in_tree():
			button.pressed.emit()
			return true
	return false


func _check(ok: bool, message: String) -> bool:
	if ok:
		_passed += 1
	else:
		_failed += 1
		print("NG " + message)
	return ok
