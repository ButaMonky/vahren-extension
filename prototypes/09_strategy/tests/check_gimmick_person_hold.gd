# 配置済みの部隊の待機・解除を、保存の前後で確かめる。
extends "res://tests/check_gimmick_person_march.gd"


func _run() -> void:
	data = Loader.load_all()
	var off := {"type": "person_hold", "at": 1.0, "person": PERSON, "hold": false}
	var on := {"type": "person_hold", "at": 4.0, "person": PERSON, "hold": true}
	var tracks := [off, on]
	var marks := Schema.marks(off)
	_check(marks.size() == 1 and marks[0][2] == 1.0, "待機解除をタイムラインの◆に置ける")
	var sim := _fixture(tracks, true)
	var restored := _fixture(tracks, true)
	_check(sim.prepare_checkpoint() and restored.prepare_checkpoint(), "同じ出撃で保存を準備する")
	var start: Vector2 = sim.pos[0]
	_advance(sim, 29)
	_check(sim.pos[0].is_equal_approx(start) and sim.squad_order[0] == 0, "配置済みの伏兵は合図の前に動かない")
	_check(restored.restore_checkpoint(sim.capture_checkpoint()), "解除前の保存を開く")
	_advance(sim, 95)
	_advance(restored, 95)
	_check(sim.pos[0].distance_to(start) > 1.0 and restored.pos[0].is_equal_approx(sim.pos[0]),
		"解除すると自分から敵へ向かい、再開でも位置が一致する")
	_advance(sim, 121)
	var stopped: Vector2 = sim.pos[0]
	_check(sim.squad_order[0] == 0, "再び待機を指示すると、既存の移動や攻撃命令を止める")
	sim.siege.plans[0] = {"kind": "wait", "target": -1}
	sim.siege.think()
	_check(not sim.siege.plans.has(0) and sim.squad_order[0] == 0, "攻城AIも待機した部隊に新しい作戦を出さない")
	_check(restored.restore_checkpoint(sim.capture_checkpoint()) and restored.scripted_squad_holds.has(0),
		"待機を設定した後の保存を開く")
	_advance(sim, 200)
	_advance(restored, 200)
	_check(sim.pos[0].is_equal_approx(stopped) and restored.pos[0].is_equal_approx(stopped),
		"保存後も待機を保ち、自動の移動命令を出さない")
	var goal: Vector2 = stopped + Vector2(0, 5)
	sim.order_move(0, goal)
	_advance(sim, 220)
	_check(sim.pos[0].distance_to(goal) < stopped.distance_to(goal), "待機中にもプレイヤーの直接命令で動ける")
	var invalid := _fixture([{"type": "person_hold", "at": 0.2, "person": PERSON, "hold": "false"},
		{"type": "person_hold", "at": 0.2, "person": "absent", "hold": false}], true)
	_advance(invalid, 75)
	_check(invalid.pos[0].is_equal_approx(start), "不正な真偽値や欠場した人材では別の部隊を動かさない")
	print("部隊の待機と解除 成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed > 0))
