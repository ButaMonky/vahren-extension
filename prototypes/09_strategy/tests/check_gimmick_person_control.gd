# 台本で操作を預かっても、部隊の自律と台本命令は継続する。
extends "res://tests/check_person_follow.gd"

const LOCK := {"type": "person_control", "at": 0.2, "person": "escort", "allow": false}
const UNLOCK := {"type": "person_control", "at": 2.0, "person": "escort", "allow": true}
const GOAL := Vector2(6.5, 16.5)


func _run() -> void:
	var sim := _fixture([LOCK, FOLLOW.merged({"at": 0.4}), UNLOCK])
	var resumed := _fixture([LOCK, FOLLOW.merged({"at": 0.4}), UNLOCK])
	_check(sim.prepare_checkpoint() and resumed.prepare_checkpoint(), "同じ出撃で途中保存を準備")
	sim.order_move(0, GOAL)
	_check(sim.squad_goal[0].is_equal_approx(GOAL), "操作を預ける前は直接移動できる")
	_advance(sim, 8)
	var orders: int = sim.order_log.size()
	var goal_before: Vector2 = sim.squad_goal[0]
	var order_before: int = sim.squad_order[0]
	sim.order_move(0, Vector2(23.5, 12.5))
	sim.order_attack(0, 2)
	_check(sim.order_log.size() == orders and sim.squad_goal[0] == goal_before and sim.squad_order[0] == order_before,
		"操作を預けると、新しい移動・攻撃を拒み、出してあった命令は維持する")
	sim.order_move(1, GOAL)
	_check(sim.squad_goal[1].is_equal_approx(GOAL), "同じ陣営の別部隊は引き続き操作できる")
	_advance(sim, 16)
	_check(sim.native.get_following_squads().has(0), "操作を預けていても台本の追従を開始する")
	_check(resumed.restore_checkpoint(sim.capture_checkpoint()), "操作を預けている途中から再開")
	orders = resumed.order_log.size()
	resumed.order_attack(0, 2)
	_check(resumed.order_log.size() == orders and resumed.native.get_following_squads().has(0),
		"再開後も新しい直接命令は届かず、台本の追従は続く")
	_advance(resumed, 61)
	resumed.order_move(0, GOAL)
	_check(resumed.order_log.size() == orders + 1 and resumed.squad_goal[0].is_equal_approx(GOAL),
		"操作が戻ると、同じ部隊に直接命令を出せる")
	var promoted := _fixture([LOCK.merged({"person": "guide"}, true),
		UNLOCK.merged({"person": "guide"}, true)])
	_advance(promoted, 9)
	var original: int = promoted.squad_members[1][0]
	promoted.native.add_hazard({"shape": "circle", "center": promoted.pos[original], "radius": 0.1,
		"t0": 17, "t1": 18, "dps": 300000.0})
	_advance(promoted, 29)
	_check(promoted.battle_person_state("guide") == "defeated" and promoted.squad_alive[1] == 1
		and promoted.player_locked_squads.has(1), "元の隊長が倒れても生き残った部隊は制限を維持する")
	_advance(promoted, 61)
	promoted.order_move(1, GOAL)
	_check(promoted.order_log.size() == 1 and not promoted.player_locked_squads.has(1),
		"後任の隊長へ操作権が戻る")
	var automatic := _fixture([LOCK])
	automatic.native.set_squad_hold(0, false)
	automatic.set_auto(0, true)
	var origin: Vector2 = automatic.pos[0]
	_advance(automatic, 80)
	_check(automatic.player_locked_squads.has(0) and automatic.pos[0].distance_to(origin) > 1.0,
		"自動操作がオンなら、直接操作を預けていても自分から前進する")
	var simultaneous := _fixture([LOCK, UNLOCK.merged({"at": LOCK.at}, true)])
	_advance(simultaneous, 8)
	simultaneous.order_move(0, GOAL)
	_check(simultaneous.order_log.size() == 1, "同じ時刻の返却を台本の記述順で適用する")
	print("部隊の操作を預かる試験 成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed > 0))
