# 攻城の作戦（scripts/siege_ai.gd）を画面なしで確かめる。
#   1. 門のある城：攻め側は門を選んで壊し、中へ入ったらふだんの動きに戻る
#   2. 門の無い城：城壁を壊しに行く
#   3. 守り側は待つ（自分の城は壊さない）
#   4. 野戦（壁なし）：作戦は口を出さない
#   5. 重みを変えると選ぶものが変わる（門より壁の点数を高くすると壁へ）
extends SceneTree

const DataLoader := preload("res://scripts/data_loader.gd")
const BattleMap := preload("res://scripts/battle_map.gd")
const BattleSim := preload("res://scripts/battle_sim.gd")
const SiegeAI := preload("res://scripts/siege_ai.gd")

var ok := 0
var ng := 0
var data := {}


func check(label: String, cond: bool) -> void:
	if cond:
		ok += 1
		print("OK ", label)
	else:
		ng += 1
		print("NG ", label)


# 幅 40×30 の草原。walls=true なら (20..30, 8..20) を石の城壁で囲む。gate=true なら西の辺の真ん中に門
func make_map(walls: bool, gate: bool) -> Dictionary:
	var m := BattleMap.blank_dict(40, 30)
	if walls:
		for x in range(20, 31):
			for y in range(8, 21):
				if x != 20 and x != 30 and y != 8 and y != 20:
					continue
				if gate and x == 20 and y == 14:
					m.objects.append({"id": "gate_wood", "x": x, "y": y, "team": 1})
				else:
					m.objects.append({"id": "wall_stone", "x": x, "y": y, "h": 18, "team": 1})
	return m


func run(map_dict: Dictionary, cfg := {}, attack_auto := true, ticks := 4000, objects := {}, defend_auto := true) -> BattleSim:
	var m := BattleMap.new()
	m.setup(map_dict, data["terrains"], data["rules"], objects if not objects.is_empty() else data["objects"])
	var stage := {"map": "試験", "sides": {"0": {"role": "attack"}, "1": {"role": "defend"}}, "squads": [
		{"team": 0, "leader": "knight", "x": 6, "y": 14, "facing": [1, 0], "troops": [{"type": "soldier", "count": 8}]},
		{"team": 0, "leader": "knight", "x": 6, "y": 18, "facing": [1, 0], "troops": [{"type": "archer", "count": 5}]},
		{"team": 1, "leader": "soldier", "x": 25, "y": 14, "facing": [-1, 0], "troops": [{"type": "soldier", "count": 3}]},
	]}
	var sim := BattleSim.new()
	sim.auto_teams = [attack_auto, defend_auto]
	sim.setup(m, stage, data["units"], data["rules"], 777, [])
	if not cfg.is_empty():
		sim.siege.cfg = cfg
	while sim.winner == -1 and sim.tick < ticks:
		sim.step()
	return sim


func kinds(sim: BattleSim, squad: int) -> Array:
	var out: Array = []
	for e in sim.siege.log:
		if e[1] == squad and not out.has(e[2]):
			out.append(e[2])
	return out


func _init() -> void:
	data = DataLoader.load_all()
	# 1. 門のある城
	var sim := run(make_map(true, true))
	var gate_broken := false
	for st in sim.structures.list:
		if st.ob.id == "gate_wood" and st.state == "broken": gate_broken = true
	print("  記録：", sim.siege.log.slice(0, 8))
	check("攻め側の歩兵は門を選ぶ", kinds(sim, 0).size() > 0 and kinds(sim, 0)[0] == "break_gate")
	check("門が壊れる", gate_broken)
	check("中へ入れるようになると、ふだんの動きに戻す", kinds(sim, 0).has("release"))
	check("攻め側が勝つ（%d 刻み）" % sim.tick, sim.winner == 0)
	check("守り側は待つ", kinds(sim, 2).is_empty() or kinds(sim, 2)[0] == "wait")
	var walls_broken := 0
	for st in sim.structures.list:
		if st.ob.id == "wall_stone" and st.state == "broken": walls_broken += 1
	check("門があれば城壁は壊さない（壊れた壁 %d）" % walls_broken, walls_broken == 0)
	# 2. 門の無い城
	sim = run(make_map(true, false))
	walls_broken = 0
	for st in sim.structures.list:
		if st.state == "broken": walls_broken += 1
	check("門が無ければ城壁を選ぶ", kinds(sim, 0).size() > 0 and kinds(sim, 0)[0] == "break_wall")
	check("城壁が壊れて攻め込める（壊れた壁 %d・%d 刻み）" % [walls_broken, sim.tick], walls_broken >= 1 and sim.winner == 0)
	# 3. 守り側は自分の城を壊さない（攻め側を手で動かす＝CPU でない）
	sim = run(make_map(true, true), {}, false, 900)
	var own_broken := false
	for st in sim.structures.list:
		if st.state == "broken": own_broken = true
	check("守り側は待つだけで、自分の城を壊さない", kinds(sim, 2) == ["wait"] and not own_broken)
	check("CPU でない側には口を出さない", kinds(sim, 0).is_empty() and kinds(sim, 1).is_empty())
	# 4. 野戦
	sim = run(make_map(false, false), {}, true, 1500)
	check("野戦では作戦は口を出さない（記録 %d）" % sim.siege.log.size(), sim.siege.log.is_empty())
	# 5. 重みを変える：城壁の点数を門より高く
	var cfg: Dictionary = SiegeAI.load_config().duplicate(true)
	cfg.options.break_wall.score = 300
	sim = run(make_map(true, true), cfg, true, 600)
	check("壁の点数を上げると壁を選ぶ", kinds(sim, 0).size() > 0 and kinds(sim, 0)[0] == "break_wall")
	# 作戦を切ると何もしない
	cfg.enabled = false
	sim = run(make_map(true, true), cfg, true, 300)
	check("作戦を切ると記録なし", sim.siege.log.is_empty())
	# 6. 味方だけ通れる門：守り側（持ち主）は門を通って外へ出られ、攻め側は入れない
	#   （門を壊さずに確かめるため、体力の無い門にする）
	var sturdy: Dictionary = data["objects"].duplicate()
	var g: Dictionary = sturdy["gate_wood"].duplicate(true)
	g.erase("hp")
	g.erase("siege_target")
	sturdy["gate_wood"] = g
	sim = run(make_map(true, true), {}, false, 1, sturdy, false)
	sim.order_move(0, Vector2(25.5, 14.5))
	for k in 600: sim.step()
	var att_x: float = sim.pos[sim.squad_leader[0]].x
	check("味方だけ通れる門：攻め側は入れない（x=%.1f）" % att_x, att_x < 20.0)
	sim = run(make_map(true, true), {}, false, 1, sturdy, false)
	sim.order_move(2, Vector2(10.5, 20.5))
	var def_x := 99.0
	var leader2: int = sim.squad_leader[2]
	for k in 400:
		sim.step()
		def_x = minf(def_x, sim.pos[leader2].x)
	check("味方だけ通れる門：守り側は外へ出られる（x=%.1f）" % def_x, def_x < 19.0)
	# 7. 閉じる門：守り側も出られない
	var objs: Dictionary = data["objects"].duplicate()
	var closed: Dictionary = objs["gate_wood"].duplicate(true)
	closed["gate"] = "closed"
	objs["gate_wood"] = closed
	sim = run(make_map(true, true), {}, false, 1, objs, false)
	sim.order_move(2, Vector2(10.5, 20.5))
	leader2 = sim.squad_leader[2]
	def_x = 99.0
	for k in 400:
		sim.step()
		def_x = minf(def_x, sim.pos[leader2].x)
	check("閉じる門：守り側も出られない（x=%.1f）" % def_x, def_x > 20.0)
	print("攻城の作戦：成功 %d、失敗 %d" % [ok, ng])
	quit(1 if ng > 0 else 0)
