# 戦闘の入力と世界別の保存先。作者にはこのオブジェクト自体を渡さない。
extends RefCounted

const World := preload("terrain_world.gd")
const SAVE_ROOT := "user://terrain_lua_values"
const MAX_TEXT := 256 * 1024
const MAX_CALLS := 256

var world: String
# 作品ごとの区分（Bridge.game_data_folder）。空なら従来の置き場。
var game_folder := ""
var library: String
var rng := RandomNumberGenerator.new()
var game_seed: int
var input: Dictionary
var replay: bool
var current := {}
var remaining_calls := MAX_CALLS
var remaining_bytes := 1024 * 1024

func _init(world_name: String, seed_value: int, stage: Dictionary, root: String) -> void:
	world = "共通" if world_name.is_empty() else world_name
	game_folder = _current_game_folder()
	library = root
	game_seed = seed_value
	rng.seed = game_seed
	var recorded = stage.get("_terrain_lua", {})
	replay = recorded is Dictionary and recorded.get("world") == world and int(recorded.get("seed", -1)) == game_seed and recorded.get("time") is Dictionary and recorded.get("values") is Dictionary
	if replay:
		input = recorded
		# JSON から復元した整数は float になる。Lua に渡す時刻の型も初回とそろえる。
		for key in ["year","month","day","hour","minute","weekday"]:
			input.time[key] = int(input.time[key])
	else:
		var now := Time.get_datetime_dict_from_system(false)
		input = {"world":world, "seed":game_seed, "time":{}, "values":{}}
		for key in ["year","month","day","hour","minute","weekday"]:
			input.time[key] = now[key]
		stage["_terrain_lua"] = input

func reset_rng(offset: int) -> void:
	rng.seed = game_seed ^ offset

func read_text(relative: String, module: bool) -> Dictionary:
	remaining_calls -= 1
	if remaining_calls < 0 or relative.length() > 512 or not World.valid_world(world):
		return {"error":"世界名・パスまたは読み込み回数が範囲外です"}
	if module:
		if relative.contains("/") or relative.begins_with(".") or relative.ends_with(".") or relative.contains(".."):
			return {"error":"モジュール名は点で区切ってください"}
		relative = relative.replace(".", "/") + ".lua"
	var parts := relative.split("/", true)
	parts.insert(0, world)
	var base := DirAccess.open(library)
	if base == null:
		return {"error":"世界のフォルダーがありません"}
	# 各階層を順に確認する。リンクや Windows の予約名も読み込まない。
	for i in parts.size():
		var part := parts[i]
		if not _valid_component(part) or base.is_link(base.get_current_dir().path_join(part)):
			return {"error":"世界の中の相対パスを指定してください"}
		if i + 1 < parts.size() and base.change_dir(part) != OK:
			return {"error":"フォルダーが見つかりません"}
	var f := FileAccess.open(base.get_current_dir().path_join(parts[-1]), FileAccess.READ)
	if f == null: return {"error":"ファイルを読めません"}
	var size := f.get_length()
	if size > MAX_TEXT or size > remaining_bytes: return {"error":"本文の上限を超えました"}
	remaining_bytes -= size
	var bytes := f.get_buffer(size)
	if bytes.size() != size or bytes.has(0): return {"error":"本文は UTF-8 のテキストにしてください"}
	if bytes.size() >= 3 and bytes[0] == 0xef and bytes[1] == 0xbb and bytes[2] == 0xbf:
		bytes = bytes.slice(3)
	var content := bytes.get_string_from_utf8()
	if content.to_utf8_buffer() != bytes: return {"error":"本文は UTF-8 のテキストにしてください"}
	return {"value":content}

static func _valid_component(part: String) -> bool:
	if not World.valid_world(part) or part.contains("\\") or part.contains(":") or part in [".",".."]:
		return false
	var stem := part.get_slice(".", 0).strip_edges().to_upper()
	for digit in ["¹","²","³"]:
		if stem in ["COM" + digit,"LPT" + digit]: return false
	return stem not in ["CON","NUL","PRN","AUX","CONIN$","CONOUT$"] and stem == part.get_slice(".", 0).to_upper()


func _write_json(path: String, value: Variant) -> bool:
	if DirAccess.make_dir_recursive_absolute(path.get_base_dir()) != OK: return false
	var temp := "%s.%d-%d.tmp" % [path, OS.get_process_id(), Time.get_ticks_usec()]
	var f := FileAccess.open(temp, FileAccess.WRITE)
	if f == null: return false
	var ok := f.store_string(JSON.stringify(value, "", false, true))
	f.flush()
	ok = ok and f.get_error() == OK
	f.close()
	if ok and DirAccess.rename_absolute(temp, path) == OK: return true
	DirAccess.remove_absolute(temp)
	return false


# 保存値と戦闘開始記録の置き場。作品ごと・世界ごとに分ける（#1131）。
func values_dir() -> String:
	var root := SAVE_ROOT if game_folder.is_empty() else SAVE_ROOT.path_join("games").path_join(game_folder)
	return root.path_join(world.sha256_text())


func record_path() -> String:
	return values_dir().path_join("last_battle.json")


static func _current_game_folder() -> String:
	var tree := Engine.get_main_loop() as SceneTree
	var bridge := tree.root.get_node_or_null("Bridge") if tree != null else null
	if bridge == null or not bridge.has_method("game_data_folder"):
		return ""
	return String(bridge.game_data_folder())


func finish_battle() -> void:
	if not replay and not _write_json(record_path(), input):
		push_warning("地形Luaの戦闘開始記録を保存できません")


# 保存名をファイルのパスとして解釈しない。世界と名前ごとに1件ずつ置き換える。
func value_access(key: String, write: bool, value: Variant) -> Dictionary:
	remaining_calls -= 1
	if remaining_calls < 0 or not World.valid_world(world) or key.length() > 64 or not World.valid_world(key):
		return {"error":"保存名または呼び出し回数が範囲外です"}
	var dir := values_dir()
	var path := dir.path_join(key.sha256_text() + ".json")
	if write:
		value = _saved_scalar(value)
		if not replay and not _write_json(path, value):
			return {"error":"値を保存できません"}
		current[key] = value
	if current.has(key): return {"value":current[key]}
	if not input.values.has(key) and not replay:
		var saved: Variant = null
		if FileAccess.file_exists(path):
			var f := FileAccess.open(path, FileAccess.READ)
			if f == null or f.get_length() > 32768: return {"error":"保存値を読めません"}
			var json := JSON.new()
			if json.parse(f.get_as_text()) != OK or typeof(json.data) not in [TYPE_STRING,TYPE_BOOL,TYPE_FLOAT,TYPE_INT]:
				return {"error":"保存値の形式が違います"}
			saved = json.data
		input.values[key] = saved
	return {"value":_saved_scalar(input.values.get(key))}


func _saved_scalar(value: Variant) -> Variant:
	if typeof(value) == TYPE_FLOAT and value == floor(value):
		return int(value)
	return value
