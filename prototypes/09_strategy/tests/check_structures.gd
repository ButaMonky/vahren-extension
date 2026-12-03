# 画面なしで攻城戦を回し、体力のある物（城門・世界樹など）の状態の移り変わりを表示する
extends SceneTree

const OldWater := preload("res://tests/support/legacy_water.gd")

const DataLoader := preload("res://scripts/data_loader.gd")
const BattleMap := preload("res://scripts/battle_map.gd")
const BattleSim := preload("res://scripts/battle_sim.gd")


func _init() -> void:
	var data := DataLoader.load_all()
	OldWater.block_in_catalog(data.terrains)
	var m := BattleMap.new()
	m.setup(data["map"], data["terrains"], data["rules"], data["objects"])
	var sim := BattleSim.new()
	sim.setup(m, data["stage"].duplicate(true), data["units"], data["rules"], 12345, data["gimmicks"])
	print("体力のある物：%d 個" % sim.structures.list.size())
	while sim.winner == -1 and sim.tick < 6000:
		sim.step()
		for ev in sim.view_events:
			if ev.get("type", "") == "object_state":
				var ob: Dictionary = sim.structures.list[int(ev["index"])]["ob"]
				print("  %d 刻み：%s (%d,%d) → %s" % [sim.tick, ob["id"], ob["x"], ob["y"], ev["state"]])
		sim.view_events.clear()
	print("決着 %d 刻み winner=%d" % [sim.tick, sim.winner])
	quit()
