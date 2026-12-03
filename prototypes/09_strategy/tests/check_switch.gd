# 画面なしで「神との戦い」を最後まで回し、マップの切り替えが起きるか・同じ種で同じ結果になるかを確かめる
# 使い方：godot --headless --path . --script res://tests/check_switch.gd -- stage=god
extends SceneTree

const OldWater := preload("res://tests/support/legacy_water.gd")

const DataLoader := preload("res://scripts/data_loader.gd")
const BattleMap := preload("res://scripts/battle_map.gd")
const BattleSim := preload("res://scripts/battle_sim.gd")


func run(data: Dictionary, p_seed: int):
	var m := BattleMap.new()
	m.setup(data["map"], data["terrains"], data["rules"], data["objects"])
	var sim := BattleSim.new()
	sim.setup(m, data["stage"].duplicate(true), data["units"], data["rules"], p_seed, data["gimmicks"])
	var switched_at := -1
	while sim.winner == -1 and sim.tick < 6000:
		sim.step()
		if sim.map_switches > 0 and switched_at < 0:
			switched_at = sim.tick
			print("  %d 刻み目に切り替え：%s（%d×%d）" % [sim.tick, sim.map.name, sim.map.width, sim.map.height])
	print("種 %d：%d 刻みで決着 winner=%d 青 %d 赤 %d" % [p_seed, sim.tick, sim.winner, sim.alive_count(0), sim.alive_count(1)])
	return sim


func _init() -> void:
	var data := DataLoader.load_all()
	OldWater.block_in_catalog(data.terrains)
	var a = run(data, 12345)
	var b = run(data, 12345)
	print("CHECKSUM " + a.checksum())
	print("同じ種で同じ結果：", "はい" if a.checksum() == b.checksum() else "いいえ")
	quit()
