extends SceneTree

const SIZE := Vector2i(15, 12)
const INJURY_TICK := 35
const CASTER := Vector2(5.5, 5.5)
const CLOSE := Vector2(6.75, 5.5)
const FAR := Vector2(8.0, 5.5)
const TIE := Vector2(3.0, 5.5)
const OUTSIDE := Vector2(10.5, 5.5)
const ENEMY := Vector2(5.5, 4.0)
const STRUCTURE := Vector2(5.5, 7.0)
const DEAD := Vector2(5.5, 8.25)
const SECOND_CASTER := Vector2(5.5, 6.25)
const BOUNDARY := Vector2(9.0, 5.5)

var passed := 0
var failed := 0


func _initialize() -> void:
	if ClassDB.class_has_method("BattleNative", "get_heal_events"):
		_check_priorities()
		_check_exclusions()
		_check_self_and_clamp()
		_check_cooldown()
		_check_multiple()
		_check_battle_end()
		_check(_trace() == _trace(), "同じ種で回復者、対象、量、順番、照合値が一致する")
	else:
		_check(false, "味方への回復を戦闘から読める")
	print("味方回復：成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed != 0))


func _check_priorities() -> void:
	var battle := _ready_battle()
	_injure(battle, CLOSE, 20)
	_injure(battle, FAR, 50)
	_injure(battle, TIE, 50)
	battle.step()
	_check(_heal(battle) == [0, 2, 20.0], "失った体力が最も多い相手を選び、距離も同じなら番号が小さい相手を選ぶ")
	battle = _ready_battle()
	_injure(battle, CLOSE, 50)
	_injure(battle, FAR, 50)
	battle.step()
	_check(_heal(battle) == [0, 1, 20.0], "失った体力が同じなら、体の縁までが近い相手を選ぶ")


func _check_exclusions() -> void:
	var battle := _ready_battle()
	_injure(battle, ENEMY, 65)
	_injure(battle, STRUCTURE, 65)
	_injure(battle, OUTSIDE, 80)
	_injure(battle, DEAD, 200)
	battle.step()
	_check(_heal(battle).is_empty() and is_equal_approx(battle.get_hp()[4], 20)
		and is_equal_approx(battle.get_hp()[5], 35) and is_equal_approx(battle.get_hp()[6], 35)
		and battle.get_hp()[7] == 0, "敵、建物、範囲外、戦闘不能を回復せず、満タンの味方も選ばない")
	battle = _ready_battle(20, false, true)
	_injure(battle, BOUNDARY, 50)
	battle.step()
	_check(_heal(battle) == [0, 8, 20.0], "二人の体の間がちょうど射程に収まる相手にも届く")


func _check_self_and_clamp() -> void:
	var battle := _ready_battle(100)
	_injure(battle, CASTER, 7)
	battle.step()
	_check(_heal(battle) == [0, 0, 7.0] and battle.get_hp()[0] == 100,
		"自分も対象になり、上限を超えずに実際に戻った量だけを通知する")
	battle.step()
	_check(_heal(battle).is_empty(), "次の刻みに前の回復を繰り返し通知しない")


func _check_cooldown() -> void:
	var battle := _setup(20)
	var no_action := true
	for i in INJURY_TICK - 1:
		battle.step()
		no_action = no_action and _heal(battle).is_empty() and not _caster_hit(battle)
	_injure(battle, CLOSE, 70)
	battle.step()
	_check(no_action and _heal(battle) == [0, 1, 20.0],
		"回復できる味方がいなくても敵を攻撃せず、必要になった刻みに回復する")
	battle.step()
	var waited := _heal(battle).is_empty()
	for i in 36:
		battle.step()
		if not _heal(battle).is_empty():
			_check(waited and _heal(battle) == [0, 1, 20.0], "一回回復したら通常の攻撃間隔を待ってから次を回復する")
			return
	_check(false, "攻撃間隔が終わったら再び回復できる")


func _check_multiple() -> void:
	var battle := _ready_battle(50, true)
	_injure(battle, CLOSE, 17)
	_injure(battle, FAR, 25)
	battle.step()
	_check(_heal(battle) == [0, 2, 25.0, 8, 1, 17.0],
		"同じ刻みで二人が回復するときは回復者の番号順で、先に治った味方を次の回復者が選ばない")


func _check_battle_end() -> void:
	var battle := _ready_battle()
	_injure(battle, ENEMY, 200)
	_injure(battle, CASTER, 200)
	_injure(battle, CLOSE, 30)
	battle.step()
	battle.step()
	_check(battle.get_winner() == 0 and _heal(battle).is_empty()
		and is_equal_approx(battle.get_hp()[1], 70), "戦闘不能になった回復者は行動せず、勝敗が確定してから回復しない")


func _trace() -> Array:
	var battle := _ready_battle(30, true)
	_injure(battle, CLOSE, 60)
	_injure(battle, FAR, 47)
	_injure(battle, CASTER, 25, INJURY_TICK + 50)
	var result := []
	for i in 95:
		battle.step()
		var healing: PackedFloat32Array = battle.get_heal_events()
		if not healing.is_empty():
			result.append([i, healing])
	result.append(battle.checksum())
	result.append(battle.get_hp())
	return result


func _ready_battle(amount := 20.0, second := false, edge := false) -> Object:
	var battle := _setup(amount, second, edge)
	for i in INJURY_TICK - 1:
		battle.step()
	return battle


func _setup(amount: float, second := false, edge := false) -> Object:
	var battle: Object = ClassDB.instantiate("BattleNative")
	var heights := PackedInt32Array()
	var walk := PackedByteArray()
	var costs := PackedInt32Array()
	heights.resize(SIZE.x * SIZE.y)
	walk.resize(heights.size())
	costs.resize(heights.size())
	walk.fill(1)
	costs.fill(10)
	battle.set_map(SIZE.x, SIZE.y, heights, walk, costs, heights)
	battle.set_rules({"tick_rate": 30, "damage_random": 0.1})
	var caster: int = battle.add_unit_type({"hp": 100, "atk": 35, "range": 3, "radius": 0.25,
		"cooldown": 1.0, "ranged": true, "ally_heal": {"amount": amount}})
	var idle: int = battle.add_unit_type({"hp": 100, "range": 0, "radius": 0.25, "ranged": true})
	battle.begin(7501)
	for pos: Vector2 in [CASTER, CLOSE, FAR, TIE, OUTSIDE, ENEMY, STRUCTURE, DEAD]:
		battle.add_squad(int(pos == ENEMY), caster if pos == CASTER else idle, pos, Vector2.RIGHT)
	if second:
		battle.add_squad(0, caster, SECOND_CASTER, Vector2.RIGHT)
	elif edge:
		battle.add_squad(0, idle, BOUNDARY, Vector2.RIGHT)
	battle.finish_setup()
	battle.set_unit_flags(6, true, true)
	battle.set_auto_team(0, false)
	battle.set_auto_team(1, false)
	return battle


func _injure(battle: Object, pos: Vector2, loss: float, tick := INJURY_TICK) -> void:
	battle.add_hazard({"shape": "circle", "center": pos, "radius": 0.1,
		"t0": tick, "t1": tick + 1, "dps": loss * 30.0})


func _heal(battle: Object) -> Array:
	# 比べる前に、体力の float 丸めによる 1 万分の1 未満の誤差だけ取り除く。
	var raw: PackedFloat32Array = battle.get_heal_events()
	var result := []
	for i in range(0, raw.size(), 3):
		result.append_array([int(raw[i]), int(raw[i + 1]), snappedf(raw[i + 2], 0.0001)])
	return result


func _caster_hit(battle: Object) -> bool:
	var events: PackedFloat32Array = battle.get_events()
	for i in range(0, events.size(), 5):
		if int(events[i]) == 0 and int(events[i + 1]) == 0:
			return true
	return false


func _check(ok: bool, message: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
	print(("OK " if ok else "NG ") + message)
