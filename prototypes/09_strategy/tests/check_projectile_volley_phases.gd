# 連射の歩行速度を、通常歩行率100%の同じ戦場と各刻みで比較する。
extends "res://tests/check_projectile_volley.gd"

const Skill := preload("res://scripts/combat_skill.gd")
const PHASES := {"windup": 0.4, "shot_count": 3, "shot_interval": 0.4, "recovery": 0.6}
const GOAL := Vector2(6.5, 5.5)


func _initialize() -> void:
	_check_rates({"move_percent": 60, "windup_move_percent": 25, "recovery_move_percent": 90}, [25, 60, 90], "三段階を別々に指定")
	_check_rates({"move_percent": 60, "windup_move_percent": 0, "recovery_move_percent": 0}, [0, 60, 0], "明示した0は停止")
	_check_rates({"windup_move_percent": 75, "recovery_move_percent": 50}, [75, 0, 50], "基準を省略すると発射中は停止")
	_check_rates({"move_percent": 60, "windup_move_percent": 25}, [25, 60, 60], "硬直の省略は基準を継承")
	_check_rates({"move_percent": 60, "recovery_move_percent": 25}, [60, 60, 25], "溜めの省略は基準を継承")
	_check_rates({"move_percent": 60}, [60, 60, 60], "従来の移動率だけで全段階が同じ")
	_checkpoint()
	_cancel(false)
	_cancel(true)
	_terrain()
	var config := Skill.piercing_shot("溜めて歩く矢")
	for key: String in ["windup_move_percent", "recovery_move_percent"]:
		for invalid: Variant in [-1.0, 101.0, "20", true]:
			config.projectile_volley = PHASES.duplicate()
			config.projectile_volley[key] = invalid
			_check(not Skill.valid(config), "%s は不正な率 %s を拒否" % [key, invalid])
	print("連射の段階別移動　成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed > 0))


func _make(options: Dictionary, ground_case := "") -> Object:
	var ground := _ground()
	for y in SIZE.y:
		var cell: int = y * SIZE.x + 2
		match ground_case:
			"slope": ground.heights[cell] = 2
			"cliff": ground.heights[cell] = 20
			"wall": ground.walk[cell] = 0
	var flags := PackedInt32Array()
	flags.resize(SIZE.x * SIZE.y)
	var battle: Object = ClassDB.instantiate("BattleNative")
	battle.set_map(SIZE.x, SIZE.y, ground.heights, ground.walk, ground.cost, flags)
	battle.set_rules({"tick_rate": 30, "max_step": 6, "time_limit_sec": 600})
	var caster: int = battle.add_unit_type({"hp": 100, "atk": 10, "range": 5, "speed": 2.0, "cooldown": 0.0,
		"ranged": true, "radius": 0.25, "piercing_shot": SKILLS.piercing_shot,
		"projectile_volley": PHASES.merged(options, true)})
	var idle: int = battle.add_unit_type({"hp": 1000, "range": 0, "speed": 0.0, "radius": 0.25})
	battle.begin(9017)
	battle.add_squad(0, caster, START, Vector2.RIGHT)
	battle.add_squad(1, idle, AIM, Vector2.LEFT)
	battle.add_squad(1, idle, Vector2(13.5, 11.5), Vector2.LEFT)
	battle.add_squad(0, idle, Vector2(1.5, 12.5), Vector2.RIGHT)
	battle.finish_setup()
	battle.set_auto_team(0, false)
	battle.set_auto_team(1, false)
	return battle


func _start(battle: Object) -> void:
	battle.step()
	battle.order_move(0, GOAL)


func _dx(battle: Object) -> float:
	var before: Vector2 = battle.get_positions()[0]
	battle.step()
	return battle.get_positions()[0].x - before.x


func _check_rates(options: Dictionary, rates: Array, label: String) -> void:
	var test := _make(options)
	var full := _make({"move_percent": 100})
	_start(test)
	_start(full)
	var state: PackedInt32Array = test.get_projectile_volleys()
	var ok: bool = test.get_positions()[0] == START and state.size() == 6 and state[2] == 1 and state[3] == 13
	# t=13 初弾、25 次弾、37 最終弾と硬直開始。切替の前後を含む全刻み。
	var fired: Array[int] = []
	for tick in range(2, 45):
		var unit_delta := _dx(full)
		var delta := _dx(test)
		var phase := 0 if tick < 13 else (1 if tick < 37 else 2)
		ok = ok and unit_delta > 0 and absf(delta - unit_delta * float(rates[phase]) / 100.0) < 0.00002
		var current: PackedInt32Array = test.get_projectile_volleys()
		if current.size() == 6 and state.size() == 6 and current[4] < state[4]:
			fired.append(tick)
		state = current
	_check(ok and fired == [13, 25, 37], label + "。溜め・初弾から連射・最終弾から硬直の移動量を照合")


func _checkpoint() -> void:
	var options := {"move_percent": 40, "windup_move_percent": 80, "recovery_move_percent": 0}
	var battle := _make(options)
	_start(battle)
	for tick in 5: battle.step()
	var saved: PackedByteArray = battle.capture_checkpoint()
	var restored := _make(options)
	var resumed: bool = restored.restore_checkpoint(saved)
	_check(resumed and saved.decode_u32(4) == 27, "溜め中に第27版で保存して同じ作品から再開")
	var different := options.duplicate()
	different.recovery_move_percent = 25
	_check(not _make(different).restore_checkpoint(saved), "硬直の率だけが異なる途中セーブは読み込まない")
	different = options.duplicate()
	different.windup_move_percent = 25
	_check(not _make(different).restore_checkpoint(saved), "溜めの率だけが異なる途中セーブは読み込まない")
	for tick in 40:
		battle.step()
		restored.step()
		resumed = resumed and battle.get_positions() == restored.get_positions() and battle.get_piercing_shots() == restored.get_piercing_shots() \
			and battle.get_projectile_volleys() == restored.get_projectile_volleys() and battle.get_hp() == restored.get_hp()
	_check(resumed, "溜めから硬直まで再開前後の座標・弾・予約・体力が刻みごとに一致")
	var old := _make({"move_percent": 40})
	_start(old)
	var old_bytes: PackedByteArray = old.capture_checkpoint()
	# 変更前の第21版で同じ編成・刻みから記録した5579バイトと照合する。
	var hash := HashingContext.new()
	hash.start(HashingContext.HASH_SHA256)
	hash.update(old_bytes)
	_check(hash.finish().hex_encode() == "3284638e2282d2c0d1e07e3b35992a2a955ba61c17f6a7d1f56b1f86921453e6",
			"既存設定のセーブ内容は旧DLLとバイト単位で変わらない")
	var reader := _make({"move_percent": 40})
	_check(old_bytes.decode_u32(4) == 21 and reader.restore_checkpoint(old_bytes) and reader.capture_checkpoint() == old_bytes,
			"段階を指定しない従来の途中セーブは第21版でそのまま往復")


func _cancel(fixed: bool) -> void:
	var battle := _make({"move_percent": 20, "windup_move_percent": 100, "recovery_move_percent": 0})
	_start(battle)
	if not fixed:
		_disturb(battle, AIM, 16, Vector2.ZERO, 90000.0)
	for tick in 15: battle.step()
	if fixed: battle.set_unit_flags(0, true, false)
	var before: Vector2 = battle.get_positions()[0]
	for tick in 8: battle.step()
	var before_cancel: Vector2 = battle.get_positions()[0]
	var existing: PackedFloat32Array = battle.get_piercing_shots()
	battle.step()
	var state: PackedInt32Array = battle.get_projectile_volleys()
	var shot: PackedFloat32Array = battle.get_piercing_shots()
	_check(state.size() == 6 and state[4] == 0 and state[5] == 43 and existing.size() == 4 and shot.size() == 4
		and shot[0] > existing[0] and battle.get_positions()[0] == before_cancel
		and ((before_cancel == before) if fixed else (before_cancel.x > before.x and battle.get_hp()[1] == 0.0)),
		"使用者固定で移動も後続弾も止まり、既発射弾は進む" if fixed else "対象消失で次弾を中断した同じ刻みに硬直率0が効き、既発射弾は進む")


func _terrain() -> void:
	for terrain: String in ["slope", "cliff", "wall"]:
		var battle := _make({"launch_step": -1.0, "windup_move_percent": 25, "recovery_move_percent": 0}, terrain)
		for tick in 13: battle.step()
		var shot: PackedFloat32Array = battle.get_piercing_shots()
		var dest := START - Vector2.RIGHT if terrain == "slope" else START
		_check(shot.size() == 4 and Vector2(shot[0], shot[1]).is_equal_approx(START) and battle.get_positions()[0].is_equal_approx(dest),
				"歩行命令なしでも初弾は元の場所。小さな坂だけ反動で通り、崖・壁は止まる " + terrain)
