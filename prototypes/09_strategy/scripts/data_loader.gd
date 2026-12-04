# data フォルダの JSON を読み込む。読めなかったときは何が悪いかを表示する。
extends RefCounted

const Library := preload("res://scripts/library.gd")
const TerrainWorld := preload("res://scripts/terrain_world.gd")
const TerrainScriptRefs := preload("res://scripts/terrain_script_refs.gd")
const EffectData := preload("res://scripts/effect_data.gd")
const BattleCutscene := preload("res://scripts/battle_cutscene.gd")
const GimmickSprites := preload("res://scripts/gimmick_sprite_assets.gd")
const ObjectLoops := preload("res://scripts/object_loop_assets.gd")

const TEST_BATTLE_SETUP_KEY := "_test_battle_setup"
const TEST_BATTLE_MAX_TROOPS := 99
const TEST_BATTLE_MAX_EXTRA := 6
const TEST_BATTLE_DIRECTIONS := ["west", "east", "north", "south"]


static func battle_map_path(path: String) -> String:
	return path if path.is_absolute_path() else "res://data/".path_join(path)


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


# 本体の兵種の順を保ち、作品固有の兵種を後ろに足す。
static func units_for(scenario_or_stage: Dictionary) -> Dictionary:
	var stock: Variant = load_json("res://data/units.json")
	if not stock is Dictionary:
		return {}
	var private_units: Variant = scenario_or_stage.get("unit_defs", {})
	if private_units is Dictionary:
		for id: Variant in private_units:
			var definition: Variant = private_units[id]
			if id is String and not id.is_empty() and not stock.has(id) and definition is Dictionary:
				stock[id] = definition.duplicate(true)
	return stock


# 本体の定義を保ち、作品の効果を独立した複製として足す。
static func effects_for(scenario_or_stage: Dictionary) -> Dictionary:
	var stock := EffectData.effects_v2(load_json("res://data/effects.json"))
	var private_effects: Variant = scenario_or_stage.get("effect_defs", {})
	if private_effects is Dictionary:
		var definitions := {}
		for id: Variant in private_effects:
			var definition: Variant = private_effects[id]
			if id is String and not id.is_empty() and not stock.has(id) and definition is Dictionary:
				definitions[id] = definition.duplicate(true)
		stock.merge(EffectData.effects_v2(definitions))
	return stock


# 地図試戦用の指定から、通常戦闘と同じ陣営・部隊を作る。
static func test_battle_stage(setup: Variant, units: Dictionary) -> Dictionary:
	if not setup is Dictionary or setup.get("attack_dir") not in TEST_BATTLE_DIRECTIONS:
		return {"problem": "攻めの方角を選んでください。"}
	var teams: Variant = setup.get("teams")
	if not teams is Array or teams.size() != 2:
		return {"problem": "攻めと守りの部隊を指定してください。"}
	var squads: Array[Dictionary] = []
	for team in teams.size():
		var row: Variant = teams[team]
		var side := "攻め" if team == 0 else "守り"
		if not row is Dictionary or not row.get("leader") is String or not units.has(row.leader):
			return {"problem": "%sの隊長が見つかりません。" % side}
		if not row.get("troop") is String or not units.has(row.troop):
			return {"problem": "%sの兵種が見つかりません。" % side}
		var count: Variant = row.get("count")
		if typeof(count) not in [TYPE_INT, TYPE_FLOAT] or not is_finite(count) or count != floorf(count) or count < 0 or count > TEST_BATTLE_MAX_TROOPS:
			return {"problem": "%sの兵数は0〜%d人の整数で指定してください。" % [side, TEST_BATTLE_MAX_TROOPS]}
		var troops := [{"type": row.troop, "count": int(count)}] if count > 0 else []
		squads.append({"team": team, "leader": row.leader, "troops": troops})
	# 任意の追加部隊（試戦で複数の部隊を試す）。teams の2部隊はそのまま先頭に置く。
	var extra: Variant = setup.get("extra_squads", [])
	if not extra is Array or extra.size() > TEST_BATTLE_MAX_EXTRA:
		return {"problem": "追加の部隊は%d部隊までです。" % TEST_BATTLE_MAX_EXTRA}
	for row: Variant in extra:
		var team: Variant = row.get("team") if row is Dictionary else null
		if typeof(team) not in [TYPE_INT, TYPE_FLOAT] or not is_finite(float(team)) or float(team) != floorf(float(team)) or int(team) not in [0, 1]:
			return {"problem": "追加の部隊の陣営を選んでください。"}
		var side := "攻め" if int(team) == 0 else "守り"
		if not row.get("leader") is String or not units.has(row.leader):
			return {"problem": "%sの追加の部隊の隊長が見つかりません。" % side}
		if not row.get("troop") is String or not units.has(row.troop):
			return {"problem": "%sの追加の部隊の兵種が見つかりません。" % side}
		var count: Variant = row.get("count")
		if typeof(count) not in [TYPE_INT, TYPE_FLOAT] or not is_finite(count) or count != floorf(count) or count < 0 or count > TEST_BATTLE_MAX_TROOPS:
			return {"problem": "%sの追加の部隊の兵数は0〜%d人の整数で指定してください。" % [side, TEST_BATTLE_MAX_TROOPS]}
		squads.append({"team": int(team), "leader": row.leader,
			"troops": [{"type": row.troop, "count": int(count)}] if count > 0 else []})
	return {"problem": "", "sides": {"0": {"role": "attack", "dir": setup.attack_dir},
		"1": {"role": "defend"}}, "squads": squads}


# 最初の地図と戦闘中の切り替えで、同梱画像を実際の地図の場所から開く。
static func resolve_gimmick_sprites(map_data: Dictionary, map_path: String) -> void:
	GimmickSprites.attach_origin(map_data, map_path)
	for issue: Dictionary in GimmickSprites.issues(map_data, map_path):
		push_warning(issue.message)


static func load_all(stage_override: Dictionary = {}) -> Dictionary:
	var stage: Dictionary
	var map_data: Dictionary = {}
	var preview_id := ""
	var motion_preview := {}
	var has_test_setup := false
	var test_setup: Variant
	if stage_override.is_empty():
		for arg in OS.get_cmdline_user_args():
			if arg.begins_with("editor_preview="):
				preview_id = arg.trim_prefix("editor_preview=")
	if not preview_id.is_empty():
		if not preview_id.is_valid_hex_number() or preview_id.length() != 32:
			return {}
		var path := "user://editor_preview_%s.json" % preview_id
		var snapshot = load_json(path)
		if not snapshot is Dictionary or snapshot.get("format") != "vahren-map":
			return {}
		DirAccess.remove_absolute(path)
		map_data = snapshot
		if map_data.get("_motion_preview", {}) is Dictionary:
			motion_preview = map_data.get("_motion_preview", {})
		map_data.erase("_motion_preview")
		has_test_setup = map_data.has(TEST_BATTLE_SETUP_KEY)
		test_setup = map_data.get(TEST_BATTLE_SETUP_KEY)
		map_data.erase(TEST_BATTLE_SETUP_KEY)
		stage = {"map": "編集地図", "sides": {"0": {"role": "attack", "dir": "west"}, "1": {"role": "defend"}},
			"squads": [{"team": 0, "leader": "soldier", "troops": [{"type": "soldier", "count": 3}]},
				{"team": 1, "leader": "soldier", "troops": [{"type": "soldier", "count": 3}]}]}
	elif not stage_override.is_empty():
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
	if map_data.is_empty():
		var map_path := battle_map_path(String(stage["map"]))
		map_data = load_json(map_path)
		var resolved := BattleCutscene.resolve_map(map_data, map_path)
		if not resolved.problem.is_empty():
			push_warning(resolved.problem)
		resolve_gimmick_sprites(map_data, map_path)
		ObjectLoops.attach_origin(map_data, map_path)
	# マップギミックの台本：地図ファイルの "gimmicks" に data フォルダからの相対パスで並べる
	var aliases := TerrainWorld.rename_aliases(map_data.get("world", ""))
	var gimmicks: Array = load_gimmicks(map_data.get("gimmicks", []), map_data.get("gimmick_scripts", {}), aliases) + load_gimmicks(stage.get("extra_gimmicks", []), {}, aliases)
	# 地図の既定の天気（戦闘の設定に "weather" があれば、そちらを使う。戦略画面の戦闘は天気を自分で決めて渡す）
	if not stage.has("weather") and String(map_data.get("weather", "")) != "":
		gimmicks += load_gimmicks(weather_gimmicks(String(map_data["weather"])), {}, aliases)
	var units := units_for(stage)
	if has_test_setup:
		var trial := test_battle_stage(test_setup, units)
		if not trial.problem.is_empty():
			push_error("試験戦闘の編成を読み込めません。 " + trial.problem)
			return {}
		stage.sides = trial.sides
		stage.squads = trial.squads
	var preview_rig = motion_preview.get("data")
	var preview_path = motion_preview.get("path")
	if preview_rig is Dictionary and not preview_rig.is_empty() and preview_path is String:
		var spearman: Dictionary = units["workshop_spearman"].duplicate()
		spearman["motion"] = preview_path
		spearman["_motion_preview"] = preview_rig
		units["workshop_spearman"] = spearman
		stage["squads"][0]["leader"] = "workshop_spearman"
	return {
		"gimmicks": gimmicks,
		"rules": load_json("res://data/rules.json"),
		"terrains": EffectData.terrains_v2(load_json("res://data/terrains.json")),
		"units": units,
		"objects": Library.load_objects(),   # 物は素材ライブラリから読む
		"effects": effects_for(stage),
		"move_types": EffectData.move_types(load_json("res://data/move_types.json")),
		"stage": stage,
		"map": map_data,
		"tileset": Library.tileset_with_tiles(load_json("res://data/tileset.json"),Library.load_tiles(Library.ROOT,String(map_data.get("world","")))),
	}


# 天気・戦略など複数世界で共有する台本は、読み込む世界の地形IDに解決する。
static func load_gimmicks(paths: Array, embedded: Dictionary = {}, aliases: Dictionary = {}) -> Array:
	var out: Array = []
	for g in paths:
		var gd = embedded[g].duplicate(true) if embedded.get(g) is Dictionary else load_json("res://data/" + String(g))
		if gd != null:
			for old_id: String in aliases:
				gd = TerrainScriptRefs.rewrite_script(gd, old_id, aliases[old_id]).data
			out.append(gd)
	return out


# 天気の id から、その天気のマップギミックの台本（data フォルダからの相対パス）の一覧
static func weather_gimmicks(id: String) -> Array:
	var rules = load_json("res://data/strategy/rules.json")
	if not rules is Dictionary:
		return []
	return rules.get("weathers", {}).get(id, {}).get("gimmicks", [])
