# 場面（戦略画面・戦闘画面）をまたいで残すもの。Godot の「自動で読み込む部品（オートロード）」として常にある。
#   core：戦略の計算（進行中のゲーム）
#   battle_request / battle_result：戦略 → 戦闘 → 戦略 の受け渡し
#   settings：設定（data/system/settings.json の項目。user://settings.cfg に保存）
extends Node

# 保存・読み込み・ゲーム選択でだけ使う部品は、使うときに読み込む。
#   preload にすると、オートロードの Bridge を作るたびに（カットエディターなど関係のない画面の起動でも）
#   これらとその先の部品（7万行ほど）を組み立てるので、起動が数秒遅くなる。
const JsonFile := preload("res://scripts/common/json_file.gd")
const SCENARIO_ASSETS_PATH := "res://scripts/strategy/scenario_assets.gd"
const AUTHORING_PATH := "res://scripts/strategy/scenario_authoring.gd"
const ACTIVE_BATTLE_PATH := "res://scripts/strategy/active_battle_save.gd"
const GAME_CATALOG_PATH := "res://scripts/strategy/game_catalog.gd"
const STRATEGY_DATA_PATH := "res://scripts/strategy/strategy_data.gd"
const TERRAIN_LUA_PATH := "res://scripts/terrain_lua.gd"
const SCRIPT_ROOT_PATH := "res://scripts/strategy/cutscene_script_root.gd"
const SCRIPT_SHADER_PATH := "res://scripts/strategy/cutscene_script_shader.gd"

var core = null:
	set(value):
		core = value
		_follow_work()
var battle_request := {}      # {"attack": 出撃の中身, "stage": 戦闘の設定}
# テスト戦闘の編成画面（test_battle_picker.gd）から始めた戦闘：{"stage": 戦闘の設定, "picker": 戻る場面, "setup": 編成}。
#   戦略画面の戦闘（battle_request）とは別。空なら使わない。
var test_battle := {}
var battle_result := {}
var restored_battle := {}    # 検証を終えた新しい戦場と、その画面の位置
var battle_save_id := ""
var save_problem := ""
var settings := {}
var setting_items: Array = []
var load_problem := ""
var load_can_choose_work := false
var load_notice := ""  # #1130：作品の新しい版で続けた・前の版のまま続けた、の知らせ
var game_profile := ""
var game_scenario_id := ""
var open_strategy_author_requested := false

const SETTINGS_PATH := "user://settings.cfg"
const SAVE_DIR := "user://saves"
const EXAMPLES_SAVE_DIR := "user://example_saves"
const REGISTERED_SAVE_DIR := "user://game_saves"
# #1275：制作の「試遊」で保存した記録は、通常プレイの枠と分けて置く。
const TRIAL_SAVE_DIR := "user://trial_saves"
var trial_play := false
# 試遊の前に制作画面から預かった作品・持ち運び情報・保存先と未保存の印（#1288）。
var workshop_scenario := {}
var workshop_portable_work := {}
var workshop_session := {}


func _ready() -> void:
	var d = JsonFile.read("res://data/system/settings.json")
	setting_items = d["items"] if d != null else []
	for it in setting_items:
		settings[it["key"]] = it["default"]
	var cf := ConfigFile.new()
	if cf.load(SETTINGS_PATH) == OK:
		for it in setting_items:
			settings[it["key"]] = cf.get_value("settings", it["key"], it["default"])
	_ensure_buses()
	apply_settings()


func setting(key: String, def = null):
	return settings.get(key, def)


func set_setting(key: String, v) -> void:
	# #2673 段階6d：「作品の特殊な描画」を切→入にしたら、止めた中身の一覧を空にする。
	if key == "work_shaders" and not bool(settings.get(key, true)) and bool(v):
		_part(SCRIPT_SHADER_PATH).reset_blocked()
	settings[key] = v
	apply_settings()
	var au = get_node_or_null("/root/Audio")
	if au != null:
		au.apply_volumes()
	var cf := ConfigFile.new()
	for k in settings:
		cf.set_value("settings", k, settings[k])
	cf.save(SETTINGS_PATH)


# 普通に終わる時、作品のシェーダーの「試し中」を消す（#2673 段階6d。使っていなければ何もしない）。
func _exit_tree() -> void:
	if ResourceLoader.has_cached(SCRIPT_SHADER_PATH):
		_part(SCRIPT_SHADER_PATH).on_exit()


# 音の通り道（バス）：BGM と SE を作っておく。音を鳴らす側は bus = "BGM" / "SE" を指定する
func _ensure_buses() -> void:
	for name in ["BGM", "SE"]:
		if AudioServer.get_bus_index(name) == -1:
			AudioServer.add_bus()
			var i := AudioServer.bus_count - 1
			AudioServer.set_bus_name(i, name)
			AudioServer.set_bus_send(i, "Master")


func apply_settings() -> void:
	for it in setting_items:
		if it.has("bus"):
			var i := AudioServer.get_bus_index(String(it["bus"]))
			if i >= 0:
				var v := float(settings.get(it["key"], it["default"])) / float(it.get("max", 100))
				AudioServer.set_bus_volume_db(i, linear_to_db(maxf(v, 0.0001)))
				AudioServer.set_bus_mute(i, v <= 0.001)


# ---------- セーブ・ロード ----------
# 直接起動と標準ゲームで、これまでの保存先を共有する。
func select_game_profile(id: String) -> bool:
	if id not in ["", "standard", "examples"]:
		if not _part(GAME_CATALOG_PATH).Portable.valid_game_id(id):
			return false
		var game: Dictionary = _part(GAME_CATALOG_PATH).game(id)
		if game.is_empty() or not String(game.get("problem", "")).is_empty():
			return false
	if game_profile != id:
		game_scenario_id = ""
	trial_play = false
	clear_workshop_hold()
	game_profile = id
	return true


# 別の作品へ移るときは、前の試遊の預かりを持ち越さない。
func clear_workshop_hold() -> void:
	workshop_scenario = {}
	workshop_portable_work = {}
	workshop_session = {}


func save_path(slot: int) -> String:
	var directory := EXAMPLES_SAVE_DIR if game_profile == "examples" else SAVE_DIR
	if _part(GAME_CATALOG_PATH).Portable.valid_game_id(game_profile):
		directory = REGISTERED_SAVE_DIR.path_join(game_profile)
	if trial_play:
		directory = TRIAL_SAVE_DIR.path_join("standard" if game_profile.is_empty() else game_profile)
	return directory.path_join("slot_%d.json" % slot)


# 作品ごとに分けて置くデータ（地形Luaの save_value など）の区分名（#1131）。
# 直接起動と標準ゲームは空（従来の置き場のまま）。見本・登録作品・試遊は別の区分にし、
# 同じ世界名や同じ保存名を使う別の作品と値が混ざらないようにする。
func game_data_folder() -> String:
	var folder := "" if game_profile in ["", "standard"] else game_profile
	if not folder.is_empty() and folder != "examples" and not _part(GAME_CATALOG_PATH).Portable.valid_game_id(folder):
		folder = ""
	if trial_play:
		folder = "trial".path_join("standard" if folder.is_empty() else folder)
	return folder


# 従来の記録は標準で読み、見本の記録は保存した区分を確かめる。
func _matches_game_profile(data: Dictionary) -> bool:
	var profile: Variant = data.get("game_profile", "")
	return profile in ["", "standard"] if game_profile in ["", "standard"] else profile == game_profile


func save_game(slot: int) -> bool:
	if core == null:
		return false
	return _write_slot(slot, _campaign_snapshot())


# 戦闘中は戦略の状態と出撃の記録を同じ枠に確定する。
func save_active_battle(sim, seed_value: int, camera_state: Dictionary, terrain_lua_effects: Array = []) -> bool:
	save_problem = ""
	if core == null or battle_request.is_empty() or sim.winner != -1:
		save_problem = "進行中の戦略戦闘を保存できます。"
		return false
	var checkpoint: PackedByteArray = sim.capture_checkpoint()
	if checkpoint.is_empty():
		save_problem = sim.checkpoint_problem
		return false
	var id := Crypto.new().generate_random_bytes(16).hex_encode()
	var payload := _campaign_snapshot()
	payload["active_battle"] = {"version": _part(ACTIVE_BATTLE_PATH).VERSION, "id": id,
		"attack": battle_request.attack, "seed": seed_value, "tick": sim.tick,
		"checkpoint": Marshalls.raw_to_base64(checkpoint), "view": camera_state}
	if sim.awakening_keeps_bonuses:
		payload.active_battle["awakening_keeps_bonuses"] = true
	if sim.has_battle_chapter_values():
		payload.active_battle[_part(ACTIVE_BATTLE_PATH).CHAPTER_VALUES] = true
	if not terrain_lua_effects.is_empty():
		payload.active_battle[_part(TERRAIN_LUA_PATH).SAVED_EFFECTS] = terrain_lua_effects
	if not _write_slot(0, payload):
		return false
	battle_save_id = id
	return true


# 戦闘結果を反映したら、その戦闘を保存した枠だけを結果後の記録に進める。
func finish_battle_slot(id: String) -> bool:
	var path := save_path(0)
	if id.is_empty() or not FileAccess.file_exists(path):
		return true
	var saved: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not saved is Dictionary or not _matches_game_profile(saved) or not saved.get("active_battle") is Dictionary \
			or saved.active_battle.get("id") != id:
		return true
	return save_game(0)


# 従来の戦略セーブと同じ形で、移設可能な作品の参照も保持する。
func _campaign_snapshot() -> Dictionary:
	var data: Dictionary = core.to_dict()
	if not core.portable_work.is_empty():
		data["portable_work"] = core.portable_work
		data = _part(SCENARIO_ASSETS_PATH).with_relative_save_paths(data)
	if game_profile not in ["", "standard"]:
		data["game_profile"] = game_profile
	if _part(GAME_CATALOG_PATH).Portable.valid_game_id(game_profile):
		data["game_scenario"] = game_scenario_id
	data["saved_at"] = Time.get_datetime_string_from_system(false, true)
	return data


# 全内容の書き込みを終えてから同じ保存枠を置き換える。
func _write_slot(slot: int, payload: Dictionary) -> bool:
	if _part(GAME_CATALOG_PATH).Portable.valid_game_id(game_profile) and (game_scenario_id.is_empty() or not payload.has("portable_work")):
		save_problem = "登録したゲームのシナリオを開いてから保存してください。"
		return false
	var path := ProjectSettings.globalize_path(save_path(slot))
	var err := DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	if err == OK:
		err = _part(AUTHORING_PATH)._write_document(path, payload)
	save_problem = "" if err == OK else "保存枠に書き込めませんでした。"
	return err == OK


func save_info(slot: int) -> String:
	var path := save_path(slot)
	if not FileAccess.file_exists(path):
		return "（空き）"
	var d = JsonFile.read(path)
	if not d is Dictionary or not _matches_game_profile(d) or not d.get("factions") is Array:
		return "（読めません）"
	var pf := ""
	for f in d["factions"]:
		if bool(f.get("player", false)):
			pf = String(f["name"])
	var person_id: Variant = d.get("player_person", "")
	if person_id is String and not person_id.is_empty() and d.get("persons") is Array:
		for person: Variant in d.persons:
			if person is Dictionary and person.get("id") == person_id:
				pf = String(person.get("name", person_id)) + "（人材）"
				break
	if d.has("game_scenario"):
		pf = "%s　%s" % [d.get("scenario_name", ""), pf]
	var phase := "　戦闘中" if d.has("active_battle") else ""
	return "%d年%d月　%s%s　（%s）" % [int(d["year"]), int(d["month"]), pf, phase, String(d.get("saved_at", ""))]


func load_game(slot: int, portable_file := "") -> bool:
	load_problem = ""
	load_can_choose_work = false
	var path := save_path(slot)
	if not FileAccess.file_exists(path):
		return false
	var d = JsonFile.read(path)
	if not d is Dictionary or d.get("format") != "vahren-strategy-save":
		return false
	if not _matches_game_profile(d):
		load_problem = "別のゲーム区分の保存です。"
		return false
	var scenario: Variant = d.get("scenario", {})
	if not scenario is Dictionary or (not scenario.is_empty() and
			not _part(AUTHORING_PATH).validate(scenario).is_empty()):
		return false
	var registered: bool = _part(GAME_CATALOG_PATH).Portable.valid_game_id(game_profile)
	var saved_scenario: Variant = d.get("game_scenario", "")
	if registered:
		var identity: Dictionary = _part(GAME_CATALOG_PATH).work_identity(game_profile, saved_scenario) if saved_scenario is String else {}
		if identity.is_empty() or not d.has("portable_work"):
			load_problem = "ゲームのシナリオが見つかりません。ゲーム選択で game.json を登録し直してください。"
			return false
		portable_file = identity.path
	load_notice = ""
	if d.has("portable_work"):
		if scenario.is_empty() or not d.get("bases") is Array or not d.get("persons") is Array:
			return false
		# #1130（作者の決定 12/11）：同じ作品の新しい版が登録されていたら、新しい版の台本で続ける。
		# 新しい版で読めない（消えた拠点・人材・止めていた場面など）ときは、前の版のまま続けて理由を知らせる。
		var current: Dictionary = _part(SCENARIO_ASSETS_PATH).resolve_portable_save(d, portable_file, true)
		if current.problem.is_empty() and current.updated:
			var invalid: String = _part(AUTHORING_PATH).validate(current.data.scenario)
			var tried := _restore(current.data) if invalid.is_empty() else {"problem": invalid}
			if tried.problem.is_empty():
				load_notice = "作品が新しい版に更新されていたので、新しい版の台本で続けます。"
				return _accept_restored(tried, current.data, registered, saved_scenario)
			load_notice = "作品の新しい版と合わない所があるため、このセーブは前の版のまま続けます（%s）。新しい版は「はじめから」で遊べます。" % tried.problem
		var resolved: Dictionary = _part(SCENARIO_ASSETS_PATH).resolve_portable_save(d, portable_file)
		if not resolved.problem.is_empty():
			load_notice = ""
			load_problem = resolved.problem
			load_can_choose_work = resolved.choose and not registered
			if registered:
				load_problem += "　ゲーム選択で登録元を確認してください。"
			return false
		d = resolved.data
	var restored := _restore(d)
	if not restored.problem.is_empty():
		load_notice = ""
		load_problem = restored.problem
		return false
	return _accept_restored(restored, d, registered, saved_scenario)


# セーブの中身を作品の台本で読み直す。止めていた物語の場面が台本にあることも確かめる。
func _restore(d: Dictionary) -> Dictionary:
	var loaded = _part(STRATEGY_DATA_PATH).make_core(d.scenario if d.has("scenario") and not d.scenario.is_empty() else {})
	var problem: String = loaded.from_dict(d)
	if not problem.is_empty():
		return {"problem": problem}
	if not loaded.story.is_empty() and not _story_fits(loaded):
		return {"problem": "止めていた物語の場面が見つかりません"}
	loaded.portable_work = d.get("portable_work", {})
	var pending := {}
	if d.has("active_battle"):
		pending = _part(ACTIVE_BATTLE_PATH).restore(loaded, d.active_battle)
		if not pending.problem.is_empty():
			return {"problem": pending.problem}
	return {"problem": "", "core": loaded, "pending": pending}


static func _story_fits(loaded) -> bool:
	var event_id := String(loaded.story.get("event", ""))
	for event: Variant in loaded.scenario.get("events", []):
		if event is Dictionary and event.get("id") == event_id:
			var node: Variant = loaded.story.get("node", "")
			if not node is String or node.is_empty():
				return true
			return event.get("nodes", []).any(func(n: Variant) -> bool: return n is Dictionary and n.get("id") == node)
	return false


func _accept_restored(restored: Dictionary, d: Dictionary, registered: bool, saved_scenario: Variant) -> bool:
	var loaded = restored.core
	var pending: Dictionary = restored.pending
	# 検証を終えた状態だけを、場面をまたぐ受け渡しに入れる。
	core = loaded
	game_scenario_id = String(saved_scenario) if registered else ""
	battle_request = pending.get("request", {})
	battle_result = {}
	restored_battle = pending
	battle_save_id = String(d.active_battle.id) if not pending.is_empty() else ""
	return true


# 進行中の作品に合わせて、スクリプトが読むフォルダを切り替える（#2673 段階6a）。
func _follow_work() -> void:
	var work: Variant = core.get("portable_work") if core != null else null
	var path := str(work.get("path", "")) if work is Dictionary else ""
	_part(SCRIPT_ROOT_PATH).set_play(path.get_base_dir())


# 使うときに部品を読み込む（一度読めば Godot が覚えているので、2回目からは速い）。
static func _part(path: String) -> GDScript:
	return load(path)

