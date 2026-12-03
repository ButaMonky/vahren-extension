# 場面（戦略画面・戦闘画面）をまたいで残すもの。Godot の「自動で読み込む部品（オートロード）」として常にある。
#   core：戦略の計算（進行中のゲーム）
#   battle_request / battle_result：戦略 → 戦闘 → 戦略 の受け渡し
#   settings：設定（data/system/settings.json の項目。user://settings.cfg に保存）
extends Node

const DataLoader := preload("res://scripts/data_loader.gd")
const ScenarioAssets := preload("res://scripts/strategy/scenario_assets.gd")

var core = null
var battle_request := {}      # {"attack": 出撃の中身, "stage": 戦闘の設定}
var battle_result := {}
var settings := {}
var setting_items: Array = []
var load_problem := ""
var load_can_choose_work := false

const SETTINGS_PATH := "user://settings.cfg"
const SAVE_DIR := "user://saves"


func _ready() -> void:
	var d = DataLoader.load_json("res://data/system/settings.json")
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
	settings[key] = v
	apply_settings()
	var au = get_node_or_null("/root/Audio")
	if au != null:
		au.apply_volumes()
	var cf := ConfigFile.new()
	for k in settings:
		cf.set_value("settings", k, settings[k])
	cf.save(SETTINGS_PATH)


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
func save_path(slot: int) -> String:
	return "%s/slot_%d.json" % [SAVE_DIR, slot]


func save_game(slot: int) -> bool:
	DirAccess.make_dir_recursive_absolute(SAVE_DIR)
	var f := FileAccess.open(save_path(slot), FileAccess.WRITE)
	if f == null:
		return false
	var d: Dictionary = core.to_dict()
	if not core.portable_work.is_empty():
		d["portable_work"] = core.portable_work
		d = ScenarioAssets.with_relative_save_paths(d)
	d["saved_at"] = Time.get_datetime_string_from_system(false, true)
	f.store_string(JSON.stringify(d, " "))
	return true


func save_info(slot: int) -> String:
	if not FileAccess.file_exists(save_path(slot)):
		return "（空き）"
	var d = DataLoader.load_json(save_path(slot))
	if d == null:
		return "（読めません）"
	var pf := ""
	for f in d["factions"]:
		if bool(f.get("player", false)):
			pf = String(f["name"])
	return "%d年%d月　%s　（%s）" % [int(d["year"]), int(d["month"]), pf, String(d.get("saved_at", ""))]


func load_game(slot: int, portable_file := "") -> bool:
	load_problem = ""
	load_can_choose_work = false
	if not FileAccess.file_exists(save_path(slot)):
		return false
	var d = DataLoader.load_json(save_path(slot))
	if not d is Dictionary or d.get("format") != "vahren-strategy-save":
		return false
	var scenario: Variant = d.get("scenario", {})
	if not scenario is Dictionary or (not scenario.is_empty() and
			not preload("res://scripts/strategy/scenario_authoring.gd").validate(scenario).is_empty()):
		return false
	if d.has("portable_work"):
		if scenario.is_empty() or not d.get("bases") is Array or not d.get("persons") is Array:
			return false
		var resolved := ScenarioAssets.resolve_portable_save(d, portable_file)
		if not resolved.problem.is_empty():
			load_problem = resolved.problem
			load_can_choose_work = resolved.choose
			return false
		d = resolved.data
		scenario = d.scenario
	var loaded = preload("res://scripts/strategy/strategy_data.gd").make_core(scenario)
	loaded.from_dict(d)
	loaded.portable_work = d.get("portable_work", {})
	core = loaded
	return true
