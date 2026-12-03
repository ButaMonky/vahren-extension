# 持続ダメージ床の時刻、範囲の出入り、戦闘の切り替えを実際の計算で確かめる。
extends SceneTree

const SIZE := Vector2i(16, 14)
const CASTER := Vector2(3.5, 5.5)
const CENTER := Vector2(7.5, 5.5)
const EDGE := Vector2(7.5, 6.75)
const OUTSIDE := Vector2(9.5, 5.5)

var passed := 0
var failed := 0


func _initialize() -> void:
	if ClassDB.class_has_method("BattleNative", "get_ground_fields"):
		_check_pulses()
		_check_same_length()
		_check_empty_pulse()
		_check_source_loss()
		_check_end_and_switch()
		_check_status()
	else:
		_check(false, "戦場に残っている持続ダメージ床の中心と時刻が読める")
	print("持続ダメージ床：成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed != 0))


func _check_pulses() -> void:
	var battle := _setup({"atk_factor": 0.5})
	var placed := _wait_for_field(battle)
	var field: PackedFloat32Array = battle.get_ground_fields()
	_check(placed > 0 and field.size() == 7 and field[0] == 0.0 and Vector2(field[1], field[2]) == CENTER
		and field[3] == 1.0 and field[4] == 0.0 and is_equal_approx(field[5], 1.1) and field[6] == 0.25,
		"設置した刻みに敵がいた地点、半径、設置時間、周期が読める")
	_check(_hit_ids(battle) == [1, 2] and _hit_amounts(battle) == [10.0, 10.0],
		"設置した刻みから、範囲の縁に触れた飛行兵も含め一体ずつ威力を適用する")
	var pulses := [0]
	var victims := {0: _hit_ids(battle)}
	var scene_impacts: bool = battle.get_area_impacts() == PackedFloat32Array([CENTER.x, CENTER.y, 1.0, 10.0])
	_disturb(battle, CENTER, placed + 1, Vector2(0, -60), 0.0)
	_disturb(battle, OUTSIDE, placed + 1, Vector2(-30, 0), 0.0)
	_disturb(battle, CENTER + Vector2(0, -2), placed + 9, Vector2(0, 60), 0.0)
	_disturb(battle, OUTSIDE + Vector2(-1, 0), placed + 9, Vector2(30, 0), 0.0)
	var fixed_center := true
	for elapsed in range(1, 36):
		battle.step()
		var hits := _hit_ids(battle)
		if not hits.is_empty():
			pulses.append(elapsed)
			victims[elapsed] = hits
			scene_impacts = scene_impacts and battle.get_area_impacts() == PackedFloat32Array([CENTER.x, CENTER.y, 1.0, 10.0])
		else:
			scene_impacts = scene_impacts and battle.get_area_impacts().is_empty()
		field = battle.get_ground_fields()
		if elapsed < 33:
			fixed_center = fixed_center and field.size() == 7 and Vector2(field[1], field[2]) == CENTER \
				and is_equal_approx(field[4], float(elapsed) / 30.0)
		else:
			fixed_center = fixed_center and field.is_empty()
	_check(pulses == [0, 8, 15, 23, 30], "0.25秒ごとの時刻を開始から計算し直し、終了の刻みでは効果を出さない")
	_check(victims.get(8) == [2, 3] and victims.get(15) == [1, 2] and victims.get(23) == [1, 2]
		and battle.get_hp()[4] == 100.0 and battle.get_hp()[5] == 100.0,
		"踏み直した敵や新しく入った敵だけを番号順に叩き、味方や狙えない建物には効かない")
	_check(fixed_center and scene_impacts, "床は動かず、各回に景観物への判定を一度だけ渡して時間で消える")


func _check_same_length() -> void:
	var battle := _setup({"duration": 0.1, "interval": 0.1})
	var placed := _wait_for_field(battle)
	var initial := _hit_ids(battle)
	var later := []
	for i in 5:
		battle.step()
		later.append_array(_hit_ids(battle))
	_check(placed > 0 and initial == [1, 2] and later.is_empty() and battle.get_ground_fields().is_empty(),
		"設置時間と周期が同じなら最初の一回だけで終了する")


func _check_empty_pulse() -> void:
	var battle := _setup()
	var placed := _wait_for_field(battle)
	_disturb(battle, CENTER, placed + 1, Vector2(0, -60), 0.0)
	_disturb(battle, EDGE, placed + 1, Vector2(60, 0), 0.0)
	for i in 8:
		battle.step()
	_check(placed > 0 and _hit_ids(battle).is_empty()
		and battle.get_area_impacts() == PackedFloat32Array([CENTER.x, CENTER.y, 1.0, 20.0]),
		"命中する兵がいない周期でも、景観物には床の効果を一度渡す")


func _check_source_loss() -> void:
	var battle := _setup()
	var placed := _wait_for_field(battle)
	_disturb(battle, CASTER, placed + 1, Vector2.ZERO, 6000.0)
	var pulse := []
	for i in 8:
		battle.step()
		pulse.append_array(_hit_ids(battle))
	_check(placed > 0 and battle.get_hp()[0] == 0 and pulse == [1, 2] and not battle.get_ground_fields().is_empty(),
		"設置者が戦闘不能になっても、残った床は次の周期に命中する")


func _check_end_and_switch() -> void:
	var battle := _setup()
	var placed := _wait_for_field(battle)
	var ground := _ground()
	battle.switch_map(SIZE.x, SIZE.y, ground.heights, ground.walk, ground.cost, ground.heights, battle.get_positions())
	battle.step()
	_check(placed > 0 and battle.get_ground_fields().is_empty() and battle.get_area_impacts().is_empty(),
		"別の地図に床と命中判定を持ち越さない")
	battle = _setup()
	placed = _wait_for_field(battle)
	for enemy: Vector2 in [CENTER, EDGE, OUTSIDE]:
		_disturb(battle, enemy, placed + 1, Vector2.ZERO, 60000.0)
	battle.step()
	_check(placed > 0 and battle.get_winner() == 0 and battle.get_ground_fields().is_empty(),
		"戦闘が終わった刻みに残っていた床が消える")


func _check_status() -> void:
	var battle := _setup({"status": true})
	_wait_for_field(battle)
	var first: PackedInt32Array = battle.get_unit_effects(1)
	for i in 8:
		battle.step()
	var repeated: PackedInt32Array = battle.get_unit_effects(1)
	_check(first.size() == 3 and first[1] == 1 and repeated.size() == 3 and repeated[1] == 2
		and battle.get_unit_effects(4).is_empty(), "実際に命中した敵だけに設定した状態効果を周期ごとに付ける")


func _setup(options := {}) -> Object:
	var battle: Object = ClassDB.instantiate("BattleNative")
	var ground := _ground()
	battle.set_map(SIZE.x, SIZE.y, ground.heights, ground.walk, ground.cost, ground.heights)
	battle.set_rules({"tick_rate": 30, "damage_random": 0.0})
	var field := {"radius": 1.0, "duration": options.get("duration", 1.1), "interval": options.get("interval", 0.25)}
	if options.has("atk_factor"):
		field["atk_factor"] = options.atk_factor
	var caster: int = battle.add_unit_type({"hp": 100, "atk": 20, "range": 4, "radius": 0.25,
		"cooldown": 10, "ranged": true, "ground_field": field})
	var idle: int = battle.add_unit_type({"hp": 1000, "range": 0, "radius": 0.25, "ranged": true})
	var protected: int = battle.add_unit_type({"hp": 100, "range": 0, "radius": 0.25, "ranged": true})
	var flyer: int = battle.add_unit_type({"hp": 1000, "range": 0, "radius": 0.25, "ranged": true, "fly": true})
	if options.get("status", false):
		var status: int = battle.add_effect_def({"stack": "add", "max_stacks": 3, "duration_sec": 5.0})
		battle.set_unit_type_on_hit_effect(caster, status)
	battle.begin(5015)
	battle.add_squad(0, caster, CASTER, Vector2.RIGHT)
	battle.add_squad(1, idle, CENTER, Vector2.LEFT)
	battle.add_squad(1, flyer, EDGE, Vector2.LEFT)
	battle.add_squad(1, idle, OUTSIDE, Vector2.LEFT)
	battle.add_squad(0, protected, Vector2(7.5, 4.5), Vector2.LEFT)
	battle.add_squad(1, protected, Vector2(6.5, 5.5), Vector2.LEFT)
	battle.finish_setup()
	battle.set_unit_flags(5, true, false)
	battle.set_auto_team(0, false)
	battle.set_auto_team(1, false)
	return battle


func _ground() -> Dictionary:
	var heights := PackedInt32Array()
	var walk := PackedByteArray()
	var cost := PackedInt32Array()
	heights.resize(SIZE.x * SIZE.y)
	walk.resize(heights.size())
	cost.resize(heights.size())
	walk.fill(1)
	cost.fill(10)
	return {"heights": heights, "walk": walk, "cost": cost}


func _wait_for_field(battle: Object) -> int:
	for i in range(1, 310):
		battle.step()
		if not battle.get_ground_fields().is_empty():
			return i
	return 0


func _disturb(battle: Object, pos: Vector2, tick: int, push: Vector2, dps: float) -> void:
	battle.add_hazard({"shape": "circle", "center": pos, "radius": 0.1,
		"t0": tick, "t1": tick + 1, "push": push, "dps": dps, "hit_fly": true})


func _hit_ids(battle: Object) -> Array:
	var result := []
	var events: PackedFloat32Array = battle.get_events()
	for i in range(0, events.size(), 5):
		if int(events[i]) == 0 and int(events[i + 1]) == 0 and (int(events[i + 3]) & 4) != 0:
			result.append(int(events[i + 2]))
	return result


func _hit_amounts(battle: Object) -> Array:
	var result := []
	var events: PackedFloat32Array = battle.get_events()
	for i in range(0, events.size(), 5):
		if int(events[i]) == 0 and int(events[i + 1]) == 0:
			result.append(events[i + 4])
	return result


func _check(ok: bool, message: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
	print(("OK " if ok else "NG ") + message)
