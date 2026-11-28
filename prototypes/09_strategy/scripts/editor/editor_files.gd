# 最近の地図の一覧と、未保存の地図だけを残す定期バックアップ。
extends RefCounted
var recent_path := "user://editor_recent.json"
var backup_dir := "user://editor_backups"
var paths: Array[String] = []
var menu := MenuButton.new()
var editor

# 一覧を読み、三分間隔のタイマーを開始する。
func setup(ed) -> void:
	editor = ed
	if FileAccess.file_exists(recent_path):
		var saved = JSON.parse_string(FileAccess.get_file_as_string(recent_path))
		if saved is Array:
			for path in saved:
				if path is String and not paths.has(path) and paths.size()<9: paths.append(path)
	menu.text = "最近"
	menu.get_popup().id_pressed.connect(_selected)
	_refresh()
	var timer := Timer.new()
	editor.add_child(timer)
	timer.timeout.connect(backup)
	timer.start(180)

# 履歴を重複させず先頭に追加する。
func remember(path: String) -> void:
	path = ProjectSettings.localize_path(path)
	paths.erase(path)
	paths.push_front(path)
	paths.resize(mini(9,paths.size()))
	_store()

# 最近の一覧を記録する。
func _store() -> void:
	var f := FileAccess.open(recent_path,FileAccess.WRITE)
	if f: f.store_string(JSON.stringify(paths))
	_refresh()

# ファイル名と完全なパスをメニューに反映する。
func _refresh() -> void:
	var pop := menu.get_popup()
	pop.clear()
	for path in paths:
		pop.add_item(path.get_file(),pop.item_count)
		pop.set_item_tooltip(pop.item_count-1,ProjectSettings.globalize_path(path))
	pop.add_separator()
	pop.add_item("バックアップを開く…",100)

# 履歴またはバックアップから地図を選ぶ。
func _selected(i: int) -> void:
	if i == 100:
		editor.confirm_open(editor._open_dialog.bind(true))
	elif not FileAccess.file_exists(paths[i]):
		editor._message("ファイルが見つかりません：" + paths[i])
		paths.remove_at(i)
		_store()
	else:
		editor.confirm_open(editor._open_path.bind(paths[i]))

# 書き込み完了を確認してから古い地図を整理する。
func backup() -> void:
	if not editor.dirty: return
	var dir := ProjectSettings.globalize_path(backup_dir)
	if DirAccess.make_dir_recursive_absolute(dir) != OK:
		editor._message("バックアップフォルダーを作成できません")
		return
	var base: String = editor.current_path.get_file().get_basename()
	if base.is_empty(): base = "untitled"
	var now := Time.get_datetime_string_from_system()
	var stamp := now.replace("-","").replace(":","").replace("T","_")
	var stem := dir.path_join(base+"_"+stamp)
	var path := stem+".json"
	var seq := -1
	for file in DirAccess.get_files_at(dir):
		if file == path.get_file(): seq = maxi(seq,0)
		elif file.begins_with(stem.get_file()+"_") and file.ends_with(".json"):
			seq = maxi(seq,int(file.get_basename().get_slice("_",file.get_basename().count("_"))))
	if seq >= 0: path = stem+"_%03d.json" % (seq+1)
	var f := FileAccess.open(path+".tmp",FileAccess.WRITE)
	if f == null: return
	f.store_string(editor.BattleMap.dict_to_text(editor.map_for_save()))
	f.flush()
	var err := f.get_error()
	f.close()
	if err != OK or DirAccess.rename_absolute(path+".tmp",path) != OK:
		editor._message("バックアップを保存できません")
		return
	var entries := []
	var pattern := RegEx.new()
	pattern.compile("_(\\d{8}_\\d{6})(?:_(\\d+))?\\.json$")
	for file in DirAccess.get_files_at(dir):
		var hit := pattern.search(file)
		if hit: entries.append([hit.get_string(1),int(hit.get_string(2)),file])
	entries.sort_custom(func(a,b): return a[0]<b[0] if a[0]!=b[0] else a[1]<b[1])
	for i in maxi(0,entries.size()-20): DirAccess.remove_absolute(dir.path_join(entries[i][2]))
	editor._message("バックアップしました "+now.substr(11,5))
