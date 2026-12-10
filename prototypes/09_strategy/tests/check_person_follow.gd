# 指名した相手の移動、保存、解除を戦闘の一続きで確かめる。
extends SceneTree
const Sim := preload("res://scripts/battle_sim.gd")
const Map := preload("res://scripts/battle_map.gd")
const Loader := preload("res://scripts/data_loader.gd")
const FOLLOW := {"type": "person_follow", "at": 0.2, "person": "escort", "target": "guide"}
var data := Loader.load_all()
var passed := 0
var failed := 0


# オートロードを待ってから試験を開始する。
func _initialize() -> void:
	_run.call_deferred()


# 追従の途中で相手を動かし、別の移動と解除も確かめる。
func _run() -> void:
	var sim := _fixture([FOLLOW])
	var resumed := _fixture([FOLLOW])
	_check(sim.prepare_checkpoint() and resumed.prepare_checkpoint(), "途中保存を準備")
	_advance(sim, 15)
	_check(sim.squad_order[0] == 1 and sim.squad_goal[0].x > 9, "指名した本人のほうへ移動を始める")
	var snapshot := sim.capture_checkpoint()
	_check(resumed.restore_checkpoint(snapshot), "追従中に保存して再開")
	for battle in [sim, resumed]:
		battle.order_move(1, Vector2(19.5, 18.5))
		_advance(battle, 150)
	_check(sim.squad_goal[0].y > 10 and sim.pos[0].y > 8 and sim.checksum() == resumed.checksum(),
		"相手が向きを変えれば道順を更新し、再開からの計算も一致")
	sim.order_move(0, Vector2(8.5, 4.5))
	_advance(sim, 175)
	_check(sim.squad_goal[0].is_equal_approx(Vector2(8.5, 4.5)), "指揮官が与えた新しい移動が追従を置き換える")

	var released := _fixture([FOLLOW, {"type": "person_release", "person": "escort", "at": 1.0}])
	_advance(released, 40)
	_check(released.squad_order[0] == 0, "指定時刻に追従を解除する")
	var lost := _fixture([FOLLOW, {"type": "person_withdraw", "person": "guide", "at": 1.0}])
	_advance(lost, 40)
	_check(lost.squad_order[0] == 0 and lost.battle_person_state("guide") == "withdrawn",
		"撤退した相手を追い続けない")
	var dead := _fixture([FOLLOW])
	var guide := dead.squad_members[1][0]
	dead.native.add_hazard({"shape": "circle", "center": dead.pos[guide], "radius": 0.1,
		"t0": 25, "t1": 26, "dps": 300000.0})
	_advance(dead, 35)
	_check(dead.squad_alive[1] == 1 and dead.battle_person_state("guide") == "defeated" and dead.squad_order[0] == 0,
		"本人が倒れたら生存している後任隊長への追従に変わらない")
	var siege := _fixture([FOLLOW])
	_advance(siege, 10)
	siege.set_auto(0, true)
	siege.siege.plans[0] = {"kind": "wait", "target": -1}
	siege.siege.think()
	siege.order_move(1, Vector2(19.5, 18.5))
	_advance(siege, 150)
	_check(siege.squad_goal[0].y > 10 and not siege.siege.plans.has(0),
		"以前の攻城作戦があっても作者の追従を取り消さない")
	var diversion := _fixture([FOLLOW], Vector2(1.5, 6.5))
	_advance(diversion, 65)
	_check(diversion.pos[0].x > 8, "近接護衛が反対側の敵を追って相手から離れない")
	var enemy := _fixture([FOLLOW.merged({"target": "enemy"}, true)])
	_advance(enemy, 8)
	_check(enemy.squad_goal[0].x > 35, "敵側の人材も本人を指定して追える")
	print("部隊追従 成功 %d、失敗 %d" % [passed, failed])
	quit(1 if failed else 0)


# 追従元、追従先と、戦闘継続に必要な相手陣営を置く。
func _fixture(tracks: Array, enemy := Vector2(40.5, 27.5)) -> Sim:
	var map := Map.new()
	map.setup(Map.blank_dict(42, 30), data.terrains, data.rules, data.objects)
	var stage := {"_owners": ["escort", "guide", "enemy"], "squads": [
		{"team": 0, "leader": "soldier", "troops": [], "x": 5.5, "y": 6.5, "hold": true, "facing": [1, 0]},
		{"team": 0, "leader": "soldier", "troops": [{"type": "soldier", "count": 1}],
			"x": 13.5, "y": 6.5, "hold": true, "facing": [1, 0]},
		{"team": 1, "leader": "soldier", "troops": [], "x": enemy.x, "y": enemy.y, "hold": true, "facing": [-1, 0]},
	]}
	var sim := Sim.new()
	sim.setup(map, stage, data.units, data.rules, 331, [{"name": "護衛", "tracks": tracks}], data.effects, data.move_types)
	sim.set_auto(0, false)
	sim.set_auto(1, false)
	return sim


# 戦闘結果が出るまで、指定時刻まで進める。
func _advance(sim: Sim, until: int) -> void:
	while sim.tick < until and sim.winner == -1:
		sim.step()


# 試験の成功と失敗を集計する。
func _check(ok: bool, label: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
	print(("OK " if ok else "NG ") + label)
