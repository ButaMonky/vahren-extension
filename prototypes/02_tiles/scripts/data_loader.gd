# data フォルダの JSON を読み込む。読めなかったときは何が悪いかを表示する。
extends RefCounted


static func load_json(path: String) -> Variant:
	var text := FileAccess.get_file_as_string(path)
	if text.is_empty():
		push_error("ファイルが読めません: %s" % path)
		return null
	var json := JSON.new()
	var err := json.parse(text)
	if err != OK:
		push_error("JSON の書き方が間違っています: %s（%d 行目）%s" % [path, json.get_error_line(), json.get_error_message()])
		return null
	return json.data


static func load_all() -> Dictionary:
	return {
		"rules": load_json("res://data/rules.json"),
		"terrains": load_json("res://data/terrains.json"),
		"units": load_json("res://data/units.json"),
		"stage": load_json("res://data/stage.json"),
		"tileset": load_json("res://data/tileset.json"),
	}
