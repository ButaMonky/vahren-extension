# テスト戦闘の編成画面（test_battle_picker.gd）で、大きな戦場のファイルを速く読むための道具（#2116）。
#   ・読んだ戦場は、Godot の保存形式（store_var）で user://test_battle_cache/ に写しておく。次からはそちらを読む
#     （JSON を読み解くより 2〜3 倍速い）。元のファイルの更新時刻と大きさが変わっていたら、写しは使わない。
#   ・読んだ結果は Engine の meta にも覚えておき、戦闘から戻ったときは読み直さない（場面を替えても残る）。
#   ・read() は裏の処理（Thread）から呼んでよい。画面の部品には触らない。
#   写しは作者の PC の中（user://）にだけでき、作品のデータには入らない。消しても次に読むとき作り直す。
extends RefCounted

const Loader := preload("res://scripts/data_loader.gd")
const SquadBuilder := preload("res://scripts/test_battle_squads.gd")
const CACHE_DIR := "user://test_battle_cache"
const CACHE_FORMAT := 1          # 写しの形を変えたら上げる（古い写しは使わない）
const MEMORY_KEY := "test_battle_picker_stage"
const TEST_UNITS := "res://data/test_units.json"


# 覚えている戦場（戦闘から戻ったとき用）。ファイル名と更新時刻が合わなければ {}。
static func remembered(file: String, time: int) -> Dictionary:
	var memo: Variant = Engine.get_meta(MEMORY_KEY, {})
	if memo is Dictionary and memo.get("file") == file and memo.get("time") == time:
		return memo
	return {}


static func remember(loaded: Dictionary) -> void:
	if not loaded.get("stage", {}).is_empty():
		Engine.set_meta(MEMORY_KEY, loaded)
	elif Engine.has_meta(MEMORY_KEY):
		Engine.remove_meta(MEMORY_KEY)


static func cache_path(file: String) -> String:
	return CACHE_DIR.path_join(file.get_basename() + ".bin")


# 戦場のファイルを読み、兵種と属性の一覧まで作る。写しがあれば写しを読む。
#   返す物：{"file", "time", "stage", "units", "attributes", "raw", "from_json"}。raw は写しに書く元（from_json のときだけ）。
static func read(file: String) -> Dictionary:
	var path := "res://data/" + file
	var time := FileAccess.get_modified_time(path)
	var size := _size_of(path)
	var raw: Variant = _read_copy(file, time, size)
	var from_json := raw == null
	if from_json:
		raw = Loader.load_json(path)
	var stage: Dictionary = raw if raw is Dictionary else {}
	var units := {}
	var attributes := {}
	if not stage.is_empty():
		var extra: Variant = Loader.load_json(TEST_UNITS)
		stage = SquadBuilder.with_test_units(stage, extra.get("units", {}) if extra is Dictionary and extra.get("units") is Dictionary else {})
		units = Loader.units_for(stage)
		var attrs: Variant = stage.get("_attributes")
		attributes = attrs if attrs is Dictionary else Loader.UnitStats.load_attributes()
	return {"file": file, "time": time, "size": size, "stage": stage, "units": units, "attributes": attributes,
		"raw": raw if from_json and raw is Dictionary else null, "from_json": from_json}


# 読んだ元（JSON を読み解いた物）を写しに書く。裏の処理から呼んでよい。
static func write_copy(file: String, time: int, size: int, raw: Dictionary) -> bool:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(CACHE_DIR))
	var out := FileAccess.open(cache_path(file), FileAccess.WRITE)
	if out == null:
		return false
	out.store_var([CACHE_FORMAT, file, time, size])
	out.store_var(raw)
	out.close()
	return true


static func _read_copy(file: String, time: int, size: int) -> Variant:
	var path := cache_path(file)
	if not FileAccess.file_exists(path):
		return null
	var input := FileAccess.open(path, FileAccess.READ)
	if input == null:
		return null
	var head: Variant = input.get_var()
	if not head is Array or head != [CACHE_FORMAT, file, time, size]:
		return null
	var raw: Variant = input.get_var()
	return raw if raw is Dictionary else null


static func _size_of(path: String) -> int:
	var f := FileAccess.open(path, FileAccess.READ)
	return f.get_length() if f != null else -1
