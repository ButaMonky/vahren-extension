extends SceneTree

const SIZE := Vector2i(14, 14)
const START := Vector2(10.5, 5.5)
const AIM := Vector2(12.5, 5.5)
const BEHIND := Vector2(8.5, 5.5)

var passed := 0
var failed := 0


func _initialize() -> void:
	if ClassDB.class_has_method("BattleNative", "get_ricochet_shots"):
		_check_rebound_hit()
		_check_limits()
		_check_corner()
		_check_obstacles()
		_check_same_contact()
		_check_lifetime()
		_check_seeds()
	else:
		_check(false, "飛んでいる跳ね返り弾の位置と向きが読める")
	print("跳ね返り弾：成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed != 0))


func _check_rebound_hit() -> void:
	var battle := _setup({"cap": 1, "distance": 8.75, "status": true})
	var started := _launch(battle)
	var initial: PackedFloat32Array = battle.get_ricochet_shots()
	_check(started > 0 and initial == PackedFloat32Array([START.x, START.y, 1.0, 0.0]),
		"発射した刻みに現在地と向きを固定する")
	_move_aim(battle, started)
	battle.step()
	var reflected: PackedFloat32Array = battle.get_ricochet_shots()
	_check(reflected == PackedFloat32Array([13.5, 5.5, -1.0, 0.0]),
		"外周で反射し、その刻みに残った分も戻る方向へ進む")
	var hits := _next_hits(battle, 6)
	_check(hits == [2] and battle.get_ricochet_shots().is_empty()
		and battle.get_hp()[1] == 100.0 and battle.get_hp()[3] == 100.0,
		"飛距離ちょうどで後ろの敵に当たり、外れた元の相手や味方に当たらず消える")
	_check(not battle.get_unit_effects(2).is_empty(), "当たった敵には設定した状態効果も付く")


func _check_limits() -> void:
	var battle := _setup({"cap": 1, "distance": 8.74})
	var started := _launch(battle)
	_move_aim(battle, started)
	_check(_next_hits(battle, 8).is_empty() and battle.get_ricochet_shots().is_empty(),
		"反射の前後を合計した飛距離が足りなければ命中しない")
	battle = _setup({"cap": 0})
	started = _launch(battle)
	_move_aim(battle, started)
	battle.step()
	_check(started > 0 and battle.get_ricochet_shots().is_empty() and _hits(battle).is_empty(),
		"反射の上限が0なら最初の外周で消える")
	battle = _setup({"distance": 60.0, "behind": Vector2(8.5, 7.5)})
	started = _launch(battle)
	_move_aim(battle, started)
	var last := 1.0
	var flips := 0
	for i in 15:
		battle.step()
		var current: PackedFloat32Array = battle.get_ricochet_shots()
		if current.size() == 4 and current[2] != last:
			flips += 1
			last = current[2]
	_check(started > 0 and flips == 2 and battle.get_ricochet_shots().is_empty(),
		"反射回数を省略すると二回まで反射し、三回目の外周で消える")


func _check_corner() -> void:
	var start := Vector2(11.5, 11.5)
	var aim := Vector2(12.5, 12.5)
	var battle := _setup({"start": start, "aim": aim, "behind": Vector2(10, 10), "cap": 1})
	var started := _launch(battle)
	_move_aim(battle, started, aim)
	battle.step()
	var shot: PackedFloat32Array = battle.get_ricochet_shots()
	_check(started > 0 and shot.size() == 4 and is_equal_approx(shot[0], shot[1])
		and shot[2] < 0.0 and is_equal_approx(shot[2], shot[3]),
		"外周の角では縦と横を同時に反転し、反射一回として数える")
	_check(_next_hits(battle, 6) == [2], "角から戻った弾が進んだ線の上の敵に命中する")


func _check_obstacles() -> void:
	for tile: int in [0, 2]:
		var battle := _setup({"blocked": tile})
		var started := _launch(battle)
		battle.step()
		_check(started > 0 and battle.get_ricochet_shots().is_empty() and _hits(battle).is_empty(),
			"通れない地面で止まる" if tile == 0 else "地面のないマスで止まる")
	var battle := _setup()
	_launch(battle)
	_check(_next_hits(battle, 6) == [1] and battle.get_ricochet_shots().is_empty(),
		"正面の敵が先にいればそこで命中して消え、外周まで進まない")


func _check_same_contact() -> void:
	var battle := _setup({"tie": true, "behind": Vector2(8.5, 7.5)})
	var started := _launch(battle)
	_move_aim(battle, started)
	_check(started > 0 and _next_hits(battle, 6) == [4] and battle.get_hp()[5] == 100.0,
		"二人の体の縁に同時に触れたら、番号の小さい一人で弾が止まる")


func _check_lifetime() -> void:
	var battle := _setup()
	var started := _launch(battle)
	_move_aim(battle, started)
	_disturb(battle, START, started + 1, Vector2.ZERO, 6000)
	_check(_next_hits(battle, 6) == [2] and battle.get_hp()[0] == 0.0,
		"発射者が戦闘不能になっても飛んでいた弾は進む")
	battle = _setup()
	started = _launch(battle)
	var map := _ground(-1)
	battle.switch_map(SIZE.x, SIZE.y, map.heights, map.walk, map.cost, map.heights, battle.get_positions())
	battle.step()
	_check(started > 0 and battle.get_ricochet_shots().is_empty(), "地図を切り替えると飛んでいた弾を消す")
	battle = _setup()
	started = _launch(battle)
	battle.begin(9103)
	_check(started > 0 and battle.get_ricochet_shots().is_empty(), "次の戦闘に前の弾を持ち越さない")


func _check_seeds() -> void:
	var lawful := true
	for seed: int in [3, 91, 9103]:
		var battle := _setup({"seed": seed})
		var started := _launch(battle)
		_move_aim(battle, started)
		var hits := _next_hits(battle, 8)
		lawful = lawful and started > 0 and hits == [2] and battle.get_hp()[2] < 100.0 			and battle.get_hp()[1] == 100.0 and battle.get_hp()[3] == 100.0
	_check(lawful, "始まりの種が違っても、通った線上の敵だけに一回命中する")


func _setup(options := {}) -> Object:
	var battle: Object = ClassDB.instantiate("BattleNative")
	var map := _ground(options.get("blocked", -1))
	battle.set_map(SIZE.x, SIZE.y, map.heights, map.walk, map.cost, map.heights)
	battle.set_rules({"tick_rate": 30, "damage_random": 0.1})
	var shot := {"speed": 120.0, "distance": options.get("distance", 12.0)}
	if options.has("cap"):
		shot.max_bounces = options.cap
	var caster: int = battle.add_unit_type({"hp": 100, "atk": 20, "range": 4.0, "radius": 0.25,
		"cooldown": 10.0, "ranged": true, "ricochet_shot": shot})
	var idle: int = battle.add_unit_type({"hp": 100, "range": 0, "radius": 0.25, "ranged": true})
	if options.get("status", false):
		var status: int = battle.add_effect_def({"stack": "add", "duration_sec": 5.0, "hp_per_period": -2.0})
		battle.set_unit_type_on_hit_effect(caster, status)
	battle.begin(options.get("seed", 9103))
	battle.add_squad(0, caster, options.get("start", START), Vector2.RIGHT)
	battle.add_squad(1, idle, options.get("aim", AIM), Vector2.LEFT)
	battle.add_squad(1, idle, options.get("behind", BEHIND), Vector2.RIGHT)
	battle.add_squad(0, idle, Vector2(11.5, 5.5), Vector2.LEFT)
	if options.get("tie", false):
		var tangent: int = battle.add_unit_type({"hp": 100, "range": 0, "radius": 0.5, "ranged": true})
		battle.add_squad(1, tangent, Vector2(13.75, 5.0), Vector2.LEFT)
		battle.add_squad(1, tangent, Vector2(13.75, 6.0), Vector2.LEFT)
	battle.finish_setup()
	battle.set_auto_team(0, false)
	battle.set_auto_team(1, false)
	return battle


func _ground(blocked: int) -> Dictionary:
	var heights := PackedInt32Array()
	var walk := PackedByteArray()
	var cost := PackedInt32Array()
	heights.resize(SIZE.x * SIZE.y)
	walk.resize(heights.size())
	cost.resize(heights.size())
	walk.fill(1)
	cost.fill(10)
	if blocked != -1:
		walk[5 * SIZE.x + 11] = blocked
	return {"heights": heights, "walk": walk, "cost": cost}


func _launch(battle: Object) -> int:
	for i in range(1, 310):
		battle.step()
		if not battle.get_ricochet_shots().is_empty():
			return i
	return 0


func _move_aim(battle: Object, started: int, at := AIM) -> void:
	_disturb(battle, at, started + 1, Vector2(0, -90), 0.0)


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
