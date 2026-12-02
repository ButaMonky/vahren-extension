# 戦略のデータ（data/strategy の JSON）を読んで、計算の部品（core）を作る
extends RefCounted

const DataLoader := preload("res://scripts/data_loader.gd")
const Core := preload("res://scripts/strategy/core.gd")
const Tileset := preload("res://scripts/tileset.gd")


static func make_core(scenario_override: Dictionary = {}):
	var c = Core.new()
	var scenario := scenario_override.duplicate(true)
	if scenario.is_empty():
		scenario = DataLoader.load_json("res://data/strategy/scenario.json")
	c.setup_data(scenario, DataLoader.load_json("res://data/strategy/rules.json"),
		DataLoader.load_json("res://data/strategy/skills.json"), DataLoader.load_json("res://data/strategy/domestic.json"),
		DataLoader.load_json("res://data/units.json"))
	c.custom_scenario = not scenario_override.is_empty()
	return c


static func map_texture(source: String) -> Texture2D:
	if source.is_empty():
		return null
	var path := source if source.is_absolute_path() else "res://data/" + source
	if ResourceLoader.exists(path, "Texture2D"):
		return ResourceLoader.load(path, "Texture2D") as Texture2D
	if not FileAccess.file_exists(path):
		return null
	var image := Tileset.load_png(path)
	return ImageTexture.create_from_image(image) if image != null and not image.is_empty() else null
