# 勝ち条件の判定の重さを測る（BATTLE-OBJECTIVES-2 §7 ①の計測。合否ではなく数字を出す）。
#   64×64 の地図に約2000体（40部隊×50体）、区域の占領（hold）16件で、判定1回（1刻み分）の時間を表示する。
extends SceneTree

const Loader := preload("res://scripts/data_loader.gd")
const Map := preload("res://scripts/battle_map.gd")
const Sim := preload("res://scripts/battle_sim.gd")
const Objectives := preload("res://scripts/battle_objectives.gd")
const SIZE := 64
const SQUADS := 40
const TROOPS := 49
const ROUNDS := 300


func _initialize() -> void:
	var data := Loader.load_all()
	var doc := Map.blank_dict(SIZE, SIZE)
	var objectives: Array = []
	for i in Objectives.MAX_ENTRIES:
		var x := (i % 4) * 16
		var y := (i / 4) * 16
		doc.areas["区域%d" % i] = [[x, y], [x + 11, y + 11]]
		objectives.append({"kind": "hold", "area": "区域%d" % i, "seconds": 3600, "winner": "attack" if i % 2 == 0 else "defend"})
	var soldier := {"hp": 100000, "atk": 0, "move": "foot", "range": 0, "ranged": true, "radius": 0.25, "speed": 0.0}
	var squads: Array = []
	for i in SQUADS:
		squads.append({"team": i % 2, "leader": "soldier", "troops": [{"type": "soldier", "count": TROOPS}],
			"x": 4.5 + (i % 8) * 7.5, "y": 4.5 + (i / 8) * 12.0, "facing": [1, 0], "hold": true})
	var stage := {"squads": squads, Objectives.RULE_FIELD: objectives}
	var map := Map.new()
	map.setup(doc, data.terrains, data.rules, data.objects)
	var sim := Sim.new()
	sim.setup(map, stage, {"soldier": soldier}, data.rules, 1436, [], data.effects, data.move_types)
	sim.set_auto(0, false)
	sim.set_auto(1, false)
	for i in 30:
		sim.step()
	var start := Time.get_ticks_usec()
	for i in ROUNDS:
		sim._check_objectives()
	var per := float(Time.get_ticks_usec() - start) / ROUNDS
	var counted := 0
	for row: Dictionary in sim.objective_progress_rows():
		counted += 1
	print("勝ち条件の判定の重さ：ユニット %d 体、条件 %d 件（hold）、進みのある条件 %d 件、1刻みあたり %.1f マイクロ秒（%d 回の平均）"
		% [sim.n, objectives.size(), counted, per, ROUNDS])
	quit(int(sim.n < 1500 or sim.winner != -1))
