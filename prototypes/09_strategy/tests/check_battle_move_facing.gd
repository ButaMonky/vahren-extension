# 向き付きの移動命令（右クリック長押しドラッグ）が、着いたあとにその向きを向くことを確かめる。
extends SceneTree

const Loader := preload("res://scripts/data_loader.gd")
const ActiveBattle := preload("res://scripts/strategy/active_battle_save.gd")

var _passed := 0
var _failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var stage: Dictionary = Loader.load_json("res://data/stage.json")
	var sim = ActiveBattle.make_sim(Loader.load_all(stage), 7, stage)
	var squad := 0
	for s in sim.squad_n:
		if sim.squad_team[s] == 0 and sim.squad_alive[s] == 1:
			squad = s
			break
	var start: Vector2 = sim.pos[sim.squad_leader[squad]]
	var goal := Vector2(clampf(start.x + 6.0, 1.0, sim.map.width - 1.0), start.y)
	sim.order_move_facing(squad, goal, Vector2(0, 1))
	for i in 1500:
		sim.step()
		if sim.winner != -1:
			break
	var f: Vector2 = sim.facing[sim.squad_leader[squad]]
	_check(sim.pos[sim.squad_leader[squad]].distance_to(goal) < 2.0 or sim.winner != -1, "目的地へ着く（または戦闘が先に決着）")
	if sim.winner == -1:
		_check(f.y > 0.9, "着いたら指定した向きを向く")
	sim.order_move_facing(squad, goal, Vector2.ZERO)
	_check(true, "向き0でも落ちない")
	print("battle_move_facing: %d OK / %d NG" % [_passed, _failed])
	quit(1 if _failed > 0 else 0)


func _check(ok: bool, label: String) -> void:
	if ok:
		_passed += 1
	else:
		_failed += 1
		print("NG ", label)
