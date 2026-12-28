# 橋の上と下の足場（#49）の重さを測る（CI では回さない。手で回す測定用）。
# 128×96 の平地の真ん中を東西に川（入れない）が流れ、南北に渡る幅3マスの高い橋が2本。
# 北と南の両軍 60 部隊ずつ（隊長＋兵8＝1,080 体）が CPU のまま戦う。同じ戦闘を、
#   plain：下を通れない普通の橋（今までと同じ）、under：下を通れる橋（定義の under）
# で回し、1刻み（sim.step 全体）の時間の中央値と照合値を出す。
# 使い方：godot --headless --path . --script res://tests/bench_bridge_two_level.gd -- plain|under|both [回数] [wide|narrow] [種…]
#   wide：川を橋の高い所と同じ幅（10 マス）にする。下の面はできるが下は川で入れないので、誰も下に入らず、
#   戦闘の流れは plain と同じ（照合値も同じになるはず）。新しい計算の道そのものの重さだけを比べられる。
#   古いコード（under を知らない版）でも plain は同じ台本で回せる（under の欄は無視される）。
extends SceneTree

const DataLoader := preload("res://scripts/data_loader.gd")
const BattleMap := preload("res://scripts/battle_map.gd")
const BattleSim := preload("res://scripts/battle_sim.gd")

const W := 128
const H := 96
const RIVER_Y := 46        # 川の北の端（4 マス）
const BRIDGE_Y := 40       # 橋の北の端（16 マス。両端3マスは坂、真ん中10マスは高さ20）
const BRIDGES := [40, 88]  # 橋の西の端の x
const SQUADS_PER_SIDE := 60
const TROOPS := 8
const SEED := 4049
const TICKS := 900

var wide := false   # 川を橋の高い所と同じ幅にする


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var mode: String = args[0] if args.size() > 0 else "both"
	var repeat: int = int(args[1]) if args.size() > 1 else 1
	wide = args.size() > 2 and args[2] == "wide"
	var seeds: Array = [SEED]
	if args.size() > 3:
		seeds = []
		for k in range(3, args.size()): seeds.append(int(args[k]))
	var data := DataLoader.load_all()
	print("川の幅：%s" % ("10 マス（下の面は川で入れない）" if wide else "4 マス"))
	print("地図 %d×%d、川1本・橋2本（幅3）、両軍 %d 部隊×%d 体、%d 刻み、種 %d" % [W, H, SQUADS_PER_SIDE, TROOPS + 1, TICKS, SEED])
	var modes: Array = ["plain", "under"] if mode == "both" else [mode]
	for r in repeat:
		for s: int in seeds:
			for m: String in modes:
				_run(data, m == "under", s)
	quit()


static func bridge_def(under: bool) -> Dictionary:
	var cells: Array = []
	var footing := {}
	for dy in 16:
		for dx in 3:
			cells.append([dx, dy])
			var from_end := mini(dy, 15 - dy)
			if from_end < 3:
				footing["%d,%d" % [dx, dy]] = 5 * (from_end + 1)
	var def := {"name": "高い橋", "cells": cells, "walkable": true, "height": 20, "footing": footing}
	if under: def["under"] = {"clearance": 16}
	return def


func _new_battle(data: Dictionary, under: bool, seed_value: int) -> BattleSim:
	var raw := BattleMap.blank_dict(W, H)
	raw.terrain_palette = {"g": "grass", "r": "river_03"}
	for y in (range(BRIDGE_Y + 3, BRIDGE_Y + 13) if wide else range(RIVER_Y, RIVER_Y + 4)):
		raw.terrain[y] = "r".repeat(W)
	raw.objects = []
	for x: int in BRIDGES:
		raw.objects.append({"id": "bench_bridge", "x": x, "y": BRIDGE_Y})
	raw.deploy = [
		{"role": "attack", "dir": "north", "team": 0, "rect": [[4, 2], [123, 30]]},
		{"role": "defend", "team": 1, "rect": [[4, 65], [123, 93]]},
	]
	var defs: Dictionary = data.objects.duplicate()
	defs.bench_bridge = bridge_def(under)
	var map := BattleMap.new()
	map.setup(raw, data.terrains, data.rules, defs)
	var squads: Array[Dictionary] = []
	for team in 2:
		for slot in SQUADS_PER_SIDE:
			var leader := "archer" if slot % 4 == 3 else "knight"
			var troop := "archer" if slot % 4 == 3 else "soldier"
			squads.append({"team": team, "leader": leader, "troops": [{"type": troop, "count": TROOPS}]})
	var stage := {"sides": {"0": {"role": "attack", "dir": "north"}, "1": {"role": "defend"}}, "squads": squads}
	var sim := BattleSim.new()
	sim.setup(map, stage, data.units, data.rules, seed_value, [], data.effects, data.move_types)
	return sim


func _run(data: Dictionary, under: bool, seed_value: int) -> void:
	var sim := _new_battle(data, under, seed_value)
	var layers: bool = sim.native.has_method("get_unit_layers")
	var times := PackedFloat64Array()
	var below_ticks := 0
	var deck_ticks := 0
	for t in TICKS:
		var start := Time.get_ticks_usec()
		sim.step()
		times.append((Time.get_ticks_usec() - start) / 1000.0)
		if layers and t % 30 == 0:
			var lv: PackedByteArray = sim.native.get_unit_layers()
			below_ticks += lv.count(2)
			deck_ticks += lv.count(1)
		if sim.winner != -1: break
	var sorted := times.duplicate()
	sorted.sort()
	var total := 0.0
	for v in times: total += v
	var median: float = sorted[sorted.size() / 2]
	var p95: float = sorted[mini(sorted.size() - 1, int(sorted.size() * 0.95))]
	# C++ の1刻みの中の内訳（升目・部隊の作戦・1体ずつの行動・残り。合計 ms）
	var prof: Variant = sim.native.get_profile() if sim.native.has_method("get_profile") else []
	print("  内訳（合計 ms）：", prof)
	print("種 %d %s：%d 体、%d 刻み、中央値 %.3f ms、p95 %.3f ms、平均 %.3f ms、生き残り 青 %d 赤 %d、下の面 %s マス、見本の lv1 %d・lv2 %d、%s" % [
		seed_value, "under" if under else "plain", sim.n, times.size(), median, p95, total / times.size(), sim.alive_count(0), sim.alive_count(1),
		str(sim.native.get_under_count()) if layers else "-", deck_ticks, below_ticks, sim.checksum()])
