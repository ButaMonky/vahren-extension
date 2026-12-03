# 踏み込みを実際の歩行・戦闘時刻・命中で確かめる。
extends SceneTree

const WIDTH := 12
const ORIGIN := Vector2(3.5, 5.5)
const TARGET := Vector2(6.25, 5.5)

var passed := 0
var failed := 0


func _initialize() -> void:
	if not ClassDB.class_exists("BattleNative"):
		print("NG: 戦闘用ライブラリを開けません")
		quit(1)
		return
	for seed in [175, 512]:
		_open_lane(seed)
	for obstacle in ["wall", "void", "step", "gate", "corner"]:
		_blocked(obstacle)
	_height_at_impact()
	_moving_target()
	_disappearing_target()
	_disappearing_caster()
	_switch_map()
	_legacy()
	print("踏み込み　成功 %d、失敗 %d" % [passed, failed])
	quit(0 if failed == 0 else 1)


func _map(obstacle: String) -> Array:
	var heights := PackedInt32Array()
	var walk := PackedByteArray()
	var costs := PackedInt32Array()
	heights.resize(WIDTH * WIDTH)
	walk.resize(WIDTH * WIDTH)
	costs.resize(WIDTH * WIDTH)
	walk.fill(1)
	costs.fill(10)
	var cell := 5 * WIDTH + 4
	match obstacle:
		"wall", "corner": walk[cell] = 0
		"void": walk[cell] = 2
		"step": heights[cell] = 100
		"upper": heights[cell + 1] = 3
	var effects := PackedInt32Array()
	effects.resize(WIDTH * WIDTH)
	return [heights, walk, costs, effects]


func _battle(seed: int, obstacle := "", target := TARGET, optional := true, reserve := 0) -> Object:
	var battle: Object = ClassDB.instantiate("BattleNative")
	var map := _map(obstacle)
	battle.set_map(WIDTH, WIDTH, map[0], map[1], map[2], map[3])
	battle.set_rules({"tick_rate": 30, "damage_random": 0.0,
		"max_step": 6, "melee_max_height_diff": 2})
	var strike := {"duration": 0.7, "hit_start": 0.3, "hit_end": 0.4, "radius": 0.3}
	if optional:
		strike.lunge = {"distance": 1.5, "start": 0.1, "end": 0.3}
	battle.add_unit_type({"hp": 100, "atk": 20, "range": 1.0, "speed": 0.0,
		"radius": 0.25, "cooldown": 0, "fixed_strike": strike})
	battle.add_unit_type({"hp": 100, "atk": 0, "speed": 0.0, "radius": 0.25,
		"range": 0, "ranged": true})
	battle.begin(seed)
	battle.add_squad(0, 0, ORIGIN, Vector2.RIGHT)
	battle.add_squad(1, 1, target, Vector2.LEFT)
	if reserve > 0:
		battle.add_squad(reserve - 1, 1, Vector2(10.5, 10.5), Vector2.UP)
	battle.finish_setup()
	battle.set_auto_team(0, false)
	battle.set_auto_team(1, false)
	if obstacle == "gate":
		battle.set_gate_cells(PackedInt32Array([5 * WIDTH + 4]), PackedInt32Array([1]))
	return battle


func _steps(battle: Object, count: int) -> void:
	for tick in count:
		battle.step()


func _open_lane(seed: int) -> void:
	var battle := _battle(seed)
	_steps(battle, 4)
	var snapshot: PackedFloat32Array = battle.get_fixed_strikes()
	_check(snapshot.size() == 4 and Vector2(snapshot[1], snapshot[2]).is_equal_approx(TARGET),
		"通常射程より遠くても発動し、狙いを固定（種%d）" % seed)
	_check(battle.get_positions()[0].is_equal_approx(ORIGIN) and battle.get_hp()[1] == 100,
		"開始の境目までは移動も命中もなし（種%d）" % seed)
	_steps(battle, 3)
	_check(battle.get_positions()[0].is_equal_approx(ORIGIN + Vector2(0.75, 0))
		and battle.get_hp()[1] == 100, "時間帯の中間で半分進み、まだ命中しない（種%d）" % seed)
	_steps(battle, 3)
	_check(battle.get_positions()[0].is_equal_approx(ORIGIN + Vector2(1.5, 0))
		and battle.get_hp()[1] == 80, "終了と同じ刻みで到達して命中（種%d）" % seed)
	_steps(battle, 6)
	_check(battle.get_hp()[1] == 80, "最初の命中時間帯に一度だけ当たる（種%d）" % seed)


func _blocked(obstacle: String) -> void:
	var target := ORIGIN + Vector2(2, 2) if obstacle == "corner" else TARGET
	var battle := _battle(175, obstacle, target)
	_steps(battle, 1)
	_check(battle.get_fixed_strikes().size() == 4, "%s の手前で発動" % obstacle)
	_steps(battle, 13)
	var position: Vector2 = battle.get_positions()[0]
	_check(position.x < 4.0 and position.x > ORIGIN.x and battle.get_hp()[1] == 100,
		"%s で止まり命中しない" % obstacle)


func _height_at_impact() -> void:
	var battle := _battle(175, "upper")
	_steps(battle, 9)
	_check(battle.get_positions()[0].x < 5.0, "命中直前は段差を上る前にいる")
	_steps(battle, 1)
	_check(battle.get_positions()[0].is_equal_approx(ORIGIN + Vector2(1.5, 0))
		and battle.get_hp()[1] == 100, "命中する刻みに段へ上ると、その後の高さで判定")


func _moving_target() -> void:
	var battle := _battle(175)
	battle.add_hazard({"shape": "circle", "center": TARGET, "radius": 0.3,
		"t0": 2, "t1": 3, "push": Vector2(0, 30)})
	_steps(battle, 13)
	_check(battle.get_positions()[0].is_equal_approx(ORIGIN + Vector2(1.5, 0))
		and battle.get_positions()[1].y > TARGET.y and battle.get_hp()[1] == 100,
		"敵が横へ避けても向きを変えず、空振りする")


func _disappearing_target() -> void:
	var battle := _battle(175, "", TARGET, true, 2)
	battle.add_hazard({"shape": "circle", "center": TARGET, "radius": 0.3,
		"t0": 2, "t1": 3, "dps": 6000.0})
	_steps(battle, 8)
	_check(battle.get_positions()[0].is_equal_approx(ORIGIN)
		and battle.get_fixed_strikes().is_empty() and battle.get_hp()[1] <= 0
		and battle.get_winner() == -1,
		"命中前に相手が消えると古い発動を残さない")


func _disappearing_caster() -> void:
	var battle := _battle(175, "", TARGET, true, 1)
	battle.add_hazard({"shape": "circle", "center": ORIGIN, "radius": 0.3,
		"t0": 2, "t1": 3, "dps": 6000.0})
	_steps(battle, 13)
	_check(battle.get_positions()[0].is_equal_approx(ORIGIN)
		and battle.get_fixed_strikes().is_empty() and battle.get_hp()[0] <= 0
		and battle.get_hp()[1] == 100 and battle.get_winner() == -1,
		"使用者が倒れると戦闘が続いても移動・命中・表示を残さない")


func _switch_map() -> void:
	var battle := _battle(175)
	_steps(battle, 7)
	_check(battle.get_positions()[0].x > ORIGIN.x, "切替前に踏み込み中")
	var map := _map("")
	battle.switch_map(WIDTH, WIDTH, map[0], map[1], map[2], map[3],
		PackedVector2Array([Vector2(1.5, 1.5), Vector2(10.5, 10.5)]))
	_steps(battle, 9)
	_check(battle.get_positions()[0].is_equal_approx(Vector2(1.5, 1.5))
		and battle.get_fixed_strikes().is_empty() and battle.get_hp()[1] == 100,
		"戦場切替後に旧方向の移動や命中が残らない")


func _legacy() -> void:
	var battle := _battle(175, "", Vector2(4.75, 5.5), false)
	_steps(battle, 10)
	_check(battle.get_positions()[0].is_equal_approx(ORIGIN) and battle.get_hp()[1] == 80,
		"踏み込み無指定の槍は旧動作のまま")


func _check(ok: bool, label: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		print("NG: " + label)

