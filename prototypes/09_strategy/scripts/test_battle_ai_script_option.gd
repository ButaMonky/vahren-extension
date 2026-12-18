extends RefCounted

# テスト戦闘の編成画面で選ぶ「AI の台本」（Lua）。戦場データの ai_scripts を陣営ごとに差し替える。
# 保存する値（setup.ai_script の味方・敵の順）："default"＝戦場の設定どおり、"none"＝なし、
# "file:パス"＝そのファイル。表示名ではなくこの値を保存する。
const DEFAULT := "default"
const NONE := "none"
const FILE_PREFIX := "file:"
const EXTRA_DIRS := ["res://data/ai", "user://ai"]


# 保存された値を陣営ごとに読む。未設定・不正な値は「戦場の設定どおり」。
static func values(setup: Dictionary) -> Array[String]:
	var result: Array[String] = [DEFAULT, DEFAULT]
	var saved: Variant = setup.get("ai_script")
	if saved is Array and saved.size() == 2:
		for team in 2:
			var v: Variant = saved[team]
			if v is String and (v == NONE or (v.begins_with(FILE_PREFIX) and v.length() > FILE_PREFIX.length())):
				result[team] = v
	return result


# 戦場データのその陣営の台本の名前（label か path のファイル名）。無ければ ""。
static func stage_label(stage: Dictionary, team: int) -> String:
	var scripts: Variant = stage.get("ai_scripts")
	if not (scripts is Dictionary):
		return ""
	var entry: Variant = (scripts as Dictionary).get(str(team))
	if not (entry is Dictionary):
		return ""
	var label: Variant = entry.get("label")
	if label is String and not label.strip_edges().is_empty():
		return label.strip_edges()
	var path: Variant = entry.get("path")
	if path is String and not path.is_empty():
		return path.get_file()
	return "ソース直書き" if entry.has("source") else ""


# 選択肢の一覧：[{"value": 保存する値, "label": 表示名}]。先頭は戦場の設定どおり、次がなし、その後に .lua をファイル名順。
static func options(stage: Dictionary, team: int) -> Array[Dictionary]:
	var name := stage_label(stage, team)
	var result: Array[Dictionary] = [
		{"value": DEFAULT, "label": "戦場の設定どおり" + ("（%s）" % name if not name.is_empty() else "")},
		{"value": NONE, "label": "なし（組み込みの作戦だけ）"}]
	var found: Array[String] = []
	for dir in _search_dirs(stage):
		if not DirAccess.dir_exists_absolute(dir):
			continue
		for file in DirAccess.get_files_at(dir):
			if file.get_extension().to_lower() == "lua":
				var full := dir.path_join(file)
				if not found.has(full):
					found.append(full)
	found.sort_custom(func(a: String, b: String) -> bool:
		var fa := a.get_file()
		var fb := b.get_file()
		return a < b if fa == fb else fa < fb)
	for full in found:
		result.append({"value": FILE_PREFIX + full, "label": full.get_file()})
	return result


# 探す場所：戦場の台本と同じフォルダー、res://data/ai、user://ai（重複なし）。
static func _search_dirs(stage: Dictionary) -> Array[String]:
	var dirs: Array[String] = []
	var scripts: Variant = stage.get("ai_scripts")
	if scripts is Dictionary:
		var root := String(stage.get("_ai_script_root", ""))
		if root.is_empty():
			root = "res://data"
		for key in (scripts as Dictionary):
			var entry: Variant = (scripts as Dictionary)[key]
			var path: Variant = entry.get("path") if entry is Dictionary else null
			if path is String and not path.is_empty():
				var full: String = path if (path.begins_with("res://") or path.begins_with("user://") or path.is_absolute_path()) else root.path_join(path)
				var dir := full.get_base_dir()
				if not dirs.has(dir):
					dirs.append(dir)
	for dir: String in EXTRA_DIRS:
		if not dirs.has(dir):
			dirs.append(dir)
	return dirs


# 選択欄の番号。一覧に無い値（ファイルが消えた等）は 0（戦場の設定どおり）。
static func index_of(list: Array[Dictionary], value: String) -> int:
	for i in list.size():
		if list[i].value == value:
			return i
	return 0


# 戦闘データの ai_scripts を書き換える。元の戦場のキャッシュと辞書を共有しない。
static func apply(battle: Dictionary, setup: Dictionary) -> void:
	var chosen := values(setup)
	if chosen == [DEFAULT, DEFAULT]:
		return
	var scripts: Dictionary = (battle.ai_scripts as Dictionary).duplicate() if battle.get("ai_scripts") is Dictionary else {}
	for team in 2:
		if chosen[team] == NONE:
			scripts.erase(str(team))
		elif chosen[team].begins_with(FILE_PREFIX):
			scripts[str(team)] = {"path": chosen[team].substr(FILE_PREFIX.length())}
	battle["ai_scripts"] = scripts
