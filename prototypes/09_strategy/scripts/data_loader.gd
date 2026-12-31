# data フォルダの JSON を読み込む。読めなかったときは何が悪いかを表示する。
extends RefCounted

const Library := preload("res://scripts/library.gd")
const TerrainWorld := preload("res://scripts/terrain_world.gd")
const TerrainScriptRefs := preload("res://scripts/terrain_script_refs.gd")
const EffectData := preload("res://scripts/effect_data.gd")
const BattleCutscene := preload("res://scripts/battle_cutscene.gd")
const GimmickSprites := preload("res://scripts/gimmick_sprite_assets.gd")
const TerrainAssets := preload("res://scripts/terrain_map_assets.gd")
const ObjectLoops := preload("res://scripts/object_loop_assets.gd")
const MapBackdrop := preload("res://scripts/map_backdrop.gd")

const SquadAuthoring := preload("res://scripts/strategy/squad_authoring.gd")
const UnitStats := preload("res://scripts/unit_stats.gd")

const TEST_BATTLE_WORK_KEY := "_test_battle_work"
const TEST_BATTLE_SETUP_KEY := "_test_battle_setup"
const TRIAL_STAGE_KEY := "_trial_stage"   # 物を作るの試しの戦場の部隊と AI の台本（object_trial.gd が作る。apply_trial_stage）
const TRIAL_SQUADS_MAX := 8
const TRIAL_TROOPS_MAX := 20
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
#   能力の名前は原作と同じ名前（attack・defense・move）も受け付け、計算で使う名前にそろえる（unit_stats.gd）。
static func units_for(scenario_or_stage: Dictionary) -> Dictionary:
	return UnitStats.units(raw_units_for(scenario_or_stage), UnitStats.vt_combat(scenario_or_stage))


# units_for と同じ並びで、書かれたままの兵種（名前をそろえる前）。制作画面で複製・書き戻すときに使う。
static func raw_units_for(scenario_or_stage: Dictionary) -> Dictionary:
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


# 作品を開いたとき、この試験戦闘に必要な定義だけを一時地図へ渡す。
static func test_battle_work(work: Dictionary) -> Dictionary:
	var result := {}
	for key in ["persons", "unit_defs", "effect_defs", "battle_skills", "equipment_defs"]:
		if work.has(key):
			result[key] = work[key]
	return result


# 地図試戦用の指定から、通常戦闘と同じ陣営・部隊を作る。
static func test_battle_stage(setup: Variant, units: Dictionary, work: Dictionary = {}, catalog: Dictionary = {}) -> Dictionary:
	if not setup is Dictionary or setup.get("attack_dir") not in TEST_BATTLE_DIRECTIONS:
		return {"problem": "攻めの方角を選んでください。"}
	var teams: Variant = setup.get("teams")
	if not teams is Array or teams.size() != 2:
		return {"problem": "攻めと守りの部隊を指定してください。"}
	var squads: Array[Dictionary] = []
	var skills: Dictionary = work.get("battle_skills", {})
	var equipment: Dictionary = work.get("equipment_defs", {})
	for team in teams.size():
		var squad := _test_battle_squad(teams[team], team, units, work.get("persons", []), "")
		if squad.has("problem"):
			return squad
		squads.append(squad)
	# 追加部隊は攻守の先頭部隊の後ろに置く。
	var extra: Variant = setup.get("extra_squads", [])
	if not extra is Array or extra.size() > TEST_BATTLE_MAX_EXTRA:
		return {"problem": "追加の部隊は%d部隊までです。" % TEST_BATTLE_MAX_EXTRA}
	for row: Variant in extra:
		var team: Variant = row.get("team") if row is Dictionary else null
		if typeof(team) not in [TYPE_INT, TYPE_FLOAT] or not is_finite(float(team)) or float(team) != floorf(float(team)) or int(team) not in [0, 1]:
			return {"problem": "追加の部隊の陣営を選んでください。"}
		var squad := _test_battle_squad(row, int(team), units, work.get("persons", []), "追加の部隊の")
		if squad.has("problem"):
			return squad
		squads.append(squad)
	for squad in squads:
		if squad.has("_trial_person"):
			var person: Dictionary = squad["_trial_person"]
			squad.erase("_trial_person")
			SquadAuthoring.apply_person(squad, person, skills, equipment, catalog)
	return {"problem": "", "sides": {"0": {"role": "attack", "dir": setup.attack_dir},
		"1": {"role": "defend"}}, "squads": squads}


static func _test_battle_squad(row: Variant, team: int, units: Dictionary, persons: Array, kind: String) -> Dictionary:
	var side := ("攻め" if team == 0 else "守り") + "の" + kind
	if not row is Dictionary:
		return {"problem": "%s隊長が見つかりません。" % side}
	var person := {}
	if row.has("leader_person"):
		for candidate: Dictionary in persons:
			if candidate.get("id") == row.leader_person:
				person = candidate
				break
		if person.is_empty():
			return {"problem": "%s人材を、開いている作品から選んでください。" % side}
	var leader: Variant = person.get("leader") if not person.is_empty() else row.get("leader")
	if not leader is String or not units.has(leader):
		return {"problem": "%s隊長が見つかりません。隊長の兵種を確認してください。" % side}
	var troop: Variant = row.get("troop")
	if not troop is String or not units.has(troop):
		return {"problem": "%s兵種が見つかりません。" % side}
	var count: Variant = row.get("count")
	if typeof(count) not in [TYPE_INT, TYPE_FLOAT] or not is_finite(count) or count != floorf(count) or count < 0 or count > TEST_BATTLE_MAX_TROOPS:
		return {"problem": "%s兵数は0〜%d人の整数で指定してください。" % [side, TEST_BATTLE_MAX_TROOPS]}
	var troops := [{"type": troop, "count": int(count)}] if count > 0 else []
	# 人材の兵と同じ兵種なら、兵1人ずつのレベル（troop_ranks）も渡す（無い・短い分は戦闘側で Lv1）。
	if count > 0 and not person.is_empty() and person.get("troop") == troop and person.get("troop_ranks") is Array:
		troops[0]["ranks"] = (person.troop_ranks as Array).duplicate(true)
	var squad := {"team": team, "leader": leader, "troops": troops}
	if not person.is_empty():
		squad["leader_person"] = person.id
		squad["leader_name"] = String(person.get("name", person.id))
		squad["leader_level"] = int(person.get("level", 1))
		squad["_trial_person"] = person
	return squad


# 最初の地図と戦闘中の切り替えで、同梱画像を実際の地図の場所から開く。
static func resolve_gimmick_sprites(map_data: Dictionary, map_path: String) -> void:
	GimmickSprites.attach_origin(map_data, map_path)
	for issue: Dictionary in GimmickSprites.issues(map_data, map_path):
		push_warning(issue.message)


# 地図の遠景（#1793）も実際に開いた地図の隣から読む。欠けていたら警告だけで、遠景なしで続ける。
static func resolve_backdrop(map_data: Dictionary, map_path: String) -> void:
	MapBackdrop.attach_origin(map_data, map_path)
	var problem := MapBackdrop.issue(map_data, map_path)
	if not problem.is_empty():
		push_warning(problem)


# 物を作るの試しの戦場（scripts/editor/object_trial.gd）が地図に入れた保存前の物の定義を取り出し、戦闘で使える形にする。
# 地図からは消す（戦闘の地図の形には入れない）。エディターの下見の地図だけが持つ。
const PREVIEW_OBJECTS_KEY := "_preview_objects"


static func take_preview_objects(map_data: Dictionary) -> Dictionary:
	var raw: Variant = map_data.get(PREVIEW_OBJECTS_KEY)
	var w := String(map_data.get("_preview_world", "共通"))
	var root := String(map_data.get("_preview_root", Library.ROOT))
	for key in [PREVIEW_OBJECTS_KEY, "_preview_world", "_preview_root"]: map_data.erase(key)
	var out := {}
	if not raw is Dictionary: return out
	if not (root.begins_with("res://") or root.begins_with("user://") or root.is_absolute_path()): root = Library.ROOT
	for id in raw:
		if not id is String or not raw[id] is Dictionary: continue
		var def: Dictionary = (raw[id] as Dictionary).duplicate(true)
		Library.prepare_loose(def, id, w, root)
		out[id] = def
	return out


# 物を作るの試しの戦場（object_trial.gd）が地図に入れた部隊（squads）と AI の台本（ai_scripts）を戦闘の設定に入れる。
#   形が違えば何も変えずに false（エディターの下見のいつもの2部隊のまま）。squads が無ければ部隊は変えない。
static func apply_trial_stage(stage: Dictionary, raw: Variant, units: Dictionary) -> bool:
	if not raw is Dictionary: return false
	var squads: Variant = raw.get("squads")
	var scripts: Variant = raw.get("ai_scripts")
	if scripts != null and not scripts is Dictionary: return false
	if squads != null:
		if not squads is Array or squads.is_empty() or squads.size() > TRIAL_SQUADS_MAX: return false
		var teams := {}
		for s: Variant in squads:
			if not _trial_squad_ok(s, units): return false
			teams[int(s.team)] = true
		if teams.size() != 2: return false
		stage["squads"] = (squads as Array).duplicate(true)
	if scripts != null: stage["ai_scripts"] = (scripts as Dictionary).duplicate(true)
	return true


# 試しの戦場の部隊1つの形：陣営 0・1、知っている兵種、地図の中の位置と向き
static func _trial_squad_ok(s: Variant, units: Dictionary) -> bool:
	if not s is Dictionary: return false
	var team: Variant = s.get("team")
	if not _whole(team) or int(team) not in [0, 1]: return false
	if not s.get("leader") is String or not units.has(s.leader): return false
	if not s.get("troops") is Array: return false
	for tr: Variant in s.troops:
		if not tr is Dictionary or not tr.get("type") is String or not units.has(tr.type): return false
		if not _whole(tr.get("count")) or int(tr.count) < 0 or int(tr.count) > TRIAL_TROOPS_MAX: return false
	for k in ["x", "y"]:
		var v: Variant = s.get(k)
		if not (v is int or v is float) or not is_finite(float(v)) or float(v) < 0.0 or float(v) > 512.0: return false
	var face: Variant = s.get("facing")
	if not face is Array or (face as Array).size() != 2: return false
	for v: Variant in face:
		if not (v is int or v is float) or not is_finite(float(v)): return false
	if s.has("hold") and not s.hold is bool: return false
	if s.has("move_style") and not s.move_style is String: return false
	return true


# 整数の値か（JSON を通ると 1.0 のような小数で来る）
static func _whole(v: Variant) -> bool:
	return (v is int or v is float) and is_finite(float(v)) and float(v) == floorf(float(v))


static func load_all(stage_override: Dictionary = {}) -> Dictionary:
	var stage: Dictionary
	var map_data: Dictionary = {}
	var preview_id := ""
	var motion_preview := {}
	var has_test_setup := false
	var trial_work := {}
	var preview_objects := {}
	var trial_stage: Variant = null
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
		if has_test_setup and map_data.get(TEST_BATTLE_WORK_KEY) is Dictionary:
			trial_work = test_battle_work(map_data[TEST_BATTLE_WORK_KEY])
		map_data.erase(TEST_BATTLE_WORK_KEY)
		preview_objects = take_preview_objects(map_data)
		if bool(map_data.get("_object_trial", false)): trial_stage = map_data.get(TRIAL_STAGE_KEY)
		map_data.erase(TRIAL_STAGE_KEY)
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
		resolve_backdrop(map_data, map_path)
		ObjectLoops.attach_origin(map_data, map_path)
		TerrainAssets.attach_origin(map_data, map_path)
		# 試しの戦場の地図をファイルに書いて開いたとき（検査用の地図など）も、同梱の定義を使う
		if bool(map_data.get("_object_trial", false)): preview_objects = take_preview_objects(map_data)
	# マップギミックの台本：地図ファイルの "gimmicks" に data フォルダからの相対パスで並べる
	var aliases := TerrainAssets.aliases_for(map_data)
	var gimmicks: Array = load_gimmicks(map_data.get("gimmicks", []), map_data.get("gimmick_scripts", {}), aliases) + load_gimmicks(stage.get("extra_gimmicks", []), {}, aliases)
	# 地図の既定の天気（戦闘の設定に "weather" があれば、そちらを使う。戦略画面の戦闘は天気を自分で決めて渡す）
	if not stage.has("weather") and String(map_data.get("weather", "")) != "":
		gimmicks += load_gimmicks(weather_gimmicks(String(map_data["weather"])), {}, aliases)
	for key in ["unit_defs", "effect_defs"]:
		if trial_work.has(key):
			stage[key] = trial_work[key]
	if trial_work.has("battle_skills"):
		stage["_battle_transform_skills"] = trial_work.battle_skills
	var units := units_for(stage)
	var effects := effects_for(stage)
	if trial_stage != null and not apply_trial_stage(stage, trial_stage, units):
		push_warning("試しの戦場の部隊を読めません。いつもの2部隊で開きます。")
	if has_test_setup:
		var trial := test_battle_stage(test_setup, units, trial_work, effects)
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
	var objects := Library.load_objects()   # 物は素材ライブラリから読む
	objects.merge(preview_objects, true)    # 物を作るの試しの戦場：保存前の定義で上書きする
	return {
		"gimmicks": gimmicks,
		"rules": load_json("res://data/rules.json"),
		"terrains": EffectData.terrains_v2(load_json("res://data/terrains.json")),
		"units": units,
		"objects": objects,
		"effects": effects,
		"move_types": EffectData.move_types(load_json("res://data/move_types.json")),
		"stage": stage,
		"map": map_data,
		"tileset": TerrainAssets.tileset(map_data, load_json(TerrainAssets.TILESET)),
	}


# 合図を前後の空白なしの文字列にそろえ、途中の文字を壊さず64バイトまでに収める。
static func normalize_gimmick_result_signal(value: Variant) -> String:
	if not value is String:
		return ""
	var signal_name: String = value.strip_edges().left(64)
	while signal_name.to_utf8_buffer().size() > 64:
		signal_name = signal_name.left(-1)
	return signal_name.strip_edges()


# 天気・戦略など複数世界で共有する台本は、読み込む世界の地形IDに解決する。
static func load_gimmicks(paths: Array, embedded: Dictionary = {}, aliases: Dictionary = {}) -> Array:
	var out: Array = []
	for g in paths:
		var gd = embedded[g].duplicate(true) if embedded.get(g) is Dictionary else load_json("res://data/" + String(g))
		if gd != null:
			for old_id: String in aliases:
				gd = TerrainScriptRefs.rewrite_script(gd, old_id, aliases[old_id]).data
			if gd is Dictionary and gd.has("result_signal"):
				var signal_name := normalize_gimmick_result_signal(gd.result_signal)
				if signal_name.is_empty():
					gd.erase("result_signal")
				else:
					gd.result_signal = signal_name
			out.append(gd)
	return out


# 天気の id から、その天気のマップギミックの台本（data フォルダからの相対パス）の一覧
static func weather_gimmicks(id: String) -> Array:
	var rules = load_json("res://data/strategy/rules.json")
	if not rules is Dictionary:
		return []
	return rules.get("weathers", {}).get(id, {}).get("gimmicks", [])
