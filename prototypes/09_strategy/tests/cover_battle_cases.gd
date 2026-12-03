# 岩場に積もった雪を戦闘中に取り除き、経路・通行・効果が切り替わることを調べる。
# 地面そのものが雪の戦場でも同じ経路と効果になることを対照にする。
extends RefCounted

const OldWater := preload("res://tests/support/legacy_water.gd")

const BattleMap := preload("res://scripts/battle_map.gd")
const BattleSim := preload("res://scripts/battle_sim.gd")
const DataLoader := preload("res://scripts/data_loader.gd")
const CENTER := Vector2i(5, 2)


# 幅のある岩場に一列の雪を置く。別のマスでは、雪の下でギミックが岩を水に変える。
static func make_sim(data: Dictionary, snow_ground: bool) -> BattleSim:
	var field := BattleMap.blank_dict(18, 5)
	field.terrain_palette = {"g": "rock"}
	var map := BattleMap.new()
	map.setup(field, data.terrains, data.rules, data.objects)
	for x in range(2, 13):
		var c := Vector2i(x, 2)
		if snow_ground:
			map.terrain[map.idx(c)] = "snow"
		else:
			map.set_cover_at(c, "snow")
	var units: Dictionary = data.units.duplicate(true)
	units.soldier.on_tags = {"雪": [{"id": "guard"}]}
	var moves: Dictionary = data.move_types.duplicate(true)
	moves["snow_only"] = {"tags": {"岩": {"enter": false}}}
	var squads := [
		{"team": 0, "leader": "soldier", "x": 5.5, "y": 2.5, "facing": [1, 0], "troops": []},
		{"team": 1, "leader": "soldier", "x": 17.5, "y": 4.5, "facing": [-1, 0], "troops": []}]
	var changes := [{"tracks": [{"type": "terrain", "t0": 0, "duration": 1, "cells": [[10, 2, 0, "water"]]}]}]
	var sim := BattleSim.new()
	sim.setup(map, {"squads": squads}, units, data.rules, 106, changes, data.effects, moves)
	for team_id in 2:
		sim.set_auto(team_id, false)
	return sim


# 表示用のビットと別に、兵に実際にかかっている効果の名前を読む。
static func applied(sim: BattleSim) -> Array:
	var values: PackedInt32Array = sim.native.get_unit_effects(0)
	var names := []
	for k in range(0, values.size(), 3):
		names.append(sim.effect_ids[values[k]])
	return names


# 地形交換の前後で同じ命令を出し、再実行時の照合値を比べる。
static func finish(sim: BattleSim) -> String:
	for k in 30:
		sim.step()
	for x in range(2, 13):
		sim.map.set_cover_at(Vector2i(x, 2), "")
	for k in 90:
		sim.step()
	sim.order_move(0, Vector2(12.5, 1.5))
	for k in 45:
		sim.step()
	return sim.checksum()


# cover_core の集計へ各結果を渡す。
static func run(check: Callable) -> void:
	var data := DataLoader.load_all()
	OldWater.block_in_catalog(data.terrains)
	var sim := make_sim(data, false)
	var plain_snow := make_sim(data, true)
	var i := sim.map.idx(CENTER)
	var snow_mt := sim.move_ids.find("snow_only") + 2
	var start := Vector2i(1, 2)
	var goal := Vector2i(13, 2)
	var snow_path: PackedVector2Array = sim.native.find_path(start, goal, false)
	check.call("雪の覆いで地面が雪のときと同じ経路", snow_path, plain_snow.native.find_path(start, goal, false))
	check.call("雪の覆いで足元の重さが15", sim.cell_props(i)[1], 15)
	check.call("雪の覆いで追加の動き方が通れる", sim.native.get_regions(snow_mt)[i] >= 0, true)
	for k in 30:
		sim.step()
		plain_snow.step()
	check.call("雪の効果と雪の印で兵に冷えと守り", applied(sim), ["chill", "guard"])
	check.call("雪原と同じ効果の照合", sim.eff[0], plain_snow.eff[0])
	check.call("覆いの下だけ岩から水に変わる", sim.map.terrain[sim.map.idx(Vector2i(10, 2))], "water")
	check.call("下の地形が変わっても雪の上は歩ける", sim.native.get_regions(0)[sim.map.idx(Vector2i(10, 2))] >= 0, true)
	for x in range(2, 13):
		sim.map.set_cover_at(Vector2i(x, 2), "")
	check.call("覆いを外すと岩の重さ13に戻る", sim.cell_props(i)[1], 13)
	check.call("追加の動き方が岩の上を通れなくなる", sim.native.get_regions(snow_mt)[i], -1)
	check.call("ギミックで水になった所は覆いを外すと通れない", sim.native.get_regions(0)[sim.map.idx(Vector2i(10, 2))], -1)
	check.call("覆いを外すと歩きの経路が変わる", sim.native.find_path(start, goal, false) != snow_path, true)
	for k in 90:
		sim.step()
	check.call("岩場では冷えと雪の印の効果が切れる", applied(sim), [])
	check.call("岩場では地形の表示用効果も消える", sim.eff[0], 0)
	check.call("途中で覆いを外した戦闘も同じ種で同じ結果", finish(make_sim(data, false)), finish(make_sim(data, false)))
