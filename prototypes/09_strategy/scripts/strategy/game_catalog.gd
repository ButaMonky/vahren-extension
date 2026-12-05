# ゲーム内の勢力と各シナリオの勢力IDの対応は catalog.json に明記する。
extends RefCounted

const Loader := preload("res://scripts/data_loader.gd")
const CATALOG := "res://data/games/catalog.json"

static var _entries: Array[Dictionary] = []


static func games() -> Array[Dictionary]:
	if _entries.is_empty():
		var entries: Variant = Loader.load_json(CATALOG)
		if entries is Array:
			_entries.assign(entries)
	return _entries.duplicate(true)


static func game(id: String) -> Dictionary:
	for entry: Dictionary in games():
		if entry.id == id:
			return entry
	return {}


static func choices(game_id: String, faction_id: String) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for scenario: Dictionary in game(game_id).get("scenarios", []):
		if scenario.factions.has(faction_id):
			result.append({"id": scenario.id, "name": scenario.name, "faction": scenario.factions[faction_id]})
	return result


static func load_scenario(game_id: String, scenario_id: String) -> Dictionary:
	for definition: Dictionary in game(game_id).get("scenarios", []):
		if definition.id != scenario_id:
			continue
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
