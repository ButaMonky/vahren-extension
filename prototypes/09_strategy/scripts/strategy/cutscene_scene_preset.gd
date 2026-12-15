# 作成窓の設定プリセットとは別に、一つの編集面を保存する。
extends RefCounted

const Cuts := preload("cutscene_sample.gd")
const DIRECTORY := "user://cutscene_scene_presets"


static func path_for(caption: String, tag: String) -> String:
	return DIRECTORY.path_join(JSON.stringify([tag,caption]).sha256_text()+".scene")


# 右クリック時には名前とラベルだけを読み、帯は選ばれた時に読み込む。
static func add_menu(parent: PopupMenu, title: String, id: int, board: Control) -> void:
	var menu := PopupMenu.new()
	parent.add_submenu_node_item(title,menu,id)
	var owner: Dictionary = board.shot
	var entries := {}
	if DirAccess.dir_exists_absolute(DIRECTORY):
		for file in DirAccess.get_files_at(DIRECTORY):
			if not file.ends_with(".scene"):
				continue
			var path := DIRECTORY.path_join(file)
			var input := FileAccess.open(path,FileAccess.READ)
			if not input:
				continue
			var header: Variant = JSON.parse_string(input.get_line())
			if not header is Array or header.size()!=2 or not header[0] is String or not header[1] is String:
				continue
			var tag: String = header[0]
			var caption: String = header[1]
			if path_for(caption,tag)==path:
				entries[[tag,caption]] = path
	var names := entries.keys()
	names.sort_custom(func(a,b): return a[1]<b[1] if a[0]==b[0] else a[0]<b[0])
	var folders := {}
	for pair: Array in names:
		var branch := menu
		for part in pair[0].split("\\",false):
			var key := [branch.get_instance_id(),part]
			if not folders.has(key):
				var child := PopupMenu.new()
				branch.add_submenu_node_item(part,child)
				folders[key] = child
			branch = folders[key]
		if not branch.index_pressed.is_connected(_choose.bind(branch,board,owner)):
			branch.index_pressed.connect(_choose.bind(branch,board,owner))
		branch.add_item(pair[1])
		branch.set_item_metadata(branch.item_count-1,entries[pair])
	parent.set_item_disabled(parent.item_count-1,entries.is_empty() or owner.is_empty())


static func _choose(index: int, menu: PopupMenu, board: Control, owner: Dictionary) -> void:
	if not is_instance_valid(board) or not is_same(board.shot,owner):
		return
	var path: Variant = menu.get_item_metadata(index)
	if not path is String:
		return
	var input := FileAccess.open(path,FileAccess.READ)
	if input:
		input.get_line()
		var model: Variant = input.get_var(false)
		if model is Dictionary and model.get("scene_name") is String and model.get("scene_settings") is Dictionary and Cuts.validate(model).is_empty():
			board._navigation.add_preset(board,model)
			return
	board._show_track_status("シーンのプリセットを読み込めませんでした。")


static func register(board: Control, host: Window, source: Dictionary, caption: String, tag: String) -> void:
	if caption.is_empty():
		return
	var model := source.duplicate()
	model.erase("editor_scenes")
	model = model.duplicate(true)
	model.scene_name = caption
	var settings := preload("cutscene_scene_dialog.gd")._settings(model)
	settings.label = tag
	model.scene_settings = settings
	var problem := Cuts.validate(model)
	if not problem.is_empty():
		board._show_track_status(problem)
		return
	var path := path_for(caption,tag)
	if not FileAccess.file_exists(path):
		_save(board,path,model)
		return
	var confirm := ConfirmationDialog.new()
	confirm.name = &"StoryScenePresetOverwrite"
	confirm.title = "プリセットを作成 - シーン"
	confirm.dialog_text = "同じ名前のプリセットが存在します。上書きしますか？"
	confirm.cancel_button_text = "キャンセル"
	confirm.force_native = host != board.get_window()
	host.add_child(confirm)
	board.tree_exiting.connect(confirm.queue_free,CONNECT_ONE_SHOT)
	confirm.confirmed.connect(_save.bind(board,path,model))
	confirm.confirmed.connect(confirm.queue_free)
	confirm.canceled.connect(confirm.queue_free)
	confirm.popup_centered()


static func _save(board: Control, path: String, model: Dictionary) -> void:
	if DirAccess.make_dir_recursive_absolute(DIRECTORY)==OK:
		var output := FileAccess.open(path+".tmp",FileAccess.WRITE)
		if output:
			var header := JSON.stringify([model.scene_settings.label,model.scene_name])
			var stored := output.store_line(header) and output.store_var(model,false)
			output.close()
			if stored and DirAccess.rename_absolute(path+".tmp",path)==OK:
				return
	board._show_track_status("シーンのプリセットを保存できませんでした。")
