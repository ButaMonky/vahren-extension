# 初弾の踏み込み・反動と、移動できない地形・途中再開を確かめる。
extends "res://tests/check_projectile_volley.gd"

const Skill := preload("res://scripts/combat_skill.gd")
const Preview := preload("res://scripts/strategy/projectile_volley_preview.gd")
const VOLLEY_STEP := {"windup": 0.2, "shot_count": 3, "shot_interval": 0.4, "recovery": 0.6}


func _initialize() -> void:
	for distance: float in [1.0, -1.0]:
		var battle := _battle(distance)
		_step(battle, 6)
		_check(battle.get_positions()[0].is_equal_approx(START) and battle.get_piercing_shots().is_empty(),
			"%.1fマスの設定があっても溜め中は動かない" % distance)
		battle.step()
		var moved_to := START + Vector2(distance, 0)
		var result: PackedFloat32Array = battle.get_piercing_shots()
		_check(battle.get_positions()[0].is_equal_approx(moved_to) and result.size() == 4 \
			and Vector2(result[0], result[1]).is_equal_approx(START), "初弾は元の位置から出て、使用者が%.1fマス移動" % distance)
		var snapshot: PackedByteArray = battle.capture_checkpoint()
		var reopened := _battle(distance)
		var same: bool = snapshot.size() > 8 and snapshot.decode_u32(4) == 22 and reopened.restore_checkpoint(snapshot)
		_step(battle, 25)
		_step(reopened, 25)
		_check(battle.get_positions()[0].is_equal_approx(moved_to) and battle.get_piercing_shots().size() == 12,
			"残り二発は同じ場所から撃ち、踏み込み・反動を繰り返さない")
		_check(same and battle.get_piercing_shots() == reopened.get_piercing_shots() \
			and battle.get_positions() == reopened.get_positions(), "初弾の後から再開しても二度移動しない")
	for obstacle: String in ["wall", "void", "height", "gate"]:
		var battle := _battle(-2.0, obstacle)
		_step(battle, 7)
		_check(battle.get_piercing_shots().size() == 4 and battle.get_positions()[0].is_equal_approx(START),
			"%sがある経路では発射できても後退しない" % obstacle)
	var cut := _battle(1.0, "", true)
	_step(cut, 10)
	_check(cut.get_piercing_shots().is_empty() and cut.get_positions()[0].is_equal_approx(START),
		"初弾の前に標的を失うと移動しない")
	var edge := _battle(-3.0, "", false, Vector2(1.5, START.y), Vector2(5.5, AIM.y))
	_step(edge, 7)
	_check(edge.get_piercing_shots().size() == 4 and edge.get_positions()[0].is_equal_approx(Vector2(1.5, START.y)),
		"地図の端を越える反動は移動だけを取り消す")
	var near := _battle(3.0, "", false, START, START + Vector2(1, 0))
	_step(near, 7)
	_check(near.get_positions()[0].is_equal_approx(START + Vector2(0.5, 0)),
		"近い相手へ踏み込んでも相手の足元を通り越さない")
	var mixed := _battle(1.0, "", false, START, AIM, {"move_percent": 50.0, "fan_degrees": 60.0, "fan_random": true})
	mixed.step()
	mixed.order_move(0, Vector2(6.5, START.y))
	_step(mixed, 5)
	var walking: Vector2 = mixed.get_positions()[0]
	mixed.step()
	var mixed_shots: PackedFloat32Array = mixed.get_piercing_shots()
	_check(walking.x > START.x and mixed.get_positions()[0].x >= walking.x + 1.0
		and mixed_shots.size() == 4 and Vector2(mixed_shots[0], mixed_shots[1]).is_equal_approx(walking)
		and absf(mixed_shots[3]) > 0.01, "歩き・散布・初弾の踏み込みを組み合わせる")
	var config := Skill.piercing_shot("反動の矢")
	config.projectile_volley = VOLLEY_STEP.merged({"launch_step": -1.0})
	var preview := Preview.new(config, -1, false, 3)
	var pre := preview.sample(5)
	var first := preview.sample(6)
	_check(pre.caster.is_equal_approx(preview.origin) and first.caster.is_equal_approx(preview.origin - Vector2.RIGHT)
		and first.shots[0].is_equal_approx(preview.origin), "下見でも初弾の刻みにだけ反動が出る")
	config.projectile_volley.launch_step = 3.1
	_check(not Skill.valid(config), "踏み込み・反動の上限を超える設定を拒否する")
	print("初弾の踏み込み・反動 成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed > 0))


func _battle(distance: float, obstacle := "", interrupt := false, caster_pos := START, target_pos := AIM,
		overrides := {}) -> Object:
	var battle: Object = ClassDB.instantiate("BattleNative")
	var ground := _ground()
	var cell := int(START.y) * SIZE.x + 2
	match obstacle:
		"wall": ground.walk[cell] = 0
		"void": ground.walk[cell] = 2
		"height": ground.heights[cell] = 100
	var effect_bits := PackedInt32Array()
	effect_bits.resize(SIZE.x * SIZE.y)
	battle.set_map(SIZE.x, SIZE.y, ground.heights, ground.walk, ground.cost, effect_bits)
	battle.set_rules({"tick_rate": 30, "time_limit_sec": 200, "max_step": 6})
	var caster: int = battle.add_unit_type({"hp": 100, "atk": 10, "range": 6,
		"speed": 2.0 if overrides.has("move_percent") else 0.0, "cooldown": 0.0,
		"ranged": true, "radius": 0.25, "piercing_shot": SKILLS.piercing_shot,
		"projectile_volley": VOLLEY_STEP.merged({"launch_step": distance}).merged(overrides)})
	var idle: int = battle.add_unit_type({"hp": 1000, "range": 0, "speed": 0.0, "radius": 0.25})
	battle.begin(9017)
	battle.add_squad(0, caster, caster_pos, Vector2.RIGHT)
	battle.add_squad(1, idle, target_pos, Vector2.LEFT)
	battle.add_squad(1, idle, Vector2(13.5, 11.5), Vector2.LEFT)
	battle.finish_setup()
	battle.set_auto_team(0, false)
	battle.set_auto_team(1, false)
	if obstacle == "gate":
		battle.set_gate_cells(PackedInt32Array([cell]), PackedInt32Array([1]))
	if interrupt:
		_disturb(battle, AIM, 4, Vector2.ZERO, 90000.0)
	return battle


func _step(battle: Object, ticks: int) -> void:
	for index: int in ticks:
		battle.step()
