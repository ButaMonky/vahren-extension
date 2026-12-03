# 戦略地図エディターの上書き保存（#506）：保存ボタン・Ctrl+S・未保存の印。
extends SceneTree

const Editor := preload("res://scripts/strategy/strategy_map_editor.gd")
const Data := preload("res://scripts/data_loader.gd")

var _passed := 0
var _failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.size = Vector2i(1920, 1080)
	var folder := "user://quick-save-%d/" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(folder)
	var target := ProjectSettings.globalize_path(folder.path_join("scenario.json"))
	var editor := Editor.new()
	editor.initial_data = Data.load_json("res://data/strategy/city_workshop.json")
	root.add_child(editor)
	await process_frame
	var save := editor.find_child("StrategyQuickSave", true, false) as Button
	var file_label := editor.find_child("StrategyEditorFile", true, false) as Label
	_check(save != null and save.tooltip_text.contains("Ctrl+S") and file_label != null, "保存ボタンとファイル名の欄がある")
	save.pressed.emit()
	await process_frame
	var dialog := _save_dialog(editor)
	_check(dialog != null, "まだ保存先がなければ、保存先を選ぶ窓が出る")
	if dialog != null:
		dialog.hide()
		dialog.file_selected.emit(target)
	await process_frame
	editor.refresh_title()
	_check(FileAccess.file_exists(target) and not editor._dirty and file_label.text == "scenario.json",
		"選んだ場所に保存し、ファイル名を出す")
	editor.doc.data.name = "上書きの試し"
	editor.mark_dirty()
	editor.refresh_title()
	_check(file_label.text.contains("未保存"), "変更すると未保存の印が出る")
	var key := InputEventKey.new()
	key.keycode = KEY_S
	key.ctrl_pressed = true
	key.pressed = true
	editor._shortcut_input(key)
	await process_frame
	var saved: Dictionary = Data.load_json(target)
	_check(_save_dialog(editor) == null and saved.get("name", "") == "上書きの試し" and not editor._dirty
		and not file_label.text.contains("未保存"), "Ctrl+S は窓を出さずに同じファイルへ上書きする")
	editor.doc.data.name = "ボタンで上書き"
	editor.mark_dirty()
	save.pressed.emit()
	await process_frame
	_check(Data.load_json(target).get("name", "") == "ボタンで上書き" and _save_dialog(editor) == null,
		"保存ボタンでも上書きする")
	editor.queue_free()
	await process_frame
	for file in DirAccess.get_files_at(folder):
		DirAccess.remove_absolute(folder.path_join(file))
	DirAccess.remove_absolute(folder)
	print("戦略地図の上書き保存　成功 %d、失敗 %d" % [_passed, _failed])
	quit(int(_failed != 0))


func _save_dialog(editor: Node) -> FileDialog:
	for child in editor.get_children():
		if child is FileDialog and child.file_mode == FileDialog.FILE_MODE_SAVE_FILE and not child.is_queued_for_deletion():
			return child
	return null


func _check(ok: bool, label: String) -> void:
	if ok:
		_passed += 1
	else:
		_failed += 1
		print("NG: " + label)
