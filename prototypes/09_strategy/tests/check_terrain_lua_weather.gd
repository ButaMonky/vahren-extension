# 地形の開始Luaから戦闘の初期天気を読み、通常戦闘と途中再開に反映する。
extends SceneTree

const Lua := preload("res://scripts/terrain_lua.gd")
const Loader := preload("res://scripts/data_loader.gd")
const Map := preload("res://scripts/battle_map.gd")
const Sim := preload("res://scripts/battle_sim.gd")
const Active := preload("res://scripts/strategy/active_battle_save.gd")
const SEED := 987
const MARSH := "author_weather_marsh"
const STARTS := "weather_test_starts"
const BODY := """
save_value("weather_test_starts", (load_value("weather_test_starts") or 0) + 1)
local weather = battle_weather()
if weather == "rain" then
  add_terrain_effect("poison")
elseif weather == "snow" then
  add_terrain_effect("heal")
elseif weather == "" then
  add_terrain_effect("bronze_test")
end
"""
var _world := "terrain-weather-test-" + Crypto.new().generate_random_bytes(6).hex_encode()
var _success := 0
var _failure := 0


func _initialize() -> void:
	_run()
	var path := Lua.start_context(_world, SEED, {}).record_path()
	DirAccess.remove_absolute(path.get_base_dir().path_join(STARTS.sha256_text() + ".json"))
	DirAccess.remove_absolute(path)
	DirAccess.remove_absolute(path.get_base_dir())
	print("地形Luaの初期天気　成功 %d、失敗 %d" % [_success, _failure])
	quit(int(_failure > 0))


func _run() -> void:
	var deployed := _data("snow", {"weather": "rain"})
	var rainy := _live(deployed)
	_check(deployed.get(Lua.SAVED_EFFECTS, []) == [[MARSH, "poison", 1]],
		"出撃の雨が地図の雪より優先され、毒を指定する")

	var map_weather := _data("snow", {})
	_live(map_weather)
	_check(map_weather.get(Lua.SAVED_EFFECTS, []) == [[MARSH, "heal", 1]],
		"出撃で指定しないと、地図の雪で回復を指定する")

	var explicit_none := _data("rain", {"weather": ""})
	_live(explicit_none)
	_check(explicit_none.get(Lua.SAVED_EFFECTS, []) == [[MARSH, "bronze_test", 1]],
		"空の出撃指定を地図の雨より優先する")

	var absent := _data("", {})
	_live(absent)
	_check(absent.get(Lua.SAVED_EFFECTS, []) == [[MARSH, "bronze_test", 1]],
		"出撃にも地図にも指定がなければ空文字を返す")

	var clear := _data("rain", {"weather": "clear"})
	_live(clear)
	_check(not clear.has(Lua.SAVED_EFFECTS), "既定の晴れは空文字と区別する")

	if not _check(rainy.prepare_checkpoint(), "初期効果を含む途中保存を作る"):
		return
	for i in 30:
		rainy.step()
	_check(rainy.hp[0] == rainy.max_hp[0] - 2.0 and rainy.hp[1] == rainy.max_hp[1],
		"雨の沼にいる歩兵だけに既存の周期ダメージが届く")

	var checkpoint := rainy.capture_checkpoint()
	var before: Variant = Lua.start_context(_world, SEED, {}).value_access(STARTS, false, false).get("value")
	var reopened := _data("snow", {"weather": "rain"})
	reopened[Lua.SAVED_EFFECTS] = JSON.parse_string(JSON.stringify(deployed.get(Lua.SAVED_EFFECTS, [])))
	var restored := Active.make_sim(reopened, SEED)
	if _check(restored != null and restored.prepare_checkpoint() and restored.restore_checkpoint(checkpoint),
			"初期天気で選んだ毒を途中保存から再現する"):
		_check(restored.hp[0] == rainy.hp[0]
			and Lua.start_context(_world, SEED, {}).value_access(STARTS, false, false).get("value") == before,
			"体力を復元し、初期Luaの呼び出しを繰り返さない")


func _data(map_weather: String, stage_weather: Dictionary) -> Dictionary:
	var data := Loader.load_all()
	var map := Map.blank_dict(12, 6)
	map.world = _world
	map.weather = map_weather
	map.terrain_palette = {"m": MARSH, "g": "grass"}
	for i in 6:
		map.terrain[i] = "mmmmgggggggg"
	data.map = map
	data.terrains[MARSH] = data.terrains.grass.duplicate(true)
	data.terrains[MARSH][Lua.FIELD] = BODY
	data.effects.bronze_test = data.effects.heal.duplicate(true)
	data.stage = stage_weather.merged({"squads": [
		{"leader": "soldier", "team": 0, "x": 1.5, "y": 1.5, "facing": [1, 0], "troops": [], "hold": true},
		{"leader": "soldier", "team": 1, "x": 10.5, "y": 5.5, "facing": [-1, 0], "troops": [], "hold": true},
	]})
	data.gimmicks = []
	return data


func _live(data: Dictionary) -> Sim:
	return Active.make_sim(data, SEED, data.stage)


func _check(condition: bool, label: String) -> bool:
	if condition:
		_success += 1
	else:
		_failure += 1
		print("NG: ", label)
	return condition
