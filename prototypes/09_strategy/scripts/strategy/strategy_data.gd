# 戦略のデータ（data/strategy の JSON）を読んで、計算の部品（core）を作る
extends RefCounted

const DataLoader := preload("res://scripts/data_loader.gd")
const Core := preload("res://scripts/strategy/core.gd")


static func make_core():
	var c = Core.new()
	c.setup_data(DataLoader.load_json("res://data/strategy/scenario.json"), DataLoader.load_json("res://data/strategy/rules.json"),
		DataLoader.load_json("res://data/strategy/skills.json"), DataLoader.load_json("res://data/strategy/domestic.json"),
		DataLoader.load_json("res://data/units.json"))
	return c
