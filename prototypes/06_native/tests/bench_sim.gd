# 計算の重さを測る（画面なし）。使い方: godot --headless --path . --script res://tests/bench_sim.gd [-- stage=small]
extends SceneTree
const DataLoader := preload("res://scripts/data_loader.gd")
const BattleMap := preload("res://scripts/battle_map.gd")
const BattleSim := preload("res://scripts/battle_sim.gd")

func _initialize() -> void:
	var data := DataLoader.load_all()
	var t0 := Time.get_ticks_usec()
	var m := BattleMap.new()
	m.setup(data["map"], data["terrains"], data["rules"], data["objects"])
	var sim := BattleSim.new()
	sim.setup(m, data["stage"], data["units"], data["rules"], 1)
	print("ユニット %d 体・部隊 %d・準備 %.0f ms" % [sim.n, sim.squad_n, (Time.get_ticks_usec() - t0) / 1000.0])
	var times := PackedFloat32Array()
	var n := 900
	for i in n:
		var a := Time.get_ticks_usec()
		sim.step()
		times.append((Time.get_ticks_usec() - a) / 1000.0)
		if sim.winner != -1:
			break
	var s := times.duplicate()
	s.sort()
	var total := 0.0
	for x in s:
		total += x
	print("1刻み 平均 %.2f ms / 遅い1%% %.2f ms / 最大 %.2f ms（%d 刻み = %.0f 秒ぶん。30刻み/秒なら 33 ms 以内）" % [
		total / s.size(), s[int(s.size() * 0.99)], s[s.size() - 1], s.size(), s.size() * sim.dt])
	var pr: PackedFloat32Array = sim.profile()
	print("内訳（平均 ms）：グリッド %.3f / 部隊 %.3f / ユニット %.3f / 押し合い %.3f" % [pr[0] / s.size(), pr[1] / s.size(), pr[2] / s.size(), pr[3] / s.size()])
	print("残り 青 %d 体 赤 %d 体  winner=%d" % [sim.alive_count(0), sim.alive_count(1), sim.winner])
	quit()
