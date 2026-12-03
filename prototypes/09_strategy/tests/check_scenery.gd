# 同梱の谷に木を 0 本・1 本・通常どおり置き、部隊の決着を比べる。
# さらに小さい地図で実際の台本を動かし、景観物が傷つき、燃え、壊れる順を調べる。
extends SceneTree

const OldWater := preload("res://tests/support/legacy_water.gd")

const DataLoader := preload("res://scripts/data_loader.gd")
const BattleMap := preload("res://scripts/battle_map.gd")
const BattleSim := preload("res://scripts/battle_sim.gd")
var passed := 0
var failed := 0


# 結果を数えて、失敗した項目だけを表示する。
func check(ok: bool, what: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		printerr("失敗 ", what)


# 同じ地図・同じ命令で景観物の本数だけを変える。元の同梱ファイルは触らない。
func valley(data: Dictionary, limit: int) -> Array:
	var m := BattleMap.new()
	m.setup(data.map, data.terrains, data.rules, data.objects)
	m.freeze_auto_objects()
	var keep: Array = []
	var count := 0
	for ob in m.objects:
		if ob.def.get("scenery", false) and ob.def.has("hp"):
			if limit >= 0 and count >= limit: continue
			count += 1
		keep.append(ob)
	m.objects = keep
	m.rebuild_objects()
	var sim := BattleSim.new()
	sim.setup(m, data.stage.duplicate(true), data.units, data.rules, 12345, data.gimmicks)
	check(sim.scenery.list.size() == count and (count == limit if limit >= 0 else count > 1), "景観物の本数 %d" % count)
	while sim.winner == -1 and sim.tick < 3600:
		if sim.tick == 60:
			sim.order_move(0, Vector2(m.width * 0.5, m.height * 0.5))
		if sim.tick == 90:
			for s in sim.squad_n:
				if sim.squad_team[s] == 1:
					sim.order_attack(1, s)
					break
		sim.step()
	var result := [sim.n, sim.squad_n, sim.winner, sim.tick, sim.alive_count(0), sim.alive_count(1), sim.checksum().get_slice("hash=", 1)]
	print("木 %d 本：%s" % [count, result])
	return result


# 火・毒・範囲攻撃・城門を離して置き、何からダメージを受けたかを区別できるようにする。
func field(data: Dictionary, map_seed: int, battle_seed: int) -> BattleSim:
	var raw := BattleMap.blank_dict(30, 8)
	raw.terrain_palette = {"g": "dirt", "f": "forest"}
	raw.terrain[2] = "ggffffff" + "g".repeat(22)
	raw.variation_seed = map_seed
	raw.terrain_overrides = {"magma": {"can_cover": true}}
	for x in range(2, 8):
		raw.objects.append({"id": "test_wood" if x < 7 else "test_fence", "x": x, "y": 2})
	raw.objects.append({"id": "test_gate", "x": 15, "y": 2})
	raw.zones = [{"effect": "burn", "shape": "circle", "center": [7.5, 2.5], "radius": 0.1}]
	var defs: Dictionary = data.objects.duplicate()
	defs.test_wood = {"hp": 100, "burnable": true, "scenery": true, "passable": true}
	defs.test_fence = {"hp": 100, "burnable": true, "scenery": true, "passable": false}
	defs.test_gate = {"hp": 100, "siege_target": true, "passable": false}
	var m := BattleMap.new()
	m.setup(raw, data.terrains, data.rules, defs)
	var stage := {"squads": []}
	for team in 2:
		stage.squads.append({"team": team, "leader": "soldier", "x": 1 + team * 26, "y": 6,
			"facing": [1 - team * 2, 0], "troops": [], "hold": true})
	var tracks := [
		{"type": "terrain", "t0": 0, "duration": 0.04, "cells": [[2, 2, 0, "poison"], [3, 2, 0, "magma"]]},
		{"type": "hazard", "shape": "rect", "rect": [[5, 2], [5, 2]], "t0": 0.1, "t1": 0.13, "dps": 1500},
		{"type": "hazard", "shape": "circle", "center": [4.5, 2.5], "radius": 0.1, "t0": 0.1, "t1": 0.17, "dps": 1200}]
	var sim := BattleSim.new()
	sim.setup(m, stage, data.units, data.rules, battle_seed, [{"tracks": tracks}], data.effects)
	return sim


# 地形変更後の体力、景観専用の種、通常の城門、地図の切り替えを戦闘の入口から確認する。
func fire_test(data: Dictionary) -> void:
	var a := field(data, 7, 12345)
	var b := field(data, 7, 999)
	var c := field(data, 8, 12345)
	for t in 6:
		for sim in [a, b, c]: sim.step()
	var items := a.scenery.list
	check(items.size() == 6 and a.n == 3 and a.structures.list.size() == 1, "景観物は部隊外、通常の城門は従来の部隊")
	check(a.map.terrain_def(Vector2i(2, 2)).name == "毒沼" and items[0].hp == 100 and a.map.objects.has(items[0].ob), "林を毒沼に変えても木が残る")
	check(items[1].ob.state == "burning" and items[5].ob.state == "burning", "マグマと火の効果範囲で着火")
	check(items[2].ob.state == "burning" and items[2].hp < 20.0, "円形の攻撃で着火し、攻撃終了後も燃える")
	check(items[3].ob.state == "damaged" and is_equal_approx(items[3].hp, 50.0) and items[4].hp == 100, "矩形の内側だけが傷つく")
	check(items[1].hp == b.scenery.list[1].hp and items[1].hp != c.scenery.list[1].hp, "燃える勢いは地図の種で決まり、部隊の種から独立")
	var order: Array = []
	for ev in a.view_events:
		if ev.type == "scenery_state" and ev.state == "burning": order.append(ev.ob.x)
	check(order == [3, 7, 4], "同時に着火する木は物の番号順")
	for sim in [a, b]:
		sim.map.set_cover_at(Vector2i(6, 2), "magma")
		sim.step()
		sim.map.set_cover_at(Vector2i(6, 2), "")
	check(items[4].ob.get("state") == "burning", "戦闘中にかぶせたマグマでも着火")
	for t in 420:
		a.step()
		b.step()
	check(items[1].hp == 0 and items[1].ob.state == "broken" and items[5].hp == 0 and a.map.blocked[a.map.idx(Vector2i(7, 2))] == 0, "燃え尽きると柵を通れる")
	check(a.view_events.size() == b.view_events.size(), "別の部隊の種でも景観の状態変化の回数が一致")
	var next_map := BattleMap.blank_dict(30, 8)
	next_map.terrain_palette = {"g": "dirt"}
	next_map.objects = [{"id": "test_wood", "x": 4, "y": 2}]
	a.switch_map(next_map, [], "keep")
	a.step()
	check(a.scenery.list.size() == 1 and a.scenery.list[0].hp == 100, "地図を切り替えると前の地図の火と当たり判定は残らない")


# 個別の戦闘試験と、旧版の決着との照合をまとめる。
func _init() -> void:
	var data := DataLoader.load_all()
	OldWater.block_in_catalog(data.terrains)
	var baseline := valley(data, 0)
	check(baseline[0] == 342 and baseline.slice(2) == [1, 2942, 0, 34, "cb28a9fe94cc8b20"], "同梱の谷の従来の決着")
	check(valley(data, 1) == baseline, "木 1 本で登録数・生存・決着・照合値が一致")
	check(valley(data, -1) == baseline, "地図全体の木で登録数・生存・決着・照合値が一致")
	fire_test(data)
	print("景観物の試験　成功 %d、失敗 %d" % [passed, failed])
	quit(1 if failed else 0)
