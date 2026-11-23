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
	# 使う戦闘の設定：起動のときに「-- stage=small」と付けると data/stage_small.json を読む
	var stage_file := "stage.json"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("stage="):
			stage_file = "stage_%s.json" % a.substr(6)
	var stage: Dictionary = load_json("res://data/" + stage_file)
	# 戦闘の設定（stage.json）は「どの地図を使うか」を data フォルダからの相対パスで指す
	var map_path := "res://data/" + String(stage["map"])
	# ギミックの台本（stage.json の "gimmicks" に data フォルダからの相対パスで並べる）
	var gimmicks: Array = []
	for g in stage.get("gimmicks", []):
		var gd = load_json("res://data/" + String(g))
		if gd != null:
			gimmicks.append(gd)
	return {
		"gimmicks": gimmicks,
		"rules": load_json("res://data/rules.json"),
		"terrains": load_json("res://data/terrains.json"),
		"units": load_json("res://data/units.json"),
		"objects": load_json("res://data/objects.json"),
		"effects": load_json("res://data/effects.json"),
		"stage": stage,
		"map": load_json(map_path),
		"tileset": load_json("res://data/tileset.json"),
	}
