# 着弾点の真上から落とし、水平位置を固定したまま着弾・保存再開する。
extends "res://tests/check_projectile_arc.gd"


func _initialize() -> void:
	var authored := Skill.area_burst("真下へ落ちる光")
	authored.arc_height = 12.0
	authored.arc_drop = true
	_check(Skill.valid(authored) and Skill.apply({}, authored).get("area_burst", {}).get("arc_drop") == true,
		"落下弾の方式を作品から戦闘に渡す")
	var no_height := authored.duplicate()
	no_height.erase("arc_height")
	var invalid := authored.duplicate()
	invalid.arc_drop = "true"
	_check(not Skill.valid(no_height) and not Skill.valid(invalid), "落下の高さと真偽値を検査する")
	var layered := authored.duplicate()
	layered.pulse_count = 2
	_check(not Skill.valid(layered), "一発の落下弾に範囲技の繰り返しは混ぜない")
	var supported := ClassDB.class_has_method("BattleNative", "supports_arc_drop")
	_check(supported, "落下弾に対応する戦闘ライブラリ")
	if supported:
		_drop_path(authored)
		_check_hole(authored)
	print("落下弾の着弾 成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed > 0))


func _drop_path(authored: Dictionary) -> void:
	var battle := _drop(authored)
	_arc_step(battle)
	var launch: PackedVector3Array = battle.get_arc_shots()
	_check(launch == PackedVector3Array([Vector3(AIM.x, AIM.y, 19.0)]), "着弾点の地面7段と開始高さ12段を合わせて発生する")
	for i in 6:
		_arc_step(battle)
	var half: PackedVector3Array = battle.get_arc_shots()
	_check(half == PackedVector3Array([Vector3(AIM.x, AIM.y, 13.0)])
		and battle.get_area_impacts().is_empty() and battle.get_hp()[1] == 100.0,
		"半分の時刻では同じ地点の6段上、まだ命中しない")
	var payload: PackedByteArray = battle.capture_checkpoint()
	var reopened := _drop(authored)
	_check(payload.size() > 8 and payload.decode_u32(4) == 24 and reopened.restore_checkpoint(payload)
		and reopened.get_arc_shots() == half, "落下中を保存し、同じ位置と高さを再開する")
	for i in 5:
		_arc_step(battle)
		_arc_step(reopened)
	var before: PackedVector3Array = battle.get_arc_shots()
	_check(before == PackedVector3Array([Vector3(AIM.x, AIM.y, 8.0)]) and battle.get_area_impacts().is_empty(),
		"着弾の1刻み前まで水平位置と残り高さを保つ")
	_arc_step(battle)
	_arc_step(reopened)
	var hit: PackedFloat32Array = battle.get_area_impacts()
	var hp: PackedFloat32Array = battle.get_hp()
	_check(hit.size() == 4 and Vector2(hit[0], hit[1]) == AIM and battle.get_arc_shots().is_empty()
		and hp[1] < 100.0 and hp[2] == 100.0 and hp[3] == 100.0,
		"固定点の範囲内の敵だけに着弾し、味方と範囲外の敵は無傷")
	_check(reopened.get_area_impacts() == hit and reopened.get_hp() == hp, "途中保存からも同じ刻みに同じ命中")
	_arc_step(reopened)
	_check(reopened.get_area_impacts().is_empty() and reopened.get_hp() == hp, "次の刻みで再び命中しない")


func _check_hole(authored: Dictionary) -> void:
	var battle := _drop(authored, true)
	_arc_step(battle)
	var spawned: bool = not battle.get_arc_shots().is_empty()
	for i in 12:
		_arc_step(battle)
	_check(spawned and battle.get_arc_shots().is_empty() and battle.get_area_impacts().is_empty()
		and battle.get_hp()[1] == 100.0, "穴の上でも見えるが、地面の無い着弾点に当たり判定は出ない")


func _drop(authored: Dictionary, hole := false) -> Object:
	var battle: Object = ClassDB.instantiate("BattleNative")
	var board := _ground()
	var cell := int(AIM.y) * SIZE.x + int(AIM.x)
	board.heights[cell] = 7
	if hole:
		board.walk[cell] = 2
	var bits := PackedInt32Array()
	bits.resize(SIZE.x * SIZE.y)
	battle.set_map(SIZE.x, SIZE.y, board.heights, board.walk, board.cost, bits)
	battle.set_rules({"tick_rate": 30, "damage_random": 0.0})
	var caster: int = battle.add_unit_type(Skill.apply({"hp": 100, "atk": 20, "speed": 0.0, "radius": 0.1, "cooldown": 0.0},
		authored.merged({"reach": 8.0, "radius": 1.0, "windup": 0.4}, true)))
	var idle: int = battle.add_unit_type({"hp": 100, "speed": 0.0, "range": 0.0, "radius": 0.1})
	battle.begin(9017)
	battle.add_squad(0, caster, START, Vector2.RIGHT)
	battle.add_squad(1, idle, AIM, Vector2.LEFT)
	battle.add_squad(1, idle, AIM + Vector2(0, 2), Vector2.LEFT)
	battle.add_squad(0, idle, AIM + Vector2(0.5, 0), Vector2.LEFT)
	battle.finish_setup()
	battle.set_auto_team(0, false)
	battle.set_auto_team(1, false)
	battle.queue_person_skill_at(0, AIM, -1)
	return battle
