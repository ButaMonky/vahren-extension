# 旧試験が元の水の規則を明示して実行するための設定。
extends RefCounted

const Effects := preload("res://scripts/effect_data.gd")


static func block_in_catalog(terrains: Dictionary) -> void:
	var water: Dictionary = terrains.water.duplicate()
	water.cost = null
	Effects.finish_terrain(water)
	terrains.water = water


static func block_on_map(map) -> void:
	var water: Dictionary = map.terrain_overrides.get("water", {}).duplicate()
	water.cost = null
	map.terrain_overrides.water = water
	map.refresh_terrain_overrides()
	map._edges.clear()
