# 4 種類の飛び道具が、溜め・連射・硬直の指定どおり実戦で発射されることを確かめる。
extends SceneTree

const START := Vector2(3.5, 5.5)
const AIM := Vector2(7.5, 5.5)
const SIZE := Vector2i(16, 14)
const SKILLS := {
	"homing_shot": {"speed": 2.0, "distance": 12.0},
	"piercing_shot": {"speed": 2.0, "distance": 12.0, "max_hits": 2},
	"ricochet_shot": {"speed": 2.0, "distance": 12.0, "max_bounces": 2},
	"chain_shot": {"speed": 2.0, "distance": 12.0, "hop_range": 3.0, "max_hops": 2},
}
const VOLLEY := {"windup": 0.35, "shot_count": 4, "shot_interval": 0.25, "recovery": 0.4}
const INTERRUPTED := {"windup": 0.2, "shot_count": 3, "shot_interval": 0.4, "recovery": 0.5}
const IMMEDIATE := {"windup": 0.0, "shot_count": 1, "shot_interval": 0.1, "recovery": 0.0}

var passed := 0
var failed := 0


func _initialize() -> void:
	if ClassDB.class_has_method("BattleNative", "get_projectile_volleys"):
		for kind: String in SKILLS:
			_check_shots(kind)
		_check_cooldown()
		_check_exact_reuse()
		_check_movement_lock()
		_check_interruption(false)
		_check_interruption(true)
		_check_caster_loss()
		_check_map_switch()
		_check_legacy()
	else:
		_check(false, "発射待ち・残弾・硬直を戦闘から読める")
	print("飛び道具の連射：成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed != 0))


func _check_shots(kind: String) -> void:
	var battle := _setup(kind, VOLLEY)
	var started := _wait_for_volley(battle)
	var first: PackedInt32Array = battle.get_projectile_volleys()
	var held := started > 0 and first == PackedInt32Array([0, 1, started, started + 11, 4, -1])
	var launches := []
	for elapsed in range(1, 34):
		battle.step()
		if _born(battle, kind):
			launches.append(elapsed)
		held = held and battle.get_positions()[0] == START
	var recovering: PackedInt32Array = battle.get_projectile_volleys()
	_check(held and launches == [11, 18, 26, 33]
		and recovering == PackedInt32Array([0, 1, started, -1, 0, started + 45]),
		"%s：実際の四発が決めた刻みに出て、最後の発射から硬直する" % kind)


func _check_cooldown() -> void:
	var battle := _setup("homing_shot", VOLLEY)
	var started := _wait_for_volley(battle)
	for i in 45:
		battle.step()
	var released: bool = battle.get_projectile_volleys().is_empty()
	var quiet := true
	# 硬直は12刻み、元の攻撃間隔は30刻み。次の攻撃は長いほうを待つ。
	for elapsed in range(46, 63):
		battle.step()
		quiet = quiet and battle.get_projectile_volleys().is_empty()
	var next := _wait_for_volley(battle)
	_check(released and quiet and next >= started + 63 and next <= started + 67,
		"硬直の終了後も、最終発射から通常の攻撃間隔を待つ")


func _check_exact_reuse() -> void:
	for example: Array in [[0.5, 0.4, 45, 49], [0.25, 0.6, 51, 51]]:
		var battle := _setup("homing_shot", VOLLEY.merged({"recovery": example[1]}, true), example[0])
		var started := _wait_for_volley(battle)
		var recovery_end := -1
		var next := -1
		for elapsed in range(1, int(example[3]) + 3):
			battle.step()
			var state: PackedInt32Array = battle.get_projectile_volleys()
			if state.size() < 6:
				continue
			if state[2] != started:
				next = int(state[2]) - started
				break
			if state[5] >= 0:
				recovery_end = int(state[5]) - started
		_check(started > 0 and recovery_end == example[2] and next == example[3],
			"攻撃間隔 %.2f 秒・硬直 %.2f 秒は、指定の刻みに次の溜めを始める" % [example[0], example[1]])


func _check_movement_lock() -> void:
	var battle := _setup("homing_shot", INTERRUPTED)
	var started := _wait_for_volley(battle)
	battle.order_move(0, Vector2(3.5, 2.5))
	_disturb(battle, AIM, started + 1, Vector2(120, 0), 0.0)
	_disturb(battle, Vector2(3.5, 9.5), started + 1, Vector2(120, 0), 0.0)
	var held := started > 0
	for i in 20:
		battle.step()
		held = held and battle.get_positions()[0] == START
	var recovering: PackedInt32Array = battle.get_projectile_volleys()
	battle.step()
	var free := false
	for i in 5:
		battle.step()
		free = free or battle.get_positions()[0].y < START.y
	_check(held and recovering == PackedInt32Array([0, 1, started, -1, 0, started + 21]) and free,
		"移動命令を出しても溜めと中断後の硬直中は止まり、硬直の後は歩き始める")


func _check_interruption(defeated: bool) -> void:
	const KIND := "piercing_shot"
	var battle := _setup(KIND, INTERRUPTED)
	var started := _wait_for_volley(battle)
	for i in 6:
		battle.step()
	var fired := _born(battle, KIND)
	_disturb(battle, AIM, started + 7, Vector2.ZERO if defeated else Vector2(0, -90), 6000.0 if defeated else 0.0)
	var further := false
	for i in 12:
		battle.step()
		further = further or _born(battle, KIND)
	var pending: PackedInt32Array = battle.get_projectile_volleys()
	var projectiles: PackedFloat32Array = battle.get_piercing_shots()
	var aim_changed: bool = battle.get_hp()[1] == 0.0 if defeated else battle.get_positions()[1].y < AIM.y - 2.0
	_check(started > 0 and fired and aim_changed and not further and projectiles.size() == 4
		and pending == PackedInt32Array([0, 1, started, -1, 0, started + 33]),
		"発射直前に標的が倒れると残弾だけ取り消す" if defeated else "発射直前に標的が射程を出ると残弾だけ取り消す")


func _check_caster_loss() -> void:
	const KIND := "piercing_shot"
	var battle := _setup(KIND, INTERRUPTED)
	var started := _wait_for_volley(battle)
	for i in 6:
		battle.step()
	var fired := _born(battle, KIND)
	_disturb(battle, START, started + 7, Vector2.ZERO, 6000.0)
	battle.step()
	_check(started > 0 and fired and battle.get_hp()[0] == 0.0
		and battle.get_projectile_volleys().is_empty() and battle.get_piercing_shots().size() == 4,
		"使用者が倒れたら発射待ちだけを消し、飛んでいた弾は進む")
	var recovering := _setup(KIND, VOLLEY)
	started = _wait_for_volley(recovering)
	for i in 33:
		recovering.step()
	_disturb(recovering, START, started + 34, Vector2.ZERO, 6000.0)
	recovering.step()
	_check(recovering.get_hp()[0] == 0.0 and recovering.get_projectile_volleys().is_empty(),
		"使用者が倒れたら硬直の記録も消える")


func _check_map_switch() -> void:
	const KIND := "homing_shot"
	var battle := _setup(KIND, INTERRUPTED)
	var started := _wait_for_volley(battle)
	for i in 6:
		battle.step()
	var ground := _ground()
	battle.switch_map(SIZE.x, SIZE.y, ground.heights, ground.walk, ground.cost, ground.heights, battle.get_positions())
	_check(started > 0 and battle.get_projectile_volleys().is_empty() and battle.get_homing_shots().is_empty(),
		"別の地図に発射待ちや飛んでいる弾を持ち越さない")
	battle = _setup(KIND, INTERRUPTED)
	started = _wait_for_volley(battle)
	for p: Vector2 in [AIM, Vector2(3.5, 9.5)]:
		_disturb(battle, p, started + 1, Vector2.ZERO, 6000.0)
	battle.step()
	_check(battle.get_winner() == 0 and battle.get_projectile_volleys().is_empty(),
		"戦闘が終われば、残っていた発射待ちを消す")


func _check_legacy() -> void:
	for kind: String in SKILLS:
		var normal := _setup(kind, {})
		var instant := _setup(kind, IMMEDIATE)
		var normal_at := _wait_for_shot(normal, kind)
		var instant_at := _wait_for_shot(instant, kind)
		_check(normal_at > 0 and normal_at == instant_at and normal.get_projectile_volleys().is_empty()
			and instant.get_projectile_volleys().is_empty(),
			"%s：旧設定と溜め0秒の一発が、同じ刻みに即時発射する" % kind)


func _setup(kind: String, volley: Dictionary, cooldown := 1.0) -> Object:
	var battle: Object = ClassDB.instantiate("BattleNative")
	var ground := _ground()
	battle.set_map(SIZE.x, SIZE.y, ground.heights, ground.walk, ground.cost, ground.heights)
	battle.set_rules({"tick_rate": 30, "damage_random": 0.1})
	var def := {"hp": 100, "atk": 20, "range": 4, "radius": 0.25,
		"cooldown": cooldown, "ranged": true, kind: SKILLS[kind]}
	if not volley.is_empty():
		def["projectile_volley"] = volley
	var caster: int = battle.add_unit_type(def)
	var idle: int = battle.add_unit_type({"hp": 100, "range": 0, "radius": 0.25, "ranged": true})
	battle.begin(9017)
	battle.add_squad(0, caster, START, Vector2.RIGHT)
	battle.add_squad(1, idle, AIM, Vector2.LEFT)
	battle.add_squad(1, idle, Vector2(3.5, 9.5), Vector2.LEFT)
	battle.add_squad(0, idle, Vector2(2.5, 5.5), Vector2.LEFT)
	battle.finish_setup()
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


func _wait_for_volley(battle: Object) -> int:
	for i in 40:
		battle.step()
		if not battle.get_projectile_volleys().is_empty():
			return int(battle.get_tick())
	return 0


func _wait_for_shot(battle: Object, kind: String) -> int:
	for i in 40:
		battle.step()
		if _born(battle, kind):
			return int(battle.get_tick())
	return 0


func _born(battle: Object, kind: String) -> bool:
	match kind:
		"homing_shot":
			return battle.get_homing_shots().has(START)
		"chain_shot":
			var shots: PackedFloat32Array = battle.get_chain_shots()
			for i in range(0, shots.size(), 6):
				if shots[i + 4] == 0 and Vector2(shots[i + 2], shots[i + 3]) == START:
					return true
		_:
			var shots: PackedFloat32Array = battle.get_piercing_shots() if kind == "piercing_shot" else battle.get_ricochet_shots()
			for i in range(0, shots.size(), 4):
				if Vector2(shots[i], shots[i + 1]) == START:
					return true
	return false


func _disturb(battle: Object, pos: Vector2, tick: int, push: Vector2, dps: float) -> void:
	battle.add_hazard({"shape": "circle", "center": pos, "radius": 0.1,
		"t0": tick, "t1": tick + 1, "push": push, "dps": dps})


func _check(ok: bool, message: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
	print(("OK " if ok else "NG ") + message)
