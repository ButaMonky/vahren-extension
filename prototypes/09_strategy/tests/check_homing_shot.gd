# 追尾弾の移動、命中、消失を戦闘の刻みで確かめる。
extends SceneTree

enum Trial { TRACK, REACH_LIMIT, TARGET_DOWN, MAP_SWITCH, SHOOTER_DOWN }

var passed := 0
var failed := 0


func _initialize() -> void:
	if not ClassDB.class_has_method("BattleNative", "get_homing_shots"):
		_check(false, "追尾弾の状態を読める")
		_finish()
		return
	for trial: int in Trial.values():
		_trial(trial)
	_finish()


# 試行ごとに戦闘を作り、前の試行で登録した災害を持ち越さない。
func _trial(trial: int) -> void:
	var battle: Object = ClassDB.instantiate("BattleNative")
	var heights := PackedInt32Array()
	var walk := PackedByteArray()
	var costs := PackedInt32Array()
	heights.resize(144)
	walk.resize(144)
	costs.resize(144)
	walk.fill(1)
	costs.fill(10)
	battle.set_map(12, 12, heights, walk, costs, heights)
	var shooter: int = battle.add_unit_type({"hp": 100, "atk": 20, "range": 5,
		"radius": 0.25, "cooldown": 10, "ranged": true,
		"homing_shot": {"speed": 4.0, "distance": 1.0 if trial == Trial.REACH_LIMIT else 8.0}})
	var defender: int = battle.add_unit_type({"hp": 100, "atk": 0, "radius": 0.25,
		"range": 0, "ranged": true})
	battle.set_rules({"tick_rate": 30, "damage_random": 0.0})
	battle.begin(175)
	battle.add_squad(0, shooter, Vector2(3.5, 5.5), Vector2.RIGHT)
	battle.add_squad(1, defender, Vector2(6.5, 5.5), Vector2.LEFT)
	battle.add_squad(1, defender, Vector2(10.5, 10.5), Vector2.LEFT)
	battle.add_squad(0, defender, Vector2(1.5, 10.5), Vector2.RIGHT)
	battle.finish_setup()
	battle.set_auto_team(0, false)
	battle.set_auto_team(1, false)
	var launch := 0
	for i in range(1, 310):
		battle.step()
		if not battle.get_homing_shots().is_empty():
			launch = i
			break
	_check(launch > 0 and is_equal_approx(battle.get_hp()[1], 100.0), "発射した時点では命中しない")
	if launch == 0:
		return
	if trial == Trial.MAP_SWITCH:
		var units_in_new_map: PackedVector2Array = battle.get_positions()
		battle.switch_map(12, 12, heights, walk, costs, heights, units_in_new_map)
		_check(battle.get_homing_shots().is_empty(), "地図を切り替えると飛んでいた弾は消える")
		battle.step()
		_check(is_equal_approx(battle.get_hp()[1], 100.0), "前の地図の弾の命中を持ち越さない")
		return
	match trial:
		Trial.TRACK:
			battle.add_hazard({"shape": "circle", "center": Vector2(6.5, 5.5), "radius": 0.4,
				"t0": launch + 1, "t1": launch + 2, "push": Vector2(0, 30)})
		Trial.TARGET_DOWN, Trial.SHOOTER_DOWN:
			battle.add_hazard({"shape": "circle", "radius": 0.4,
				"center": Vector2(6.5, 5.5) if trial == Trial.TARGET_DOWN else Vector2(3.5, 5.5),
				"t0": launch + 1, "t1": launch + 2, "dps": 6000.0})
	battle.step()
	if trial == Trial.TRACK:
		var positions: PackedVector2Array = battle.get_homing_shots()
		_check(positions.size() == 1 and positions[0].y > 5.5
			and battle.get_positions()[1].y > 6.0, "弾が移動後の相手に向きを変える")
		_check(is_equal_approx(battle.get_hp()[1], 100.0), "接触まで無傷")
	for i in 45:
		battle.step()
	var expected := 80.0
	if trial == Trial.REACH_LIMIT:
		expected = 100.0
	elif trial == Trial.TARGET_DOWN:
		expected = 0.0
	_check(is_equal_approx(maxf(0, battle.get_hp()[1]), expected), "到達・飛距離・対象消失による体力")
	_check(battle.get_homing_shots().is_empty() and is_equal_approx(battle.get_hp()[2], 100.0),
		"命中または消失で弾が消え、別の相手に当たらない")
	if trial == Trial.SHOOTER_DOWN:
		_check(battle.get_hp()[0] <= 0.0 and is_equal_approx(battle.get_hp()[1], 80.0),
			"発射済みの弾は発射した人材が倒れても命中する")


func _check(ok: bool, title: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		print("NG: " + title)


func _finish() -> void:
	print("追尾弾の計算　成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed != 0))
