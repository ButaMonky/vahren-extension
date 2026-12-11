# 作品ごとに読んだ台詞を覚える。戦略のセーブとは別に保ち、下見ではファイルへ書かない。
extends RefCounted

var _path := ""
var _section := ""
var _seen := {}


# 同梱作品のIDを優先し、IDのない作品はプレイヤー勢力を除いた内容で区別する。
static func work_key(project: Dictionary, supplied: String) -> String:
	if not supplied.is_empty():
		return supplied
	var portable: Variant = project.get("portable_work_id")
	if portable is String and portable.length() == 32 and portable == portable.to_lower() \
			and portable.is_valid_hex_number() and portable[0] not in ["+", "-"]:
		return "portable:" + portable
	if project.is_empty():
		return ""
	var authored := project.duplicate(true)
	var factions: Variant = authored.get("factions", [])
	if factions is Array:
		for faction: Variant in factions:
			if faction is Dictionary:
				faction.erase("player")
	# 保存を開き直すとJSONの整数もfloatになるため、同じ数の種類にそろえる。
	var normalized: Variant = JSON.parse_string(JSON.stringify(authored, "", true, true))
	return "content:" + JSON.stringify(normalized, "", true, true).sha256_text()


# 今の作品に属する項目だけ読み、下見は空の記録から始める。
func open(path: String, work: String) -> void:
	_path = "" if work.is_empty() else path
	_section = "work_" + work.sha256_text()
	_seen.clear()
	if _path.is_empty():
		return
	var config := ConfigFile.new()
	if config.load(_path) == OK and config.has_section(_section):
		for key: String in config.get_section_keys(_section):
			if config.get_value(_section, key, false) == true:
				_seen[key] = true


# 場面や帯に同じ行IDがあっても、別の台詞として扱う。
func is_seen(event: String, node: String, track: String, row: String) -> bool:
	return _seen.has(_line_key(event, node, track, row))


# 参照は元の台本の既読を共有し、埋め込みは各帯の内側に独自の既読を持つ。
func is_scene_seen(source: Array, track: String, row: String, pause := -1) -> bool:
	return _seen.has(_source_key(source, track, row)) or (pause >= 0 and _seen.has(_source_key(source, track, row, pause)))


# ルートの台詞は従来の既読キーを使い、途中の <p> は別に記録する。
func mark_scene(source: Array, track: String, row: String, pause := -1) -> void:
	_mark_key(_source_key(source, track, row, pause))


# 台詞を一度だけ記録し、他の作品の読み終わりも同じ設定ファイルに残す。
func mark(event: String, node: String, track: String, row: String) -> void:
	_mark_key(_line_key(event, node, track, row))


# 原文の場所と行を構造化し、同じIDの別シーンを区別する。
func _source_key(source: Array, track: String, row: String, pause := -1) -> String:
	if source.size() == 2 and pause < 0:
		return _line_key(source[0], source[1], track, row)
	return JSON.stringify([source, track, row, pause]).sha256_text()


# 複数の書式の既読を同じプロフィールに書く。
func _mark_key(key: String) -> void:
	if _seen.has(key):
		return
	_seen[key] = true
	if _path.is_empty():
		return
	var config := ConfigFile.new()
	var result := config.load(_path)
	if result not in [OK, ERR_FILE_NOT_FOUND]:
		return
	for seen_key: String in _seen:
		config.set_value(_section, seen_key, true)
	var temporary := "%s.%d.tmp" % [_path, Time.get_ticks_usec()]
	result = config.save(temporary)
	if result == OK:
		result = DirAccess.rename_absolute(temporary, _path)
	if result != OK and FileAccess.file_exists(temporary):
		DirAccess.remove_absolute(temporary)


# IDに区切り記号が含まれても、同じ設定キーへつながらないようにする。
func _line_key(event: String, node: String, track: String, row: String) -> String:
	return JSON.stringify([event, node, track, row]).sha256_text()
