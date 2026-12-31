# 同じ行動の中で使った候補が、次の行動に残らないことを確かめる。
extends "res://tests/check_classic_multi_skill.gd"

func _initialize() -> void:
	data = Loader.load_all()
	var far := shot("近距離不可", {"range_min": 5000})
	var extra := [more(mending(), "scan_heal"), more(shot("近距離可"), "scan_hit")]
	var sim := _make(far, extra, true)
	var ally: int = sim.squad_leader[sim.stage_squad_ids[2]]
	var initial := _run(sim, 150)
	_check(initial[0] > 0 and initial[1] == 0, "全快なら射程内の攻撃へ進む")
	for cycle in 2:
		sim.native.adjust_unit_hp(ally, -20.0)
		var after := _run(sim, 240)
		_check(after[1] > 0, "新たな負傷時は味方を探し直す")
		_check(after[0] > 0, "回復が終われば再度攻撃できる")
	print("check_attack_scan: %d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)
