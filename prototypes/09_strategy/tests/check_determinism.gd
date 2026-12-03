# 画面なしで戦闘を最後まで回し、同じ種なら同じ結果になるかを確かめる。
# 使い方（コマンドで）：godot --headless --path . --script res://tests/check_determinism.gd
extends SceneTree

const OldWater := preload("res://tests/support/legacy_water.gd")

const DataLoader := preload("res://scripts/data_loader.gd")
const BattleMap := preload("res://scripts/battle_map.gd")
const BattleSim := preload("res://scripts/battle_sim.gd")


func run(data: Dictionary, p_seed: int):
	var m := BattleMap.new()
	m.setup(data["map"], data["terrains"], data["rules"], data["objects"])
	var sim := BattleSim.new()
	sim.setup(m, data["stage"], data["units"], data["rules"], p_seed, data["gimmicks"])
	var t0 := Time.get_ticks_msec()
	# 部隊の命令も同じように与える（2秒目に、青の最初の部隊へ「移動」、3秒目に2番目の部隊へ「攻撃」）
	var limit := 3600
	while sim.winner == -1 and sim.tick < limit:
		if sim.tick == 60:
			sim.order_move(0, Vector2(sim.map.width * 0.5, sim.map.height * 0.5))
		if sim.tick == 90 and sim.squad_n > 1:
			for s in sim.squad_n:
				if sim.squad_team[s] == 1:
					sim.order_attack(1, s)
					break
		sim.step()
	var ms := Time.get_ticks_msec() - t0
	print("種 %d：%d 刻み（%.1f 秒ぶん）で決着 winner=%d 青 %d 体 赤 %d 体（計算 %d ms）" % [
		p_seed, sim.tick, sim.tick * sim.dt, sim.winner, sim.alive_count(0), sim.alive_count(1), ms])
	return sim


func _init() -> void:
	var data := DataLoader.load_all()
	OldWater.block_in_catalog(data.terrains)
	var a = run(data, 12345)
	var b = run(data, 12345)
	var c = run(data, 999)
	print("CHECKSUM " + a.checksum())
	var same: bool = a.checksum() == b.checksum()
	var diff: bool = a.checksum() != c.checksum()
	print("同じ種で同じ結果：", "はい" if same else "いいえ")
	print("別の種で違う結果：", "はい" if diff else "いいえ")
	quit(0 if same else 1)
