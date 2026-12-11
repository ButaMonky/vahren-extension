extends SceneTree

const SIZE := Vector2i(16, 12)
const START := Vector2(2.5, 5.5)
const AIM := Vector2(4.5, 5.5)

var passed := 0
var failed := 0


func _initialize() -> void:
	if ClassDB.class_has_method("BattleNative", "get_piercing_shots"):
		_check_sweep()
		_check_limit_and_range()
		_check_once()
		_check_lifecycle()
		_check(trace(-1, 120.0, 12.0, true, 0.1) == trace(-1, 120.0, 12.0, true, 0.1),
			"同じ種で命中順・威力・体力が一致する")
	else:
		_check(false, "飛んでいる貫通弾を戦闘から読める")
	print("貫通弾：成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed != 0))


func _check_sweep() -> void:
	var result := trace(-1, 120.0, 12.0, true)
	_check(result.launched == PackedFloat32Array([START.x, START.y, 1.0, 0.0]),
		"発射した刻みに位置と右への向きを確定する")
	_check(result.ids == [3, 4, 2] and result.ticks == [1, 1, 1],
		"一刻みで通過した敵を接触順に、縁が同時なら番号順に叩く")
	_check(result.hp == PackedFloat32Array([100, 0, 80, 80, 80, 100, 100]),
		"移動を妨げるマスを越え、敵の破壊可能な建物に当たり、味方・倒れた敵は素通りする")
	_check(result.impact_only and result.active.is_empty(),
		"通常の弾道を重ねて描かず、省略時は三体で消える")


func _check_limit_and_range() -> void:
	var capped := trace(2, 120.0, 12.0, true)
	_check(capped.ids == [3, 4] and capped.active.is_empty(), "二体の指定で、後ろの敵には当たらない")
	var end := trace(32, 120.0, 2.75, true)
	_check(end.ids == [3, 4] and end.active.is_empty(), "飛距離の終点に接する敵には命中し、先には届かない")
	var short := trace(32, 120.0, 2.74, true)
	_check(short.ids.is_empty() and short.active.is_empty(), "終点の直後に触れる敵には命中しない")


func _check_once() -> void:
	var slow := trace(32, 30.0, 12.0)
	_check(slow.ids.count(1) == 1 and slow.hp[1] == 80.0, "複数の刻みで同じ敵と重なっても一体に一回だけ当たる")
	var fast := trace(32, 120.0, 12.0)
	# 敵側の建物は、狙わない設定（auto_target なし）でも攻撃技はすべて当たる（#1314）。6番がその建物。
	_check(fast.ids == [1, 3, 4, 2, 6], "上限を広く取ると手前の敵から奥の敵・敵の建物へ続けて当たる")


func _check_lifecycle() -> void:
	var battle := _setup(32, 120.0, 12.0)
	var started := _launch(battle)
	_disturb(battle, started + 1, START)
	_disturb(battle, started + 1, AIM)
	battle.step()
	var ids := _hit_ids(battle.get_events())
	_check(started > 0 and battle.get_hp()[0] == 0.0 and battle.get_hp()[1] == 0.0
		and ids == [3, 4, 2], "発射者と狙った敵が倒れても、飛んでいた弾はその向きで進む")
	battle = _setup(32, 30.0, 12.0)
	started = _launch(battle)
	var ground := _ground()
	battle.switch_map(SIZE.x, SIZE.y, ground.heights, ground.walk, ground.cost, ground.heights, battle.get_positions())
	battle.step()
	_check(started > 0 and battle.get_piercing_shots().is_empty(), "地図切り替えで飛んでいた弾を持ち越さない")
	battle = _setup(32, 30.0, 12.0)
	started = _launch(battle)
	battle.begin(5507)
	_check(started > 0 and battle.get_piercing_shots().is_empty(), "新しい戦闘に飛んでいた弾を持ち越さない")


func trace(cap: int, speed: float, distance: float, remove_aim := false, randomness := 0.0) -> Dictionary:
	var battle := _setup(cap, speed, distance, randomness)
	var started := _launch(battle)
	var launched: PackedFloat32Array = battle.get_piercing_shots()
	if remove_aim:
		_disturb(battle, started + 1, AIM)
	var ids: Array[int] = []
	var ticks: Array[int] = []
	var damage: Array[float] = []
	var impact_only := true
	for i in range(1, 20):
		battle.step()
		var events: PackedFloat32Array = battle.get_events()
		for k in range(0, events.size(), 5):
			if int(events[k]) == 0 and int(events[k + 1]) == 0:
				ids.append(int(events[k + 2]))
				ticks.append(i)
				damage.append(events[k + 4])
				impact_only = impact_only and ((int(events[k + 3]) & 4) != 0)
	return {"ids": ids, "ticks": ticks, "damage": damage, "launched": launched,
		"hp": battle.get_hp(), "active": battle.get_piercing_shots(), "impact_only": impact_only}


func _setup(cap: int, speed: float, distance: float, randomness := 0.0) -> Object:
	var battle: Object = ClassDB.instantiate("BattleNative")
	var ground := _ground()
	battle.set_map(SIZE.x, SIZE.y, ground.heights, ground.walk, ground.cost, ground.heights)
	battle.set_rules({"tick_rate": 30, "damage_random": randomness})
	var shot := {"speed": speed, "distance": distance}
	if cap > 0:
		shot["max_hits"] = cap
	var caster: int = battle.add_unit_type({"hp": 100, "atk": 20, "range": 4, "radius": 0.2,
		"cooldown": 10, "ranged": true, "piercing_shot": shot})
	var small: int = battle.add_unit_type({"hp": 100, "range": 0, "radius": 0.2, "ranged": true})
	var tangent: int = battle.add_unit_type({"hp": 100, "range": 0, "radius": 0.5, "ranged": true})
	battle.begin(5507)
	battle.add_squad(0, caster, START, Vector2.RIGHT)
	battle.add_squad(1, small, AIM, Vector2.LEFT)
	battle.add_squad(1, small, Vector2(6.25, 5.5), Vector2.LEFT)
	battle.add_squad(1, tangent, Vector2(5.25, 5.0), Vector2.LEFT)
	battle.add_squad(1, tangent, Vector2(5.25, 6.0), Vector2.LEFT)
	battle.add_squad(0, small, Vector2(4.0, 5.5), Vector2.LEFT)
	battle.add_squad(1, small, Vector2(7.25, 5.5), Vector2.LEFT)
	battle.finish_setup()
	battle.set_unit_flags(2, true, true)
	battle.set_unit_flags(6, true, false)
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
	walk[5 * SIZE.x + 3] = 0
	return {"heights": heights, "walk": walk, "cost": cost}


func _launch(battle: Object) -> int:
	for i in range(1, 310):
		battle.step()
		if not battle.get_piercing_shots().is_empty():
			return i
	return 0


func _disturb(battle: Object, at: int, position: Vector2) -> void:
	battle.add_hazard({"shape": "circle", "center": position, "radius": 0.1,
		"t0": at, "t1": at + 1, "dps": 6000.0})


func _hit_ids(events: PackedFloat32Array) -> Array[int]:
	var ids: Array[int] = []
	for k in range(0, events.size(), 5):
		if int(events[k]) == 0 and int(events[k + 1]) == 0:
			ids.append(int(events[k + 2]))
	return ids


func _check(ok: bool, message: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
	print(("OK " if ok else "NG ") + message)
