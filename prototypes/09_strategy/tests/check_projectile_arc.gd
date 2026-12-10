# 放物線の飛行と着弾だけの命中、飛行中の保存再開を確かめる。
extends "res://tests/check_projectile_volley.gd"

const ARC := {"radius": 1.0, "windup": 0.4, "arc_height": 12.0}
const Skill := preload("res://scripts/combat_skill.gd")


func _initialize() -> void:
	var authored := Skill.area_burst("谷を越える光")
	authored.arc_height = ARC.arc_height
	_check(Skill.valid(authored) and Skill.apply({}, authored).get("area_burst", {}).get("arc_height") == 12.0,
		"作品の弧の高さが戦闘の技に渡る")
	var battle := _arc()
	if not ClassDB.class_has_method("BattleNative", "get_arc_shots"):
		_check(false, "戦闘で発射済みの放物線を読める")
	else:
		_battle_path(battle)
		var no_ground := _arc(true)
		_arc_step(no_ground)
		var launched: bool = no_ground.get_arc_shots().size() == 1
		for i in 12:
			_arc_step(no_ground)
		_check(launched and no_ground.get_area_impacts().is_empty() and no_ground.get_hp()[1] == 100.0,
			"着弾先に地面がなければ範囲判定は起きない")
	print("放物線の着弾 成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed > 0))


func _battle_path(battle: Object) -> void:
	_arc_step(battle)
	var start: PackedVector3Array = battle.get_arc_shots()
	_check(start.size() == 1 and Vector2(start[0].x, start[0].y) == START, "最初の刻みに術者から飛び始める")
	for i in 6:
		_arc_step(battle)
	var crest: PackedVector3Array = battle.get_arc_shots()
	_check(crest.size() == 1 and is_equal_approx(crest[0].x, (START.x + AIM.x) / 2.0)
		and crest[0].z >= 12.0 and battle.get_area_impacts().is_empty(), "壁を越える途中の頂点ではダメージがない")
	var bytes: PackedByteArray = battle.capture_checkpoint()
	var resumed := _arc()
	_check(bytes.size() > 8 and bytes.decode_u32(4) == 23 and resumed.restore_checkpoint(bytes) and resumed.get_arc_shots() == crest,
		"飛行中の保存から位置・高さ・時刻を復元する")
	for i in 6:
		_arc_step(battle)
		_arc_step(resumed)
	var hp: PackedFloat32Array = battle.get_hp()
	var impacts: PackedFloat32Array = battle.get_area_impacts()
	_check(impacts.size() == 4 and Vector2(impacts[0], impacts[1]) == AIM and battle.get_arc_shots().is_empty(),
		"飛行時間の終了時に狙った地点へ一度だけ着弾する")
	_check(hp[1] == 100.0 and hp[2] == 100.0 and hp[3] < 100.0 and hp[4] == 100.0,
		"着弾までに逃げた敵・弧の真下の敵は無傷で、着弾点に入った敵だけが傷つく")
	_check(resumed.get_hp() == hp and resumed.get_area_impacts() == impacts, "再開しても同じ着弾を適用する")
	_arc_step(resumed)
	_check(resumed.get_area_impacts().is_empty() and resumed.get_hp() == hp, "次の刻みに着弾を繰り返さない")


func _arc(hole := false) -> Object:
	var battle: Object = ClassDB.instantiate("BattleNative")
	var map := _ground()
	var wall := int(START.y) * SIZE.x + 5
	map.walk[wall] = 0
	map.heights[wall] = 40
	if hole:
		map.walk[int(AIM.y) * SIZE.x + int(AIM.x)] = 2
	var bits := PackedInt32Array()
	bits.resize(SIZE.x * SIZE.y)
	battle.set_map(SIZE.x, SIZE.y, map.heights, map.walk, map.cost, bits)
	battle.set_rules({"tick_rate": 30, "damage_random": 0.0})
	var caster: int = battle.add_unit_type({"hp": 100, "atk": 20, "range": 8, "speed": 0.0,
		"radius": 0.1, "ranged": true, "cooldown": 0.0, "area_burst": ARC})
	var idle: int = battle.add_unit_type({"hp": 100, "speed": 0.0, "range": 0.0, "radius": 0.1})
	battle.begin(9017)
	battle.add_squad(0, caster, START, Vector2.RIGHT)
	battle.add_squad(1, idle, AIM, Vector2.LEFT)
	battle.add_squad(1, idle, Vector2(4.5, 5.5), Vector2.LEFT)
	battle.add_squad(1, idle, Vector2(7.5, 7.5), Vector2.LEFT)
	battle.add_squad(0, idle, Vector2(8.0, 5.5), Vector2.LEFT)
	battle.finish_setup()
	battle.set_auto_team(0, false)
	battle.set_auto_team(1, false)
	battle.queue_person_skill_at(0, AIM, -1)
	if not hole:
		_disturb(battle, AIM, 4, Vector2(0, -60), 0)
		_disturb(battle, Vector2(7.5, 7.5), 8, Vector2(0, -60), 0)
	return battle


# 溜め後の自動攻撃を止め、狙った一発だけを進める。
func _arc_step(battle: Object) -> void:
	battle.step_author_lua(PackedByteArray(), Callable(), PackedByteArray([1]), _allow_once)


func _allow_once(_type: int, tick: int, _hp: float, _max_hp: float, _target_hp: Variant, _target_max: Variant) -> bool:
	return tick == 1
