# ゲーム内の勢力と各シナリオの勢力IDの対応は catalog.json に明記する。
extends RefCounted

const Loader := preload("res://scripts/data_loader.gd")
const Document := preload("res://scripts/strategy/scenario_authoring.gd")
const Portable := preload("res://scripts/strategy/portable_game.gd")
const Assets := preload("res://scripts/strategy/scenario_assets.gd")
const CATALOG := "res://data/games/catalog.json"

static var _entries: Array[Dictionary] = []
static var _registered: Array[Dictionary] = []
static var _registered_loaded := false


static func games() -> Array[Dictionary]:
	if _entries.is_empty():
		var entries: Variant = Loader.load_json(CATALOG)
		if entries is Array:
			_entries.assign(entries)
	if not _registered_loaded:
		refresh_registered()
	var result := _entries.duplicate(true)
	result.append_array(_registered.duplicate(true))
	return result


static func refresh_registered() -> void:
	_registered = Portable.registered_games()
	_registered_loaded = true


static func game(id: String) -> Dictionary:
	for entry: Dictionary in games():
		if entry.id == id:
			return entry
	return {}


static func choices(game_id: String, faction_id: String) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for scenario: Dictionary in game(game_id).get("scenarios", []):
		var person: String = scenario.get("persons", {}).get(faction_id, "")
		if not person.is_empty():
			result.append({"id": scenario.id, "name": scenario.name, "faction": "", "person": person})
		elif scenario.factions.has(faction_id):
			result.append({"id": scenario.id, "name": scenario.name, "faction": scenario.factions[faction_id]})
	return result


static func load_scenario(game_id: String, scenario_id: String) -> Dictionary:
	for definition: Dictionary in game(game_id).get("scenarios", []):
		if definition.id != scenario_id:
			continue
		if Portable.valid_game_id(game_id):
			var document := Document.new()
			if document.open(definition.source) != OK or document.data.get(Assets.WORK_ID) != definition.work_id:
				return {}
			document.data.name = definition.name
			return document.data
		var scenario: Variant = Loader.load_json(definition.source)
		if not scenario is Dictionary:
			return {}
		scenario.name = definition.name
		if definition.has("intro"):
			var intro: Variant = Loader.load_json(definition.intro)
			if not intro is Dictionary:
				return {}
			scenario.events.push_front(intro)
			for faction: String in scenario.intro_events:
				scenario.intro_events[faction] = intro.id
		if definition.has("base_maps"):
			for base: Dictionary in scenario.bases:
				if definition.base_maps.has(base.id):
					base.maps.default = definition.base_maps[base.id]
		return scenario
	return {}

# 登録したゲームのシナリオは、移設後も同じ作品IDで保存から見つける。
static func work_identity(game_id: String, scenario_id: String) -> Dictionary:
	if not Portable.valid_game_id(game_id):
		return {}
	for scenario: Dictionary in game(game_id).get("scenarios", []):
		if scenario.id == scenario_id:
			var identity := Assets.portable_identity(scenario.source)
			return identity if identity.get("id") == scenario.work_id else {}
	return {}


static func picture(path: String) -> Texture2D:
	if path.is_empty():
		return null
	if path.begins_with("res://"):
		return load(path) as Texture2D if ResourceLoader.exists(path) else null
	if FileAccess.file_exists(path):
		var image := Image.load_from_file(path)
		if image != null and not image.is_empty():
			return ImageTexture.create_from_image(image)
	return null


# 作者の曲も既存の音量設定・フェードと同じ経路で再生する。
static func menu_track(game: Dictionary, audio: Node) -> String:
	var path: String = game.get("music_path", "")
	if not path.is_empty():
		var id: String = game.id + "_menu"
		var track := {"file": path, "loop": true}
		if game.has("music_loop_seconds"):
			track.loop_seconds = game.music_loop_seconds.duplicate()
		audio.tracks[id] = track
		return id
	return audio.cues.get(game.get("music", ""), "")


static func play_menu(game: Dictionary, audio: Node) -> void:
	var track := menu_track(game, audio)
	if track.is_empty():
		audio.stop_music({"fade": 0.35})
	else:
		audio.play_music(track, {"sync": "now", "fade": 0.35})
