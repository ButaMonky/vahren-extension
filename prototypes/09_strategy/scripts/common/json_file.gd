# JSON ファイルを読むだけの小さな部品（data_loader.gd の load_json と同じ動き）。
#   オートロード（Bridge・Audio）が起動時に data_loader.gd とその先の部品（3万6千行ほど）を
#   組み立てずに済むよう、読み込みだけをここに分けている。
extends RefCounted


static func read(path: String) -> Variant:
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
