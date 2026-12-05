# 射撃中の移動率を、従来の停止・通常速度・途中再開と比較する。
extends "res://tests/check_projectile_volley.gd"

const Skill := preload("res://scripts/combat_skill.gd")
const Preview := preload("res://scripts/strategy/projectile_volley_preview.gd")
const MOBILE := {"windup": 0.4, "shot_count": 3, "shot_interval": 0.4, "recovery": 0.6,
	"move_percent": 50.0}
const DESTINATION := Vector2(6.5, 5.5)


func _initialize() -> void:
	var stopped := _moving_battle(0.0)
	var half := _moving_battle(50.0)
	var full := _moving_battle(100.0)
	for battle: Object in [stopped, half, full]:
		battle.step()
		battle.order_move(0, DESTINATION)
	for frame: int in 8:
		for battle: Object in [stopped, half, full]:
			battle.step()
	var stopped_x: float = stopped.get_positions()[0].x
	var half_x: float = half.get_positions()[0].x
	var full_x: float = full.get_positions()[0].x
	_check(is_equal_approx(stopped_x, START.x) and half_x > stopped_x and absf((half_x - stopped_x) * 2 - (full_x - START.x)) < 0.001,
		"溜め中は50%と100%が同じ命令で2倍差になり、0%は止まる")
	var save: PackedByteArray = half.capture_checkpoint()
	var resumed := _moving_battle(50.0)
	var same: bool = save.size() > 8 and save.decode_u32(4) == 21 and resumed.restore_checkpoint(save)
	var shot_ticks: Array[int] = []
	var shot_count := 0
	var recovery_x := -1.0
	for frame: int in 36:
		var previous: Vector2 = half.get_positions()[0]
		half.step()
		resumed.step()
		same = same and half.get_positions() == resumed.get_positions() \
			and half.get_piercing_shots() == resumed.get_piercing_shots() and half.get_hp() == resumed.get_hp()
		var shots: PackedFloat32Array = half.get_piercing_shots()
		@warning_ignore("integer_division")
		var count := shots.size() / 4
		if count > shot_count:
			shot_ticks.append(half.get_tick())
			_check(Vector2(shots[-4], shots[-3]).is_equal_approx(previous),
				"発射点は移動した使用者の現在位置")
		shot_count = count
		if half.get_tick() == 37:
			recovery_x = half.get_positions()[0].x
	_check(shot_ticks == [13, 25, 37] and recovery_x > 0.0 and half.get_positions()[0].x > recovery_x,
		"移動中も発射間隔を維持し硬直中も歩ける")
	_check(same, "移動中の保存再開で弾・位置・体力が一致する")
	_check(not _moving_battle(100.0).restore_checkpoint(save), "別の移動率の途中保存を誤って再開しない")
	var retreat := _moving_battle(100.0)
	retreat.step()
	retreat.order_move(0, Vector2(0.5, START.y))
	for frame: int in 16:
		retreat.step()
	var interrupted: PackedInt32Array = retreat.get_projectile_volleys()
	_check(retreat.get_positions()[0].x < START.x and retreat.get_piercing_shots().is_empty()
		and interrupted.size() == 6 and interrupted[4] == 0 and interrupted[5] > retreat.get_tick(),
		"移動で射程を外れたら発射せずに硬直へ移る")
	var standby := _moving_battle(50.0)
	for frame: int in 45:
		standby.step()
	_check(standby.get_positions()[0].is_equal_approx(START), "移動命令がなければ自分から歩かない")
	var config := Skill.piercing_shot("歩き射ち")
	config.projectile_volley = MOBILE.duplicate()
	var preview := Preview.new(config, -1, false, 3)
	var frame := preview.sample(8)
	_check(frame.get("caster", START).x > preview.origin.x and frame == preview.sample(8),
		"下見は移動後の使用者位置を記録して同じコマを再現する")
	config.projectile_volley.fan_degrees = 60.0
	var cut := Preview.new(config, 24, true, 1)
	var initial_shot := cut.sample(24)
	var later_shot := cut.sample(28)
	_check(initial_shot.shots.size() == 1 and later_shot.shots.size() == 1
		and initial_shot.shots[0].distance_to(later_shot.shots[0]) > 0.1
		and later_shot.caster.distance_to(initial_shot.caster) > 0.01,
		"発射と同じ刻みの中断後も、先の弾が進み使用者は硬直中に歩ける")
	var before_first := Preview.new(config, 6, true, 0)
	_check(before_first.sample(4).caster.distance_to(before_first.origin) > 0.01
		and not before_first.sample(13).alive and before_first.sample(13).shots.is_empty(),
		"初弾前に標的を失っても、それまでの溜めには移動を反映し発射を止める")
	config.projectile_volley.move_percent = 101.0
	_check(not Skill.valid(config), "100%を超える移動速度の指定を拒否する")
	print("連射中の移動 成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed > 0))


func _moving_battle(percent: float) -> Object:
	var battle: Object = ClassDB.instantiate("BattleNative")
	var ground := _ground()
	battle.set_map(SIZE.x, SIZE.y, ground.heights, ground.walk, ground.cost, ground.heights)
	battle.set_rules({"tick_rate": 30, "time_limit_sec": 600})
	var caster: int = battle.add_unit_type({"hp": 100, "atk": 10, "range": 4, "speed": 2.0,
		"cooldown": 0.0, "ranged": true, "radius": 0.25, "piercing_shot": SKILLS.piercing_shot,
		"projectile_volley": MOBILE.merged({"move_percent": percent}, true)})
	var idle: int = battle.add_unit_type({"hp": 1000, "range": 0, "speed": 0.0, "radius": 0.3})
	battle.begin(9017)
	battle.add_squad(0, caster, START, Vector2.RIGHT)
	battle.add_squad(1, idle, AIM, Vector2.LEFT)
	battle.finish_setup()
	battle.set_auto_team(0, false)
	battle.set_auto_team(1, false)
	return battle
