# 戦闘の刻みで、地面に固定した範囲技の発動、対象と命中順序を確かめる。
extends SceneTree

const RATE := 30
const WINDUP_TICKS := 12
const SIZE := Vector2i(16, 14)
const CASTER_START := Vector2(3.5, 5.5)
const CENTER := Vector2(7.5, 5.5)
const MOVING_IN := Vector2(9.5, 5.5)
const KILLED_IN := Vector2(7.5, 6.0)

var passed := 0
var failed := 0


func _initialize() -> void:
	if not ClassDB.class_has_method("BattleNative", "get_area_bursts") \
		or not ClassDB.class_has_method("BattleNative", "get_area_impacts"):
		_check(false, "発動待ちの円と発動の結果を戦闘から読める")
	else:
		var tick := _check_area_burst()
		if tick > 0:
			_check_standard_attack(tick)
			_check_cast_cancelled(true)
			_check_cast_cancelled(false)
			_check_target_loss()
			_check_tick_boundary(8.10, 243)
			_check_tick_boundary(8.30, 249)
			_check_impact_lifetime()
	print("範囲技の計算：成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed != 0))


# 技を持つ人材と、範囲の内外を比べるための部隊を同じ地図に置く。
func _battle(with_area: bool, windup := float(WINDUP_TICKS) / RATE) -> Object:
	var battle: Object = ClassDB.instantiate("BattleNative")
	var ground := _flat_map()
	battle.set_map(SIZE.x, SIZE.y, ground.heights, ground.walk, ground.costs, ground.heights)
	battle.set_rules({"tick_rate": RATE, "damage_random": 0.0})
	var attacker := {"hp": 100, "atk": 20, "range": 4, "radius": 0.25, "cooldown": 10, "ranged": true}
	if with_area:
		attacker["area_burst"] = {"radius": 1.0, "windup": windup}
	var caster: int = battle.add_unit_type(attacker)
	var idle: int = battle.add_unit_type({"hp": 100, "atk": 0, "range": 0, "radius": 0.25, "ranged": true})
	battle.begin(175)
	battle.add_squad(0, caster, CASTER_START, Vector2.RIGHT) # 0、範囲技を使う人材
	battle.add_squad(1, idle, CENTER, Vector2.LEFT) # 1、発動時の対象。判定前に範囲外へ
	battle.add_squad(0, idle, Vector2(7.5, 4.5), Vector2.LEFT) # 2、範囲内の味方
	battle.add_squad(1, idle, MOVING_IN, Vector2.LEFT) # 3、判定前に範囲内へ
	battle.add_squad(1, idle, Vector2(7.5, 6.75), Vector2.LEFT) # 4、円の縁に半径がちょうど触れる敵
	battle.add_squad(1, idle, Vector2(7.5, 7.5), Vector2.LEFT) # 5、範囲外に残る敵
	battle.add_squad(1, idle, KILLED_IN, Vector2.LEFT) # 6、範囲内で判定前に倒れる敵
	battle.finish_setup()
	battle.set_auto_team(0, false)
	battle.set_auto_team(1, false)
	return battle


# ダメージが出るまでの円と、判定の刻みの位置を確かめる。
func _check_area_burst() -> int:
	var battle := _battle(true)
	var cast := _wait_for_cast(battle)
	var pending: PackedFloat32Array = battle.get_area_bursts()
	_check(cast > 0 and pending.size() == 5, "発動待ちの円を一つ読める")
	if cast == 0 or pending.size() != 5:
		return 0
	_check(int(pending[0]) == 0 and Vector2(pending[1], pending[2]).is_equal_approx(CENTER)
		and is_equal_approx(pending[3], 1.0) and is_zero_approx(pending[4]),
		"発動開始時に狙った敵の地面・半径・時刻を確定")
	_check(_hits_from_caster(battle).is_empty() and is_equal_approx(battle.get_hp()[1], 100.0),
		"溜め始めには体力が変わらない")

	# 敵の移動と一体の戦闘不能を、発動中に起こす。
	_disturb(battle, cast + 1, CENTER, Vector2(0, -60), 0.0)
	_disturb(battle, cast + 1, MOVING_IN, Vector2(-30, 0), 0.0)
	_disturb(battle, cast + 1, KILLED_IN, Vector2.ZERO, 6000.0)
	var before_impact := true
	for i in range(WINDUP_TICKS - 1):
		battle.step()
		before_impact = before_impact and _hits_from_caster(battle).is_empty()
	var positions: PackedVector2Array = battle.get_positions()
	pending = battle.get_area_bursts()
	_check(positions[1].is_equal_approx(CENTER + Vector2(0, -2))
		and positions[3].is_equal_approx(CENTER + Vector2(1, 0))
		and is_zero_approx(battle.get_hp()[6]), "対象の出入りと別の効果で倒れた敵を作る")
	_check(before_impact and pending.size() == 5 and Vector2(pending[1], pending[2]).is_equal_approx(CENTER),
		"溜めの最中も範囲は動かずダメージは出ない")
	battle.step()
	var hits := _hits_from_caster(battle)
	_check(hits == PackedInt32Array([3, 4]),
		"判定時に円へ入った敵と円の縁に触れる敵だけを番号順に叩く")
	var life: PackedFloat32Array = battle.get_hp()
	_check(life == PackedFloat32Array([100, 100, 100, 80, 80, 100, 0]),
		"最初の対象・範囲外の敵・味方・すでに倒れた敵の体力は変えない")
	_check(battle.get_area_bursts().is_empty(), "判定した円を残さない")
	_check(_hits_from_caster(battle, 4) == hits, "範囲技の命中に通常の飛び道具の線を出さない")
	for i in range(4):
		battle.step()
		hits.append_array(_hits_from_caster(battle))
	_check(hits == PackedInt32Array([3, 4]) and battle.get_hp() == life, "同じ円の攻撃は一度だけ")
	return cast


# 範囲技のない兵種は、同じ条件で従来どおりその場で一体に命中する。
func _check_standard_attack(cast: int) -> void:
	var normal := _battle(false)
	for i in range(cast):
		normal.step()
	_check(_hits_from_caster(normal) == PackedInt32Array([1]) and normal.get_area_bursts().is_empty()
		and normal.get_hp() == PackedFloat32Array([100, 80, 100, 100, 100, 100, 100]),
		"範囲技のない通常攻撃は同じ刻みに最初の対象一体だけに命中")


# 別の地図への切り替えと、発動した人材の戦闘不能で溜めを取り消す。
func _check_cast_cancelled(change_map: bool) -> void:
	var battle := _battle(true)
	var cast := _wait_for_cast(battle)
	if change_map:
		var ground := _flat_map()
		battle.switch_map(SIZE.x, SIZE.y, ground.heights, ground.walk, ground.costs, ground.heights,
			battle.get_positions())
	else:
		_disturb(battle, cast + 1, CASTER_START, Vector2.ZERO, 6000.0)
		battle.step()
	var cancelled: bool = cast > 0 and battle.get_area_bursts().is_empty()
	for i in WINDUP_TICKS + 2:
		battle.step()
		cancelled = cancelled and _hits_from_caster(battle).is_empty()
	_check(cancelled and battle.get_hp()[1] == 100.0,
		"地図を切り替えると溜めは消える" if change_map else "発動した人材が倒れると溜めは消える")


# 発動者が生きていれば、最初に狙った敵が倒れても決めた地面で判定する。
func _check_target_loss() -> void:
	var battle := _battle(true)
	var cast := _wait_for_cast(battle)
	_disturb(battle, cast + 1, CENTER, Vector2.ZERO, 6000.0)
	for i in WINDUP_TICKS:
		battle.step()
	_check(cast > 0 and battle.get_hp()[1] == 0.0 and _hits_from_caster(battle) == PackedInt32Array([4, 6]),
		"最初の対象の戦闘不能で円の判定まで消えない")


# 0.01秒刻みの画面入力が境界の次の刻みに丸められないことを確かめる。
func _check_tick_boundary(seconds: float, ticks: int) -> void:
	var battle := _battle(true, seconds)
	var cast := _wait_for_cast(battle)
	var stayed_pending := cast > 0
	for i in ticks - 1:
		battle.step()
		stayed_pending = stayed_pending and not battle.get_area_bursts().is_empty() and battle.get_area_impacts().is_empty()
	battle.step()
	_check(stayed_pending and battle.get_area_bursts().is_empty() and not battle.get_area_impacts().is_empty(),
		"溜め %.2f 秒は %d 刻みちょうどで発動" % [seconds, ticks])


# 兵に当たらなくても景観物に一回だけ伝え、戦闘や地図の切り替えで持ち越さない。
func _check_impact_lifetime() -> void:
	var expected := PackedFloat32Array([CENTER.x, CENTER.y, 1.0, 20.0])
	var released := true
	for reset: String in ["step", "begin", "map"]:
		var battle := _battle(true)
		var cast := _wait_for_cast(battle)
		_disturb(battle, cast + 1, CENTER, Vector2(0, -60), 0.0)
		_disturb(battle, cast + 1, Vector2(7.5, 6.75), Vector2(60, 0), 0.0)
		_disturb(battle, cast + 1, KILLED_IN, Vector2(-60, 0), 0.0)
		for i in WINDUP_TICKS:
			battle.step()
		released = released and cast > 0 and _hits_from_caster(battle).is_empty() and battle.get_area_impacts() == expected
		match reset:
			"step":
				battle.step()
			"begin":
				battle.begin(175)
			"map":
				var ground := _flat_map()
				battle.switch_map(SIZE.x, SIZE.y, ground.heights, ground.walk, ground.costs, ground.heights,
					battle.get_positions())
		_check(battle.get_area_impacts().is_empty(), "次の刻み・新しい戦闘・地図に景観物の判定を持ち越さない（%s）" % reset)
	_check(released, "兵に当たらないときも発動した円と景観物への威力を一度だけ渡す")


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
	for i in range(1, 310):
		battle.step()
		if not battle.get_area_bursts().is_empty():
			return i
	return 0


# 移動や戦闘不能は、既存の災害判定を一刻みだけ使って起こす。
func _disturb(battle: Object, tick: int, at: Vector2, push: Vector2, damage_per_second: float) -> void:
	battle.add_hazard({"shape": "circle", "center": at, "radius": 0.2, "t0": tick, "t1": tick + 1,
		"push": push, "dps": damage_per_second})


# 既存の出来事一覧は、種類・攻撃者・対象者・印・値の5つで一件。
func _hits_from_caster(battle: Object, flag := 0) -> PackedInt32Array:
	var events: PackedFloat32Array = battle.get_events()
	var hits := PackedInt32Array()
	for i in range(0, events.size(), 5):
		if int(events[i]) == 0 and int(events[i + 1]) == 0 and (int(events[i + 3]) & flag) == flag:
			hits.append(int(events[i + 2]))
	return hits


func _check(ok: bool, message: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
	print(("OK " if ok else "NG ") + message)
