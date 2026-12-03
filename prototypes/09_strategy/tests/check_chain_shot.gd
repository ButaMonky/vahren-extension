extends SceneTree

const SIZE := Vector2i(16, 14)
const CASTER := Vector2(2.5, 6.5)
const AIM := Vector2(5.5, 6.5)
const NEXT := Vector2(7.5, 6.0)
const PEER := Vector2(7.5, 7.0)

var passed := 0
var failed := 0


func _initialize() -> void:
	if ClassDB.class_has_method("BattleNative", "get_chain_shots"):
		_check_hops()
		_check_limits()
		_check_landings()
		_check_flight()
		_check_seeds()
	else:
		_check(false, "飛んでいる連鎖弾の行き先と現在地が読める")
	print("連鎖弾：成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed != 0))


func _check_hops() -> void:
	var battle := _setup({"extra": Vector2(8.5, 6.5), "status": true})
	var start := _launch(battle)
	_check(start > 0 and battle.get_chain_shots() == PackedFloat32Array([0, 1, CASTER.x, CASTER.y, 0, 4]),
		"発射した刻みに最初の相手と飛び始めの位置を読める")
	battle.step()
	_check(_hits(battle) == [1] and battle.get_chain_shots() == PackedFloat32Array([0, 2, AIM.x, AIM.y, 1, 4]),
		"最初の命中が確定してから次の相手を選び、同じ距離なら番号の小さい敵へ向かう")
	battle.step()
	_check(_hits(battle) == [2] and battle.get_chain_shots() == PackedFloat32Array([0, 3, NEXT.x, NEXT.y, 2, 4]),
		"一刻みに一回だけ着弾し、次の弾は命中した敵の位置から飛ぶ")
	_check(_next_hits(battle, 5) == [3] and battle.get_chain_shots().is_empty()
		and battle.get_hp()[4] == 100 and battle.get_hp()[5] == 100 and battle.get_hp()[6] == 100,
		"省略時は二回連鎖し、命中済みの敵・味方・狙えない建物を飛ばす")
	_check(not battle.get_unit_effects(1).is_empty() and not battle.get_unit_effects(2).is_empty()
		and not battle.get_unit_effects(3).is_empty() and battle.get_unit_effects(4).is_empty(),
		"飛び移った先でも直接命中した敵だけに状態効果が付く")


func _check_limits() -> void:
	var battle := _setup({"cap": 0})
	_launch(battle)
	_check(_next_hits(battle, 6) == [1] and battle.get_chain_shots().is_empty(),
		"連鎖回数が0なら最初に選んだ敵一人だけに命中する")
	battle = _setup({"cap": 8, "extra": Vector2(8.5, 6.5)})
	_launch(battle)
	_check(_next_hits(battle, 8) == [1, 2, 3, 6] and battle.get_chain_shots().is_empty(),
		"まだ飛び移れる回数があっても、範囲内に未命中の敵がいなければ止まる")
	for radius: float in [2.0, 1.99]:
		battle = _setup({"cap": 1, "radius": radius, "near": Vector2(7.75, 6.5), "peer": Vector2(10, 8)})
		_launch(battle)
		var expected := [1, 2] if radius == 2.0 else [1]
		_check(_next_hits(battle, 6) == expected,
			"範囲の端に体が触れている敵へも飛ぶ" if radius == 2.0 else "範囲のすぐ外にいる敵へは飛ばない")


func _check_landings() -> void:
	var battle := _setup({"aim_hp": 1.0})
	_launch(battle)
	_check(_next_hits(battle, 6) == [1, 2, 3] and battle.get_hp()[1] == 0,
		"着弾で相手を倒した場合も、そこで確定した命中から連鎖する")
	battle = _setup()
	var launched := _launch(battle)
	battle.step()
	var first := _hits(battle)
	_disturb(battle, NEXT, launched + 2, Vector2.ZERO, 6000)
	_check(first == [1] and _next_hits(battle, 6).is_empty() and battle.get_chain_shots().is_empty()
		and battle.get_hp()[3] == 100, "飛び先が着弾前に倒れた場合は、別の敵に飛び移らず消える")


func _check_flight() -> void:
	var battle := _setup()
	var launched := _launch(battle)
	_disturb(battle, AIM, launched + 1, Vector2(0, -120), 0)
	_check(_next_hits(battle, 7).is_empty() and battle.get_chain_shots().is_empty(),
		"対象が動いて一回分の飛距離を超えたら、命中や次の連鎖を起こさない")
	battle = _setup()
	launched = _launch(battle)
	_disturb(battle, CASTER, launched + 1, Vector2.ZERO, 6000)
	_check(_next_hits(battle, 7) == [1, 2, 3] and battle.get_hp()[0] == 0,
		"発射者が倒れても飛んでいた弾は続く")
	battle = _setup()
	launched = _launch(battle)
	var ground := _ground()
	battle.switch_map(SIZE.x, SIZE.y, ground.heights, ground.walk, ground.cost, ground.heights, battle.get_positions())
	battle.step()
	_check(launched > 0 and battle.get_chain_shots().is_empty() and _hits(battle).is_empty(),
		"別の地図に飛び移り中の弾を持ち越さない")


func _check_seeds() -> void:
	var lawful := true
	for seed: int in [3, 91, 721]:
		var battle := _setup({"seed": seed, "cap": 1})
		var launched := _launch(battle)
		var hits := _next_hits(battle, 8)
		lawful = lawful and launched > 0 and hits == [1, 2] and battle.get_hp()[1] < 100 			and battle.get_hp()[2] < 100 and battle.get_hp()[3] == 100 and battle.get_hp()[4] == 100
	_check(lawful, "始まりの種が違っても、範囲と回数の条件を守り、一人に一回だけ当たる")


func _setup(options := {}) -> Object:
	var battle: Object = ClassDB.instantiate("BattleNative")
	var ground := _ground()
	battle.set_map(SIZE.x, SIZE.y, ground.heights, ground.walk, ground.cost, ground.heights)
	battle.set_rules({"tick_rate": 30, "damage_random": 0.1})
	var shot := {"speed": 120.0, "distance": 4.0, "hop_range": options.get("radius", 2.25)}
	if options.has("cap"):
		shot.max_hops = options.cap
	var caster: int = battle.add_unit_type({"hp": 100, "atk": 20, "range": 4.0, "radius": 0.25,
		"cooldown": 10.0, "ranged": true, "chain_shot": shot})
	var aim: int = battle.add_unit_type({"hp": options.get("aim_hp", 100), "range": 0, "radius": 0.25, "ranged": true})
	var idle: int = battle.add_unit_type({"hp": 100, "range": 0, "radius": 0.25, "ranged": true})
	if options.get("status", false):
		var status: int = battle.add_effect_def({"stack": "add", "duration_sec": 5.0, "hp_per_period": -2.0})
		battle.set_unit_type_on_hit_effect(caster, status)
	battle.begin(options.get("seed", 721))
	battle.add_squad(0, caster, CASTER, Vector2.RIGHT)
	battle.add_squad(1, aim, AIM, Vector2.LEFT)
	battle.add_squad(1, idle, options.get("near", NEXT), Vector2.LEFT)
	battle.add_squad(1, idle, options.get("peer", PEER), Vector2.LEFT)
	battle.add_squad(0, idle, Vector2(6.5, 6.5), Vector2.LEFT)
	battle.add_squad(1, idle, Vector2(6.5, 5.5), Vector2.LEFT)
	battle.add_squad(1, idle, options.get("extra", Vector2(13.5, 6.5)), Vector2.LEFT)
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


func _launch(battle: Object) -> int:
	for i in range(1, 310):
		battle.step()
		if not battle.get_chain_shots().is_empty():
			return i
	return 0


func _disturb(battle: Object, pos: Vector2, tick: int, push: Vector2, dps: float) -> void:
	battle.add_hazard({"shape": "circle", "center": pos, "radius": 0.1,
		"t0": tick, "t1": tick + 1, "push": push, "dps": dps})


func _next_hits(battle: Object, ticks: int) -> Array:
	var result := []
	for i in ticks:
		battle.step()
		result.append_array(_hits(battle))
	return result


func _hits(battle: Object) -> Array:
	var result := []
	var events: PackedFloat32Array = battle.get_events()
	for i in range(0, events.size(), 5):
		if int(events[i]) == 0 and int(events[i + 1]) == 0 and (int(events[i + 3]) & 4) != 0:
			result.append(int(events[i + 2]))
	return result


func _check(ok: bool, message: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
	print(("OK " if ok else "NG ") + message)
