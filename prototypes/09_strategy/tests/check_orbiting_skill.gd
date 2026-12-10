# 周回の見た目と命中を同じ中心で照合し、術者移動と保存再開を確かめる。
extends "res://tests/check_ground_skill.gd"

const Skill := preload("res://scripts/combat_skill.gd")
const ORIGIN := Vector2(7.5, 7.5)
const OFFSETS := [Vector2(2, 0), Vector2(0, 2), Vector2(-2, 0), Vector2(0, -2)]


func _initialize() -> void:
	var authored := Skill.ground_field("風の輪")
	authored.merge({"radius": 0.4, "duration": 1.0, "interval": 0.2, "orbit_radius": 2.0, "orbit_period": 0.8}, true)
	var options: Dictionary = Skill.apply({}, authored).ground_field
	_check(Skill.valid(authored) and options.get("orbit_radius") == 2.0 and options.get("orbit_period") == 0.8,
		"作品の周回半径と一周の秒を戦闘へ渡す")
	var invalid := authored.duplicate()
	invalid.erase("orbit_period")
	_check(not Skill.valid(invalid) and not Skill.valid(authored.merged({"orbit_period": 0.0}, true))
		and not Skill.valid(authored.merged({"orbit_radius": 12.01}, true)), "二つの周回設定と範囲を検査")
	var shot := Skill.homing_shot("追尾")
	shot.impact_followup = {"skill": "ring", "delay": 0.0}
	_check(not Skill.impact_followup_problem(shot, {"ring": authored}, {}).is_empty(),
		"固定の設置場所を求める派生先には周回技を登録できない")
	var supported := ClassDB.class_has_method("BattleNative", "supports_orbiting_field")
	_check(supported, "戦闘ライブラリと下見が周回を区別できる")
	if supported:
		_check_orbit_path(options)
		_check_moving_caster(options)
		_check_off_map(options)
	print("周回する技 成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed != 0))


func _check_orbit_path(options: Dictionary) -> void:
	var battle := _orbit(options)
	_orbit_step(battle)
	var pulses: Array = []
	var victims: Array = []
	var path_ok := true
	for frame in 30:
		if frame > 0:
			_orbit_step(battle)
		var visible := _center(battle)
		var wanted := ORIGIN + Vector2.RIGHT.rotated(TAU * frame / 24.0) * 2.0
		path_ok = path_ok and visible.is_equal_approx(wanted)
		var hit: PackedFloat32Array = battle.get_area_impacts()
		if hit.size() == 4:
			pulses.append(frame)
			victims.append(_hit_ids(battle))
			path_ok = path_ok and Vector2(hit[0], hit[1]).is_equal_approx(visible)
	_check(path_ok, "描く周回点と判定の中心が同じ地図位置にそろう")
	_check(pulses == [0, 6, 12, 18, 24] and victims == [[1], [2], [3], [4], [1]],
		"命中は周回点にいる敵だけに指定周期で起き、次の周では再び当たる")
	_check(battle.get_hp()[5] == 100.0 and battle.get_hp()[6] == 100.0,
		"軌道から外れた敵と同じ円にいる味方は無傷")
	_orbit_step(battle)
	_check(battle.get_ground_fields().is_empty() and battle.get_area_impacts().is_empty(),
		"持続時間が終わった刻みには判定を出さない")


func _check_moving_caster(options: Dictionary) -> void:
	var battle := _orbit(options)
	_disturb(battle, ORIGIN, 3, Vector2(30, 0), 0)
	for i in 8:
		_orbit_step(battle)
	var caster: Vector2 = battle.get_positions()[0]
	var position := _center(battle)
	_check(caster.distance_to(ORIGIN) > 0.2 and position.is_equal_approx(caster + Vector2.RIGHT.rotated(TAU * 7.0 / 24.0) * 2.0),
		"動いた術者を中心に、周回の角度を保って追従する")
	var checkpoint: PackedByteArray = battle.capture_checkpoint()
	var reopened := _orbit(options)
	_check(checkpoint.size() > 8 and checkpoint.decode_u32(4) == 25 and reopened.restore_checkpoint(checkpoint)
		and _center(reopened) == position, "周回中の中心・時刻・技を復元する")
	var same := true
	for i in 7:
		_orbit_step(battle)
		_orbit_step(reopened)
		same = same and battle.get_ground_fields() == reopened.get_ground_fields() \
			and battle.get_area_impacts() == reopened.get_area_impacts() and battle.get_hp() == reopened.get_hp()
	_check(same, "再開しても同じ軌道と命中が続く")
	_disturb(battle, battle.get_positions()[0], 16, Vector2.ZERO, 6000.0)
	_orbit_step(battle)
	_check(battle.get_hp()[0] == 0 and battle.get_winner() == -1
		and battle.get_ground_fields().is_empty() and battle.get_area_impacts().is_empty(), "術者の戦闘不能で周回を止める")


func _check_off_map(options: Dictionary) -> void:
	var battle := _orbit(options, Vector2(0.75, 7.5))
	for i in 13:
		_orbit_step(battle)
	_check(battle.get_ground_fields().is_empty() and battle.get_area_impacts().is_empty()
		and battle.get_ground_field_slots().is_empty() and battle.get_ground_field_cast_profiles().is_empty(),
		"地図外では表示・判定と対応する表示用一覧が空になる")
	var reopened := _orbit(options, Vector2(0.75, 7.5))
	_check(reopened.restore_checkpoint(battle.capture_checkpoint()) and reopened.get_ground_fields().is_empty(),
		"効果が地図外にいる刻みもそのまま途中保存できる")
	for i in 6:
		_orbit_step(battle)
		_orbit_step(reopened)
	_check(not battle.get_ground_fields().is_empty() and battle.get_ground_fields() == reopened.get_ground_fields(),
		"地図の内側へ戻った周回点は再開後も同じ位置に現れる")


# 始めの刻みに一度発動させ、下見と同様に次の発動を止める。
func _orbit_step(battle: Object) -> void:
	battle.step_author_lua(PackedByteArray(), Callable(), PackedByteArray([1]), _allow_orbit)


func _allow_orbit(_type: int, tick: int, _hp: float, _max_hp: float, _target_hp: Variant, _target_max: Variant) -> bool:
	return tick == 1


func _center(battle: Object) -> Vector2:
	var data: PackedFloat32Array = battle.get_ground_fields()
	return Vector2(data[1], data[2]) if data.size() == 7 else Vector2.INF


func _orbit(options: Dictionary, origin := ORIGIN) -> Object:
	var battle: Object = ClassDB.instantiate("BattleNative")
	var ground := _ground()
	battle.set_map(SIZE.x, SIZE.y, ground.heights, ground.walk, ground.cost, ground.heights)
	battle.set_rules({"tick_rate": 30, "damage_random": 0.0})
	var caster: int = battle.add_unit_type({"hp": 100, "atk": 15, "range": 6, "radius": 0.1,
		"speed": 0.0, "cooldown": 0.0, "ranged": true, "ground_field": options})
	var idle: int = battle.add_unit_type({"hp": 100, "range": 0, "radius": 0.1, "speed": 0.0})
	battle.begin(5015)
	battle.add_squad(0, caster, origin, Vector2.RIGHT)
	for offset: Vector2 in OFFSETS:
		if origin == ORIGIN:
			battle.add_squad(1, idle, origin + offset, Vector2.LEFT)
	battle.add_squad(1, idle, Vector2(8.3, 8.3), Vector2.LEFT)
	battle.add_squad(0, idle, Vector2(9.5, 7.78), Vector2.LEFT)
	battle.finish_setup()
	battle.set_auto_team(0, false)
	battle.set_auto_team(1, false)
	battle.queue_person_skill_at(0, origin + Vector2(2, 0), -1)
	return battle
