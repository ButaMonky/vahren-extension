extends SceneTree

var passed := 0
var failed := 0


func _initialize() -> void:
	if not ClassDB.class_exists("BattleNative"):
		print("NG: BattleNative")
		quit(1)
		return
	for moved in [false, true]:
		_check_strike(moved)
	print("槍突き　成功 %d、失敗 %d" % [passed, failed])
	quit(0 if failed == 0 else 1)


func _check_strike(moved: bool) -> void:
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
	battle.set_rules({"tick_rate": 30, "damage_random": 0.0})
	battle.add_unit_type({"hp": 100, "atk": 20, "range": 2,
		"radius": 0.25, "cooldown": 0, "fixed_strike": {
			"duration": 0.7, "hit_start": 0.28, "hit_end": 0.4, "radius": 0.3}})
	battle.add_unit_type({"hp": 100, "atk": 0, "radius": 0.25, "range": 0, "ranged": true})
	battle.begin(175)
	battle.add_squad(0, 0, Vector2(3.5, 5.5), Vector2.RIGHT)
	battle.add_squad(1, 1, Vector2(5.5, 5.5), Vector2.LEFT)
	battle.finish_setup()
	battle.set_auto_team(0, false)
	battle.set_auto_team(1, false)
	if moved:
		battle.add_hazard({"shape": "circle", "center": Vector2(5.5, 5.5),
			"radius": 0.4, "t0": 2, "t1": 3, "push": Vector2(0, 30)})
	battle.step()
	_check(is_equal_approx(battle.get_hp()[1], 100.0), "no damage at windup")
	if battle.has_method("get_fixed_strikes"):
		var snapshot: PackedFloat32Array = battle.get_fixed_strikes()
		_check(snapshot.size() == 4 and Vector2(snapshot[1], snapshot[2]).is_equal_approx(
			battle.get_positions()[1]), "first frame locks the target")
		battle.step()
		snapshot = battle.get_fixed_strikes()
		_check(snapshot.size() == 4 and is_equal_approx(snapshot[2], 5.5), "locked point stays put")
		if moved:
			var target: Vector2 = battle.get_positions()[1]
			_check(is_equal_approx(target.y, 6.5) and target.distance_to(Vector2(3.5, 5.5)) < 2.5,
				"target moved outside the locked point but still within ordinary melee reach")
	else:
		_check(false, "fixed strike snapshot is available")
	for i in range(7):
		battle.step()
	_check(is_equal_approx(battle.get_hp()[1], 100.0), "no damage just before the active window")
	for i in range(13):
		battle.step()
	var hp: float = battle.get_hp()[1]
	_check(is_equal_approx(hp, 100.0 if moved else 80.0),
		"moving target misses" if moved else "one hit for stationary target")


func _check(ok: bool, label: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		print("NG: " + label)
