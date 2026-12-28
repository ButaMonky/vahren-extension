# 弾を止める壁（blocks_shots、#3117）の重さと、CPU の弓が壁に撃ち続けないかを測る（CI では回さない。手で回す測定用）。
# 128×96 の平地の真ん中（y=47・48）を東西に、blocks_shots の壁が並ぶ（20 マスごとに幅 4 の切れ目）。
# 北と南の両軍 60 部隊ずつ（弓の隊長＋弓兵8＝1,080 体）が CPU のまま戦う。
#   wall：壁あり、none：壁の物を blocks_shots の無い壁にする（止める物が地図に無い＝今までと同じ道）。
# 1刻み（sim.step 全体）の時間の中央値・止められた弾の数・照合値を出す。
# 使い方：godot --headless --path . --script res://tests/bench_shot_wall.gd -- wall|none|both [回数] [種…]
extends SceneTree

const DataLoader := preload("res://scripts/data_loader.gd")
const BattleMap := preload("res://scripts/battle_map.gd")
const BattleSim := preload("res://scripts/battle_sim.gd")

const W := 128
const H := 96
const WALL_Y := 47          # 壁の北の列（2 列）
const GAP_EVERY := 20       # 切れ目の間隔
const GAP := 4              # 切れ目の幅
const SQUADS_PER_SIDE := 60
const TROOPS := 8
const SEED := 3117
const TICKS := 900


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var mode: String = args[0] if args.size() > 0 else "both"
	var repeat: int = int(args[1]) if args.size() > 1 else 1
	var seeds: Array = [SEED]
	if args.size() > 2:
		seeds = []
		for k in range(2, args.size()): seeds.append(int(args[k]))
	var data := DataLoader.load_all()
	print("地図 %d×%d、y=%d〜%d に壁（%d マスごとに幅 %d の切れ目）、両軍 %d 部隊×%d 体（弓）、%d 刻み" % [
		W, H, WALL_Y, WALL_Y + 1, GAP_EVERY, GAP, SQUADS_PER_SIDE, TROOPS + 1, TICKS])
	var modes: Array = ["none", "wall"] if mode == "both" else [mode]
	for r in repeat:
		for s: int in seeds:
			for m: String in modes:
				_run(data, m == "wall", s)
	quit()


func _new_battle(data: Dictionary, blocks: bool, seed_value: int) -> BattleSim:
	var raw := BattleMap.blank_dict(W, H)
	raw.objects = []
	for y in [WALL_Y, WALL_Y + 1]:
		for x in W:
			if x % GAP_EVERY < GAP: continue   # 切れ目
			raw.objects.append({"id": "bench_wall", "x": x, "y": y})
	raw.deploy = [
		{"role": "attack", "dir": "north", "team": 0, "rect": [[4, 2], [123, 30]]},
		{"role": "defend", "team": 1, "rect": [[4, 65], [123, 93]]},
	]
	var defs: Dictionary = data.objects.duplicate()
	defs.bench_wall = {"name": "壁", "cells": [[0, 0]], "passable": false, "height": 12}
	if blocks: defs.bench_wall["blocks_shots"] = true
	var map := BattleMap.new()
	map.setup(raw, data.terrains, data.rules, defs)
	var squads: Array[Dictionary] = []
	for team in 2:
		for slot in SQUADS_PER_SIDE:
			squads.append({"team": team, "leader": "archer", "troops": [{"type": "archer", "count": TROOPS}]})
	var stage := {"sides": {"0": {"role": "attack", "dir": "north"}, "1": {"role": "defend"}}, "squads": squads}
	var sim := BattleSim.new()
	sim.setup(map, stage, data.units, data.rules, seed_value, [], data.effects, data.move_types)
	return sim


func _run(data: Dictionary, blocks: bool, seed_value: int) -> void:
	var sim := _new_battle(data, blocks, seed_value)
	var times := PackedFloat64Array()
	for t in TICKS:
		var start := Time.get_ticks_usec()
		sim.step()
		times.append((Time.get_ticks_usec() - start) / 1000.0)
		if sim.winner != -1: break
	var sorted := times.duplicate()
	sorted.sort()
	var total := 0.0
	for v in times: total += v
	var median: float = sorted[sorted.size() / 2]
	var p95: float = sorted[mini(sorted.size() - 1, int(sorted.size() * 0.95))]
	var blocked: String = str(sim.native.get_shots_blocked()) if sim.native.has_method("get_shots_blocked") else "-"
	print("種 %d %s：%d 体、%d 刻み、中央値 %.3f ms、p95 %.3f ms、平均 %.3f ms、生き残り 青 %d 赤 %d、止められた弾 %s、%s" % [
		seed_value, "wall" if blocks else "none", sim.n, times.size(), median, p95, total / times.size(),
		sim.alive_count(0), sim.alive_count(1), blocked, sim.checksum()])
