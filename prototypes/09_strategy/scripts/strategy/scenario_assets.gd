# 戦略シナリオが参照する外部の地図・動き・演出素材を、選んだフォルダーにまとめる。
extends RefCounted

const Rig := preload("res://scripts/motion_rig.gd")
const Loader := preload("res://scripts/data_loader.gd")
const BattleCutscene := preload("res://scripts/battle_cutscene.gd")
const FILE_NAME := "シナリオ.json"
const PREFIX := "./assets/"

var problem := ""
var has_missing := false
var _copies: Dictionary = {}


# 外部参照を先に調べ、問題がなければ新しいフォルダーにだけ書く。
func export_folder(folder: String, data: Dictionary, write_scenario: Callable) -> Error:
	var payload := data.duplicate(true)
	payload.portable_assets = 1
	_update_paths(payload, _pack_external)
	if not problem.is_empty():
		return ERR_INVALID_DATA
	if DirAccess.dir_exists_absolute(folder) or FileAccess.file_exists(folder):
		problem = "同じ名前の作品フォルダーがあるため書き出せません。別の保存先を選んでください。"
		return ERR_ALREADY_EXISTS
	var result := DirAccess.make_dir_absolute(folder)
	if result != OK:
		problem = "新しい作品フォルダーを作れません。同じ名前のフォルダーがあれば、別の保存先を選んでください。"
		return result
	var assets := folder.path_join("assets")
	var created: PackedStringArray = []
	result = DirAccess.make_dir_absolute(assets)
	if result == OK:
		for entry: Dictionary in _copies.values():
			var target := folder.path_join(String(entry.relative).trim_prefix("./"))
			created.append(target)
			if entry.has("rig"):
				result = Rig.save_file(target, entry.rig)
			elif entry.has("map"):
				result = write_scenario.call(target, entry.map)
			else:
				result = DirAccess.copy_absolute(entry.source, target)
			if result != OK:
				problem = "素材をコピーできませんでした：" + String(entry.source)
				break
	if result == OK:
		result = write_scenario.call(folder.path_join(FILE_NAME), payload)
	if result != OK:
		for path: String in created:
			DirAccess.remove_absolute(path)
		DirAccess.remove_absolute(assets)
		DirAccess.remove_absolute(folder)
		if problem.is_empty():
			problem = "作品を書き出せませんでした。"
	return result


# 持ち運び用の明示した参照だけを、新しいシナリオの場所から開く。
func resolve(data: Dictionary, root: String, allow_missing := false) -> void:
	_update_paths(data, _resolve_path.bind(root, allow_missing))


# 欠落した戦場ごとに拠点と指定欄を個別に示す。
static func missing_maps(data: Dictionary, root: String) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for base: Dictionary in data.get("bases", []):
		var maps: Variant = base.get("maps")
		if not maps is Dictionary:
			continue
		for slot: Variant in maps:
			var path: Variant = maps[slot]
			if not path is String or path.is_empty() or FileAccess.file_exists(Loader.battle_map_path(path)):
				continue
			var original := stored_path(path, root)
			var season := "標準" if slot == "default" else str(slot)
			result.append({"route": "repair_map", "id": base.id, "slot": str(slot),
				"kind": "map", "path": path, "original_path": original,
				"message": "拠点「%s」／戦う地図（%s）　%s" % [base.name, season, original]})
	return result


# 作品の assets 直下に読み替えた参照を、保存時の表記で表示する。
static func stored_path(path: String, root: String) -> String:
	var assets := root.path_join("assets") + "/"
	if not root.is_empty() and path.begins_with(assets) and path.trim_prefix(assets) == path.get_file():
		return PREFIX + path.get_file()
	return path


# 修復に使う地図はゲーム用の書き出しに限り、埋め込み演出も検査する。
func replacement_map_problem(path: String) -> String:
	if not FileAccess.file_exists(path):
		return "指定した戦場ファイルが見つかりません。"
	var map: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not map is Dictionary or map.get("format") != "vahren-map" or map.has("editor_layers"):
		return "マップエディターから書き出したゲーム用の地図を選んでください。"
	var version: Variant = map.get("version")
	if version != 1 and version != 2:
		return "マップエディターから書き出したゲーム用の地図を選んでください。"
	_check_battle_map(ProjectSettings.globalize_path(path).simplify_path())
	return problem


# 持ち運び用フォルダーで保存し直すときも、同じ素材は相対参照で書く。
static func retain_relative_paths(data: Dictionary, root: String) -> void:
	_update_paths(data, func(path: String, _kind: String) -> String:
		return stored_path(path, root))


# ファイルを参照する欄だけを列挙する。技・イベントのつながりなどのIDは対象外。
static func _update_paths(data: Dictionary, convert: Callable) -> void:
	_change(data, "map_image", "image", convert)
	for base: Dictionary in data.get("bases", []):
		var maps: Variant = base.get("maps")
		if maps is Dictionary:
			for season: Variant in maps:
				_change(maps, season, "map", convert)
	for unit: Dictionary in data.get("unit_defs", {}).values():
		_change(unit, "motion", "rig", convert)
	for person: Dictionary in data.get("persons", []):
		_change(person, "leader_motion", "rig", convert)
	for event: Dictionary in data.get("events", []):
		for node: Dictionary in event.nodes:
			if node.kind == "shot":
				BattleCutscene.change_sources(node.shot, convert)


# 空の参照は追加しない。
static func _change(owner: Dictionary, key: Variant, kind: String, convert: Callable) -> void:
	var value: Variant = owner.get(key)
	if value is String and not value.is_empty():
		owner[key] = convert.call(value, kind)


# ゲーム本体の相対参照と res:// は別環境にもある。外部ファイルだけをコピーする。
func _pack_external(path: String, kind: String) -> String:
	if path.begins_with("res://") or (not path.is_absolute_path() and not path.begins_with("user://")):
		return path
	return _plan_copy(ProjectSettings.globalize_path(path).simplify_path(), kind)


# 同じ素材の参照は一つにまとめ、異なるフォルダーにある同名の素材を区別する。
func _plan_copy(path: String, kind: String) -> String:
	if not problem.is_empty():
		return path
	var key := kind + "|" + path
	if _copies.has(key):
		return _copies[key].relative
	if not FileAccess.file_exists(path):
		problem = "作品に必要な素材が見つかりません：" + path
		return path
	var extension := path.get_extension().to_lower()
	if extension.is_empty() or not extension.is_valid_filename():
		problem = "素材の拡張子を確認してください：" + path
		return path
	var relative := "%s%04d.%s" % [PREFIX, _copies.size() + 1, extension]
	var entry := {"source": path, "relative": relative}
	_copies[key] = entry
	if kind == "rig":
		var rig := Rig.load_file(path)
		if rig.is_empty():
			problem = "動きのJSONを開けません：" + path
			return path
		_update_rig_images(rig, _pack_rig_image.bind(path))
		entry.rig = rig
	elif kind == "map":
		_pack_battle_map(path, entry)
	return relative


# 戦闘の台本の素材も、地図と同じ assets フォルダーで開けるようにする。
func _pack_battle_map(path: String, entry: Dictionary) -> void:
	var map: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not map is Dictionary:
		return
	var shots := BattleCutscene.map_shots(map)
	if shots.is_empty():
		return
	var resolved := BattleCutscene.resolve_map(map, path)
	if not resolved.problem.is_empty():
		problem = resolved.problem
		return
	for shot: Dictionary in shots:
		BattleCutscene.change_sources(shot, func(source: String, asset_kind: String) -> String:
			var packed := _pack_external(source, asset_kind)
			return "./" + packed.get_file() if packed.begins_with(PREFIX) else packed)
	entry.map = map


# 動きのJSONから、手前・奥・表情・口で使う画像を集める。
static func _update_rig_images(rig: Dictionary, convert: Callable) -> void:
	for part: Dictionary in rig.parts:
		for field: String in ["image", "image_far"]:
			if not String(part.get(field, "")).is_empty():
				part[field] = convert.call(part[field])
	for field: String in ["expressions", "mouths"]:
		for choice: Dictionary in rig.get(field, {}).values():
			for id: String in choice:
				choice[id] = convert.call(choice[id])


# 動きのファイルと画像は同じ assets の中に置く。
func _pack_rig_image(image: String, rig: String) -> String:
	var path := Rig.image_path(rig, image)
	if path.begins_with("res://"):
		return path
	var packed := _pack_external(path, "image")
	return packed.get_file() if packed.begins_with(PREFIX) else packed


# 別の場所を指す相対参照や不足した素材は、試遊前に見つける。
func _resolve_path(path: String, kind: String, root: String, allow_missing: bool) -> String:
	if not path.begins_with("./"):
		return path
	var leaf := path.trim_prefix(PREFIX)
	if not path.begins_with(PREFIX) or leaf != path.get_file() or not leaf.is_valid_filename() or leaf in [".", ".."]:
		if problem.is_empty():
			problem = "持ち運び用の素材の場所が正しくありません：" + path
		return path
	var absolute := root.path_join("assets").path_join(leaf)
	if problem.is_empty():
		if not FileAccess.file_exists(absolute):
			if allow_missing and kind == "map":
				has_missing = true
			else:
				problem = "作品のフォルダーに素材が見つかりません：" + path
		elif kind == "rig":
			var rig := Rig.load_file(absolute)
			if rig.is_empty():
				problem = "作品の動きのJSONを開けません：" + path
			else:
				_update_rig_images(rig, _check_rig_image.bind(absolute))
		elif kind == "map":
			_check_battle_map(absolute)
	return absolute


# 戦闘の演出も、作品を開いた時点で必要な部品を確かめる。
func _check_battle_map(path: String) -> void:
	var map: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not map is Dictionary:
		return
	var resolved := BattleCutscene.resolve_map(map, path)
	if not resolved.problem.is_empty():
		problem = resolved.problem
		return
	for shot: Dictionary in BattleCutscene.map_shots(map):
		BattleCutscene.change_sources(shot, func(source: String, kind: String) -> String:
			if problem.is_empty() and kind == "rig" and not source.begins_with("res://"):
				var rig := Rig.load_file(source)
				if rig.is_empty():
					problem = "戦闘の演出の動きを開けません：" + source
				else:
					_update_rig_images(rig, _check_rig_image.bind(source))
			return source)


# 動きのJSONだけが残った場合も、足りない部品を開く前に案内する。
func _check_rig_image(image: String, rig: String) -> String:
	if problem.is_empty() and not image.begins_with("res://"):
		if image != image.get_file() or image in [".", ".."] or not image.is_valid_filename():
			problem = "作品の動きの部品の場所が正しくありません：" + image
		elif not FileAccess.file_exists(Rig.image_path(rig, image)):
			problem = "作品の動きの部品が見つかりません：" + image
	return image
