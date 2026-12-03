# 着弾の追加効果を戦闘の刻みと命中通知で確かめる。
extends SceneTree

const WIDTH := 12
const ORIGIN := Vector2(3.5, 5.5)
const TARGET := Vector2(7.5, 5.5)
const SPLASH_FLAG := 8

var passed := 0
var failed := 0


func _initialize() -> void:
	if not ClassDB.class_has_method("BattleNative", "get_homing_shots"):
		_check(false, "追尾弾を試せる戦闘用ライブラリ")
	else:
		_success(70, 1)
		_success(271, 3)
		_moving_landing()
		_ground_has_no_splash_notice()
		for trial in ["失効", "標的消失", "詠唱中断", "戦場切替", "無設定"]:
			_no_splash(trial)
	print("追尾弾の着弾で周囲にも当たる　成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed != 0))


func _floor() -> Array:
	var heights := PackedInt32Array()
	var walk := PackedByteArray()
	var costs := PackedInt32Array()
	heights.resize(WIDTH * WIDTH)
	walk.resize(WIDTH * WIDTH)
	costs.resize(WIDTH * WIDTH)
	walk.fill(1)
	costs.fill(10)
	return [heights, walk, costs]


func _fixture(seed_value: int, shots: int, trial := "") -> Object:
	var battle: Object = ClassDB.instantiate("BattleNative")
	var ground := _floor()
	battle.set_map(WIDTH, WIDTH, ground[0], ground[1], ground[2], ground[0])
	battle.set_rules({"tick_rate": 30, "damage_random": 0.0})
	var source := {"hp": 100, "atk": 20, "range": 8.0, "radius": 0.25,
		"speed": 0.0, "ranged": true, "cooldown": 4.0,
		"homing_shot": {"speed": 30.0, "distance": 1.0 if trial == "失効" else 8.0}}
	if trial != "無設定":
		source.impact_splash = {"radius": 1.0, "factor": 0.5}
	if shots > 1:
		source.projectile_volley = {"windup": 0.2, "shot_count": shots, "shot_interval": 0.2, "recovery": 0.3}
	battle.add_unit_type(source)
	battle.add_unit_type({"hp": 100, "atk": 0, "range": 0.0, "radius": 0.25,
		"speed": 0.0, "ranged": true})
	battle.begin(seed_value)
	battle.add_squad(0, 0, ORIGIN, Vector2.RIGHT)
	battle.add_squad(1, 1, TARGET, Vector2.LEFT)
	battle.add_squad(1, 1, TARGET + Vector2(0.0, 1.15), Vector2.LEFT)
	battle.add_squad(1, 1, TARGET + Vector2(0.97, 0.0), Vector2.LEFT)
	battle.add_squad(0, 1, TARGET + Vector2(0.0, -1.0), Vector2.RIGHT)
	battle.add_squad(1, 1, TARGET + Vector2(0.0, 3.0), Vector2.LEFT)
	if trial == "着弾位置":
		battle.add_squad(1, 1, TARGET + Vector2(0.9, -2.0), Vector2.LEFT)
	battle.finish_setup()
	battle.set_auto_team(0, false)
	battle.set_auto_team(1, false)
	return battle


func _launch(battle: Object, pending := false) -> int:
	for tick in range(1, 140):
		battle.step()
		if pending and not battle.get_projectile_volleys().is_empty():
			return tick
		if not battle.get_homing_shots().is_empty():
			return tick
	return -1


func _hit_events(battle: Object) -> Array[Vector2i]:
	var hits: Array[Vector2i] = []
	var events: PackedFloat32Array = battle.get_events()
	for row in range(0, events.size(), 5):
		if int(events[row]) == 0 and int(events[row + 1]) == 0:
			hits.append(Vector2i(int(events[row + 2]), int(events[row + 3]) & SPLASH_FLAG))
	return hits


func _success(seed_value: int, shots: int) -> void:
	var battle := _fixture(seed_value, shots)
	var started := _launch(battle)
	_check(started > 0 and battle.get_area_impacts().is_empty() and _hit_events(battle).is_empty(),
		"発射だけでは追加効果が出ない（%d発）" % shots)
	var direct := 0
	var flashes := 0
	var valid_rows := true
	for offset in 35:
		battle.step()
		var hits := _hit_events(battle)
		var impacts: PackedFloat32Array = battle.get_area_impacts()
		valid_rows = valid_rows and impacts == battle.get_homing_impact_splashes()
		if hits.has(Vector2i(1, 0)):
			direct += 1
			valid_rows = valid_rows and hits == [Vector2i(1, 0), Vector2i(2, SPLASH_FLAG), Vector2i(3, SPLASH_FLAG)]
		else:
			valid_rows = valid_rows and hits.is_empty()
		if not impacts.is_empty():
			flashes += 1
			valid_rows = valid_rows and impacts == PackedFloat32Array([TARGET.x, TARGET.y, 1.0, 10.0])
			valid_rows = valid_rows and hits.has(Vector2i(1, 0))
	_check(direct == shots and flashes == shots and valid_rows,
		"実命中と同じ刻みに1回、周囲の敵を番号順に攻撃（%d発、命中%d・円%d）" % [shots, direct, flashes])
	var hp: PackedFloat32Array = battle.get_hp()
	_check(hp[1] == 100.0 - 20.0 * shots and hp[2] == 100.0 - 10.0 * shots
		and hp[3] == hp[2], "直接の敵に追加せず、設定した威力で周囲に当たる（%d発）" % shots)
	_check(hp[4] == 100.0 and hp[5] == 100.0, "味方と円外の敵は無傷（%d発）" % shots)


func _moving_landing() -> void:
	var battle := _fixture(70, 1, "着弾位置")
	var tick := _launch(battle)
	_check(tick > 0, "相手を動かす前に発射")
	if tick < 0:
		return
	battle.add_hazard({"shape": "circle", "center": TARGET, "radius": 0.3,
		"t0": tick + 1, "t1": tick + 2, "push": Vector2(0, -60)})
	var landed := false
	for offset in 20:
		battle.step()
		var impacts: PackedFloat32Array = battle.get_area_impacts()
		if impacts.is_empty():
			continue
		landed = impacts.size() == 4 and is_equal_approx(impacts[0], TARGET.x) \
			and is_equal_approx(impacts[1], TARGET.y - 2.0)
		break
	var hp: PackedFloat32Array = battle.get_hp()
	_check(landed and hp[2] == 100.0 and hp[3] == 100.0 and hp[6] == 90.0,
		"初めに狙った位置の敵に当てず、移動後の着弾位置の周囲だけに当たる")


func _ground_has_no_splash_notice() -> void:
	var battle: Object = ClassDB.instantiate("BattleNative")
	var ground := _floor()
	battle.set_map(WIDTH, WIDTH, ground[0], ground[1], ground[2], ground[0])
	battle.set_rules({"tick_rate": 30, "damage_random": 0.0})
	battle.add_unit_type({"hp": 100, "atk": 20, "range": 8.0, "radius": 0.25,
		"speed": 0.0, "ranged": true, "cooldown": 0.0,
		"ground_field": {"radius": 1.0, "duration": 0.5, "interval": 0.2}})
	battle.add_unit_type({"hp": 100, "atk": 0, "range": 0.0, "radius": 0.25, "speed": 0.0, "ranged": true})
	battle.begin(3)
	battle.add_squad(0, 0, ORIGIN, Vector2.RIGHT)
	battle.add_squad(1, 1, TARGET, Vector2.LEFT)
	battle.finish_setup()
	battle.step()
	_check(battle.get_area_impacts().size() == 4 and battle.get_homing_impact_splashes().is_empty(),
		"設置技の命中は景観に伝わり、追尾弾の追加円として描かれない")


func _no_splash(trial: String) -> void:
	var canceled := trial == "詠唱中断"
	var battle := _fixture(70, 3 if canceled else 1, trial)
	var tick := _launch(battle, canceled)
	_check(tick > 0, "%s用の弾または溜めが始まる" % trial)
	if tick < 0:
		return
	if trial == "標的消失" or canceled:
		battle.add_hazard({"shape": "circle", "center": TARGET, "radius": 0.3,
			"t0": tick + 1, "t1": tick + 2, "dps": 6000.0})
	elif trial == "戦場切替":
		var ground := _floor()
		var current: PackedVector2Array = battle.get_positions()
		battle.switch_map(WIDTH, WIDTH, ground[0], ground[1], ground[2], ground[0], current)
		_check(battle.get_homing_shots().is_empty(), "戦場切替で発射済みの弾が消える")
	var impacts := 0
	for offset in 35:
		battle.step()
		impacts += battle.get_area_impacts().size()
	var hp: PackedFloat32Array = battle.get_hp()
	_check(impacts == 0 and hp[2] == 100.0 and hp[3] == 100.0,
		"%sでは周辺への追加効果が出ない" % trial)
	var expected := 0.0 if trial == "標的消失" or canceled else (80.0 if trial == "無設定" else 100.0)
	_check(hp[1] == expected, "%sの場合の元の標的の体力" % trial)


func _check(ok: bool, message: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		print("NG: " + message)
