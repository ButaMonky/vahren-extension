# 最近の地図の一覧と、未保存の地図だけを残す定期バックアップ。
extends RefCounted
const GimmickSprites := preload("res://scripts/gimmick_sprite_assets.gd")
const TerrainAssets := preload("res://scripts/terrain_map_assets.gd")
const ObjectLoops := preload("res://scripts/object_loop_assets.gd")
const MapBackdrop := preload("res://scripts/map_backdrop.gd")
var recent_path := "user://editor_recent.json"
var backup_dir := "user://editor_backups"
var paths: Array[String] = []
var menu := MenuButton.new()
var editor

# ゲーム用と作業用が同じ名前でも、拡張子で区別する。
static func is_work_path(path: String) -> bool:
	return path.to_lower().ends_with(".work.json")

# 同じフォルダーに置く作業ファイルの名前を作る。
static func work_path_for(path: String) -> String:
	if path.is_empty() or is_work_path(path): return path
	var base := path.get_basename() if path.to_lower().ends_with(".json") else path
	return base + ".work.json"

# 作業ファイル名から通常の地図の名前を取り出す。
static func game_path_for(path: String) -> String:
	if is_work_path(path): return path.left(-".work.json".length()) + ".json"
	return path

# レイヤーを含む作業用の辞書は、通常の地図の書き出しとは独立して組み立てる。
func work_text(model: Dictionary = {}) -> String:
	editor._height_ui.palette.flush_selection()
	if model.is_empty(): model = editor.map_for_save()
	model.erase(ObjectLoops.ORIGIN)
	model.erase(TerrainAssets.ORIGIN)
	model.erase(MapBackdrop.SOURCE)
	model.editor_palette_group = editor._height_ui.palette.active_group
	var area:=preload("../map_footprint.gd").ground_bounds(editor.map)
	if editor.trim_void and area.size!=Vector2i(editor.map.width,editor.map.height):
		model["editor_layers"]=preload("resize_map.gd").layer_data(editor,area.size,-area.position)
	else: model["editor_layers"] = editor.layer_stack.export_layers(editor.map.width*editor.map.height>=65536)
	if editor.doc_i>=0 and not editor.docs[editor.doc_i].channels.is_empty(): model.editor_channels=editor.docs[editor.doc_i].channels
	if editor.doc_i>=0 and not editor.path_tool.paths().is_empty():
		model.editor_paths=editor.path_tool.paths().duplicate(true)
		if editor.trim_void:
			for path in model.editor_paths:
				for line in path.lines:
					for n in line.nodes: n[0]-=area.position.x; n[1]-=area.position.y
	if editor.doc_i>=0 and not editor.guides.items().is_empty():
		var guides: Array=editor.guides.items().duplicate(true)
		if editor.trim_void:
			for g in guides: g[1]-=area.position[int(g[0])]
		model.editor_guides=guides
	if editor.map.width*editor.map.height>=65536: model.editor_layers=preload("work_archive.gd").pack(model.editor_layers)
	return JSON.stringify(model, "", false, true)

# 開いた地図が既に持つ素材は、別名の作業ファイルやバックアップにも添える。
func write_work(path: String, adopt_terrain_origin := false) -> String:
	var model: Dictionary = editor.map_for_save()
	var plan := GimmickSprites.plan_map(model, "", false, true)
	var problem: String = plan.problem
	if problem.is_empty():
		problem = ObjectLoops.preserve_existing(model, path)
	if problem.is_empty():
		var terrain := TerrainAssets.plan_map(model, "", false)
		problem = terrain.problem
		plan.sheets.merge(terrain.sheets)
	var backdrop := MapBackdrop.plan_map(model)
	if problem.is_empty():
		plan.sheets.merge(backdrop.sheets)
		problem = GimmickSprites.write_sheets(plan.sheets, path)
	if problem.is_empty() and not write_text(path, work_text(model)):
		problem = "地図の書き込みに失敗しました。"
	# 保存した後は、地図の隣に置いた遠景を読む（選んだ元の画像を動かしても消えない）。
	if problem.is_empty() and adopt_terrain_origin and not backdrop.sheets.is_empty():
		editor.map.backdrop_image = MapBackdrop.image_ref(model)
		editor.map.backdrop_source = MapBackdrop.Paths.adjacent_asset_path(path, editor.map.backdrop_image, true)
	if problem.is_empty() and adopt_terrain_origin and model.has(TerrainAssets.FIELD):
		editor.map._terrain_asset_model = {"world": editor.map.world,
			TerrainAssets.FIELD: model[TerrainAssets.FIELD], TerrainAssets.ORIGIN: path}
		editor._sync_world_assets()
	return problem

# 一時ファイルを書き終えてから差し替え、失敗時は元のファイルを保つ。
func write_text(path: String, content: String) -> bool:
	var temp := path + ".%s.tmp" % str(Time.get_ticks_usec())
	var file := FileAccess.open(temp, FileAccess.WRITE)
	if file == null: return false
	file.store_string(content)
	file.flush()
	var error := file.get_error()
	file.close()
	if error == OK and DirAccess.rename_absolute(temp, path) == OK: return true
	DirAccess.remove_absolute(temp)
	return false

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
	var base: String = game_path_for(editor.current_path).get_file().get_basename()
	if base.is_empty(): base = "untitled"
	var now := Time.get_datetime_string_from_system()
	var stamp := now.replace("-","").replace(":","").replace("T","_")
	var stem := dir.path_join(base+"_"+stamp)
	var path := stem+".work.json"
	var seq := -1
	for file in DirAccess.get_files_at(dir):
		if file == path.get_file(): seq = maxi(seq,0)
		elif file.begins_with(stem.get_file()+"_") and file.ends_with(".work.json"):
			seq = maxi(seq,int(file.trim_suffix(".work.json").get_slice("_",file.count("_"))))
	if seq >= 0: path = stem+"_%03d.work.json" % (seq+1)
	var problem := write_work(path)
	if not problem.is_empty():
		editor._message("バックアップを保存できません。" + problem)
		return
	var entries := []
	var pattern := RegEx.new()
	pattern.compile("_(\\d{8}_\\d{6})(?:_(\\d+))?(?:\\.work)?\\.json$")
	for file in DirAccess.get_files_at(dir):
		var hit := pattern.search(file)
		if hit: entries.append([hit.get_string(1),int(hit.get_string(2)),file])
	entries.sort_custom(func(a,b): return a[0]<b[0] if a[0]!=b[0] else a[1]<b[1])
	for i in maxi(0,entries.size()-20): DirAccess.remove_absolute(dir.path_join(entries[i][2]))
	editor._message("バックアップしました "+now.substr(11,5))
