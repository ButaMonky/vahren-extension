# data フォルダの JSON を読み込む。読めなかったときは何が悪いかを表示する。
extends RefCounted

const Library := preload("res://scripts/library.gd")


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


static func load_all(stage_override: Dictionary = {}) -> Dictionary:
	var stage: Dictionary
	if not stage_override.is_empty():
		# 戦略画面から渡された戦闘（中身を書き換えるので複製する）
		stage = stage_override.duplicate(true)
	else:
		# 使う戦闘の設定：起動のときに「-- stage=small」と付けると data/stage_small.json を読む
		var stage_file := "stage.json"
		for a in OS.get_cmdline_user_args():
			if a.begins_with("stage="):
				stage_file = "stage_%s.json" % a.substr(6)
		stage = load_json("res://data/" + stage_file)
	# 戦闘の設定（stage.json）は「どの地図を使うか」を data フォルダからの相対パスで指す
	var map_path := "res://data/" + String(stage["map"])
	var map_data: Dictionary = load_json(map_path)
	# マップギミックの台本：地図ファイルの "gimmicks" に data フォルダからの相対パスで並べる
	var gimmicks: Array = load_gimmicks(map_data.get("gimmicks", []) + stage.get("extra_gimmicks", []))
	return {
		"gimmicks": gimmicks,
		"rules": load_json("res://data/rules.json"),
		"terrains": load_json("res://data/terrains.json"),
		"units": load_json("res://data/units.json"),
		"objects": Library.load_objects(),   # 物は素材ライブラリから読む
		"effects": load_json("res://data/effects.json"),
		"stage": stage,
		"map": map_data,
		"tileset": load_json("res://data/tileset.json"),
	}


static func load_gimmicks(paths: Array) -> Array:
	var out: Array = []
	for g in paths:
		var gd = load_json("res://data/" + String(g))
		if gd != null:
			out.append(gd)
	return out
