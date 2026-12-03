# 連続範囲技の発動時刻・当たる相手・中断を戦闘の計算で確かめる。
extends SceneTree

const RATE := 30
const SIZE := Vector2i(16, 14)
const CASTER := Vector2(3.5, 5.5)
const CENTER := Vector2(7.5, 5.5)
const ARRIVAL := Vector2(9.5, 5.5)
const EDGE := Vector2(7.5, 6.75)
const DUE := [12, 20, 27, 35]

var passed := 0
var failed := 0


func _initialize() -> void:
	if ClassDB.class_has_method("BattleNative", "set_area_burst_repeat"):
		_check_repeat()
		_check_legacy()
		_check_recast_lock()
		_check_cancel(false)
		_check_cancel(true)
		_check(trace(true, 0.1) == trace(true, 0.1), "同じ種なら命中順・威力・時刻は同じ")
	else:
		_check(false, "戦闘に範囲技の連続発動を設定できる")
	print("連続範囲技：成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed != 0))


func _check_repeat() -> void:
	var result := trace(true)
	_check(result.configured, "範囲技だけに連続発動を設定でき、不正な設定を受け付けない")
	_check(result.fixed, "最初に決めた円を最後の発動まで保持する")
	_check(result.impacts.keys() == DUE, "0.40 秒から 0.25 秒間隔の四回が正しい刻みで発動する")
	_check(result.hits.get(12) == PackedInt32Array([1, 4])
		and result.hits.get(20) == PackedInt32Array([3, 4])
		and result.hits.get(27) == PackedInt32Array([3])
		and result.hits.get(35) == PackedInt32Array([3]) and result.hits.size() == 4,
		"毎回、その時点で触れている敵だけに番号順で一度ずつ命中する")
	var impact := PackedFloat32Array([CENTER.x, CENTER.y, 1.0, 20.0])
	_check(result.impacts.values() == [impact, impact, impact, impact],
		"景観物にも四回、同じ中心・半径・威力を渡す")
	var hp: PackedFloat32Array = result.hp
	_check(hp[1] == 80.0 and hp[2] == 100.0 and hp[3] == 40.0 and hp[4] == 0.0 and hp[5] == 100.0,
		"範囲を出た敵、味方、その場にいない敵や倒れた敵には追加で命中しない")
	_check(result.closed, "最後の発動で円が消え、次の刻みに命中や景観物への判定を残さない")


func _check_legacy() -> void:
	var result := trace(false)
	_check(result.impacts.keys() == [12] and result.hits.get(12) == PackedInt32Array([1, 4])
		and result.hits.size() == 1 and result.closed, "設定しない従来の範囲技は一回だけ発動する")


func _check_recast_lock() -> void:
	var fixture := _battle(true, 0.0, 0.1)
	var battle: Object = fixture.battle
	var cast := _wait_for_cast(battle)
	var held := cast > 0
	for elapsed in range(1, DUE[-1]):
		battle.step()
		var pending: PackedFloat32Array = battle.get_area_bursts()
		held = held and pending.size() == 5 and is_equal_approx(pending[4], float(elapsed) / RATE)
	battle.step()
	held = held and battle.get_area_bursts().is_empty()
	battle.step()
	var again: PackedFloat32Array = battle.get_area_bursts()
	_check(held and again.size() == 5 and is_zero_approx(again[4]),
		"攻撃間隔が短くても連続発動中は再発動せず、終わってから次の技を始める")


func _check_cancel(change_map: bool) -> void:
	var fixture := _battle(true, 0.0)
	var battle: Object = fixture.battle
	var first := _wait_for_cast(battle)
	for i in DUE[0]:
		battle.step()
	var clean: bool = first > 0 and not battle.get_area_impacts().is_empty()
	if change_map:
		var map := _flat_map()
		battle.switch_map(SIZE.x, SIZE.y, map.heights, map.walk, map.costs, map.heights, battle.get_positions())
	else:
		_disturb(battle, first + DUE[0] + 1, CASTER, Vector2.ZERO, 6000.0)
	for i in DUE[-1]:
		battle.step()
		clean = clean and battle.get_area_bursts().is_empty() and battle.get_area_impacts().is_empty()
	_check(clean, "地図が変わると残りの発動を取り消す" if change_map else "術者が倒れると残りの発動を取り消す")


func trace(repeat: bool, randomness := 0.0) -> Dictionary:
	var fixture := _battle(repeat, randomness)
	var battle: Object = fixture.battle
	var cast := _wait_for_cast(battle)
	var hits := {}
	var damage := {}
	var impacts := {}
	var fixed := cast > 0
	var closed := true
	var last: int = DUE[-1] if repeat else DUE[0]
	if repeat:
		_disturb(battle, cast + 13, CENTER, Vector2(0, -60), 0.0)
		_disturb(battle, cast + 13, ARRIVAL, Vector2(-30, 0), 0.0)
		_disturb(battle, cast + 21, EDGE, Vector2.ZERO, 6000.0)
	for elapsed in range(1, last + 4):
		battle.step()
		var pending: PackedFloat32Array = battle.get_area_bursts()
		var impact: PackedFloat32Array = battle.get_area_impacts()
		if elapsed < last:
			fixed = fixed and pending.size() == 5 and Vector2(pending[1], pending[2]).is_equal_approx(CENTER) \
				and is_equal_approx(pending[3], 1.0) and is_equal_approx(pending[4], float(elapsed) / RATE)
		else:
			closed = closed and pending.is_empty()
		if not impact.is_empty():
			impacts[elapsed] = impact
		var events: PackedFloat32Array = battle.get_events()
		for i in range(0, events.size(), 5):
			if int(events[i]) == 0 and int(events[i + 1]) == 0:
				if not hits.has(elapsed):
					hits[elapsed] = PackedInt32Array()
					damage[elapsed] = PackedFloat32Array()
				hits[elapsed].append(int(events[i + 2]))
				damage[elapsed].append(events[i + 4])
	return {"configured": fixture.configured, "fixed": fixed, "closed": closed,
		"hits": hits, "damage": damage, "impacts": impacts, "hp": battle.get_hp()}


func _battle(repeat: bool, randomness: float, cooldown := 10.0) -> Dictionary:
	var battle: Object = ClassDB.instantiate("BattleNative")
	var map := _flat_map()
	battle.set_map(SIZE.x, SIZE.y, map.heights, map.walk, map.costs, map.heights)
	battle.set_rules({"tick_rate": RATE, "damage_random": randomness})
	var caster: int = battle.add_unit_type({"hp": 100, "atk": 20, "range": 4, "radius": 0.25,
		"cooldown": cooldown, "ranged": true, "area_burst": {"radius": 1.0, "windup": 0.4}})
	var idle: int = battle.add_unit_type({"hp": 100, "range": 0, "radius": 0.25, "ranged": true})
	var configured := true
	if repeat:
		configured = not battle.set_area_burst_repeat(idle, 4, 0.25) \
			and not battle.set_area_burst_repeat(caster, 9, 0.25) \
			and not battle.set_area_burst_repeat(caster, 4, 0.09) \
			and not battle.set_area_burst_repeat(caster, 4, INF) \
			and battle.set_area_burst_repeat(caster, 4, 0.25)
	battle.begin(175)
	battle.add_squad(0, caster, CASTER, Vector2.RIGHT)
	battle.add_squad(1, idle, CENTER, Vector2.LEFT)
	battle.add_squad(0, idle, Vector2(7.5, 4.5), Vector2.LEFT)
	battle.add_squad(1, idle, ARRIVAL, Vector2.LEFT)
	battle.add_squad(1, idle, EDGE, Vector2.LEFT)
	battle.add_squad(1, idle, Vector2(7.5, 7.5), Vector2.LEFT)
	battle.finish_setup()
	battle.set_auto_team(0, false)
	battle.set_auto_team(1, false)
	return {"battle": battle, "configured": configured}


func _flat_map() -> Dictionary:
	var heights := PackedInt32Array()
	var walk := PackedByteArray()
	var costs := PackedInt32Array()
	heights.resize(SIZE.x * SIZE.y)
	walk.resize(heights.size())
	costs.resize(heights.size())
	walk.fill(1)
	costs.fill(10)
	return {"heights": heights, "walk": walk, "costs": costs}


func _wait_for_cast(battle: Object) -> int:
	for elapsed in range(1, 310):
		battle.step()
		if not battle.get_area_bursts().is_empty():
			return elapsed
	return 0


# 災害の一刻みだけを使い、戦闘中に移動や戦闘不能を起こす。
func _disturb(battle: Object, tick: int, at: Vector2, push: Vector2, dps: float) -> void:
	battle.add_hazard({"shape": "circle", "center": at, "radius": 0.2, "t0": tick, "t1": tick + 1,
		"push": push, "dps": dps})


func _check(ok: bool, message: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
	print(("OK " if ok else "NG ") + message)
