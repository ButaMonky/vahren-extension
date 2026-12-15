# 開発版の単体シーン。素材は参照のまま、Rootの他のシーンは含めない。
extends RefCounted

const Cuts := preload("cutscene_sample.gd")
const EXT := "vscene"


static func snapshot(source: Dictionary, caption: String) -> Dictionary:
	var model := source.duplicate()
	model.erase("editor_scenes")
	model = model.duplicate(true)
	model.scene_name = caption
	model.scene_settings = preload("cutscene_scene_dialog.gd")._settings(model)
	return model


# プリセット一覧で使う名前とラベルは先頭の1行だけで読める。
static func write_scene(path: String, model: Dictionary) -> bool:
	var temp := path+"."+str(Time.get_ticks_usec())+".tmp"
	var output := FileAccess.open(temp,FileAccess.WRITE)
	if not output:
		return false
	var header := JSON.stringify([model.scene_settings.get("label",""),model.scene_name])
	var stored := output.store_line(header) and output.store_var(model,false)
	output.close()
	if stored and DirAccess.rename_absolute(temp,path)==OK:
		return true
	DirAccess.remove_absolute(temp)
	return false


static func read_scene(path: String) -> Dictionary:
	var input := FileAccess.open(path,FileAccess.READ)
	if not input:
		return {}
	var header: Variant = JSON.parse_string(input.get_line())
	if not header is Array or header.size()!=2:
		return {}
	var model: Variant = input.get_var(false)
	if not model is Dictionary or not model.get("scene_name") is String or not model.get("scene_settings") is Dictionary:
		return {}
	if model.has("editor_scenes") or not Cuts.validate(model).is_empty():
		return {}
	return model


static func choose(board: Control, host: Window, track: Dictionary, saving: bool, title: String) -> void:
	if board._media_import_thread != null:
		return
	board._finish_current_gesture()
	board.pause()
	var owner: Dictionary = board.shot
	var model := snapshot(track.get("shot",owner),board._scene_title(track)) if saving else {}
	var dialog := FileDialog.new()
	dialog.name = &"StorySceneFile"
	dialog.access = FileDialog.ACCESS_FILESYSTEM
	dialog.file_mode = FileDialog.FILE_MODE_SAVE_FILE if saving else FileDialog.FILE_MODE_OPEN_FILE
	dialog.add_filter("*."+EXT,"シーンファイル")
	dialog.title = title
	dialog.use_native_dialog = true
	host.add_child(dialog)
	if saving:
		dialog.current_file = String(model.scene_name).validate_filename().left(100)+"."+EXT
	board.tree_exiting.connect(dialog.queue_free,CONNECT_ONE_SHOT)
	dialog.canceled.connect(dialog.queue_free)
	dialog.file_selected.connect(func(path: String):
		dialog.queue_free()
		if not is_instance_valid(board) or not is_same(board.shot,owner):
			return
		if saving:
			if path.get_extension().to_lower()!=EXT or not Cuts.validate(model).is_empty() or not write_scene(path,model):
				board._show_track_status("シーンを保存できませんでした。")
		else:
			_add(board,PackedStringArray([path])))
	dialog.popup_centered_clamped(Vector2i(780,520),0.9)


# ほかのパネルの素材ドロップは元の経路へ渡す。
static func drop_on_list(board: Control, host: Window, paths: PackedStringArray) -> bool:
	var panel: Control = board._scenes
	if not host or not panel.is_visible_in_tree() or host!=panel.get_window() or board.shot.is_empty():
		return false
	var hovered := host.gui_get_hovered_control()
	if host==board.get_window() and hovered!=panel and (not hovered or not panel.is_ancestor_of(hovered)):
		return false
	var count := 0
	for path in paths:
		if path.get_extension().to_lower()==EXT:
			count += 1
	if count==0:
		return false
	if count!=paths.size():
		board._show_track_status("シーンと素材は別々にドロップしてください。")
	else:
		_add(board,paths)
	return true


static func _add(board: Control, paths: PackedStringArray) -> void:
	if board._media_import_thread!=null:
		board._show_track_status("素材を取り込み中です。")
		return
	var models: Array[Dictionary] = []
	for path in paths:
		var model := read_scene(path)
		if model.is_empty():
			board._show_track_status("シーンを読み込めませんでした。 "+path.get_file())
			return
		models.append(model)
	for model in models:
		board._navigation.add_preset(board,model,"シーンをファイルから作成")
