# 演出の表示名は作品データでなく、エディターの設定に保存する。
extends RefCounted

const TERMS_PATH := "res://data/system/terms.json"
const SETTINGS_PATH := "user://editor_settings.json"
static var _table: Dictionary = {}
static var _style := ""


static func styles() -> Dictionary:
	if _table.is_empty():
		_table = _read(TERMS_PATH)
	return _table.get("styles", {})


static func style() -> String:
	if _style.is_empty():
		var saved: Variant = _read(SETTINGS_PATH).get("term_style")
		_style = String(saved) if styles().has(saved) else "aviutl"
	return _style


static func set_style(value: String, path := SETTINGS_PATH) -> void:
	if not styles().has(value):
		return
	_style = value
	var prefs := _read(path)
	prefs.term_style = value
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file != null:
		file.store_string(JSON.stringify(prefs))


static func text(id: String) -> String:
	return _text_for(id, style())


static func other_text(id: String) -> String:
	var other := "ae" if style() == "aviutl" else "aviutl"
	return _text_for(id, other)


static func _text_for(id: String, selected: String) -> String:
	styles()
	var terms: Dictionary = _table.get("terms", {})
	var entry: Dictionary = terms.get(id, {})
	return entry.get(selected, entry.get("aviutl", id))


static func _read(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	return data if data is Dictionary else {}
