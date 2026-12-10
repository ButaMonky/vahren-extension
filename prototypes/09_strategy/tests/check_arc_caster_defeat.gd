# 発射した放物線・落下弾が、術者の戦闘不能後も一度だけ着弾するか確かめる。
extends "res://tests/check_projectile_arc.gd"

const CAST := 0
const TARGET := 1
const ALLY := 2
const OTHER_ENEMY := 3
const FLIGHT_TICKS := 12


func _initialize() -> void:
	var supported := ClassDB.class_has_method("BattleNative", "supports_arc_drop")
	_check(supported, "放物線と落下弾に対応する戦闘ライブラリ")
	if supported:
		_exercise("放物線", false)
		_exercise("落下弾", true)
	print("術者が倒れた後の着弾　成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed > 0))


func _exercise(label: String, drop: bool) -> void:
	var battle := _battle(drop)
	battle.queue_person_skill_at(CAST, AIM, -1)
	_arc_step(battle)
	var started: int = battle.get_tick()
	var launched: PackedVector3Array = battle.get_arc_shots()
	_check(launched.size() == 1 and battle.get_hp()[CAST] > 0.0 and battle.get_area_impacts().is_empty(),
		"%s：術者が生存中に一発を発射する" % label)

	# 戦場のダメージを使用して術者だけを倒す。両陣営に生存者がいるので戦闘は続く。
	_disturb(battle, START, started + 1, Vector2.ZERO, 6000.0)
	_arc_step(battle)
	var health: PackedFloat32Array = battle.get_hp()
	var flight: PackedVector3Array = battle.get_arc_shots()
	_check(health[CAST] == 0.0 and health[TARGET] == 100.0 and health[ALLY] == 100.0
		and health[OTHER_ENEMY] == 100.0 and battle.get_winner() == -1,
		"%s：術者だけが倒れ、両陣営に生存者がいる" % label)
	_check(flight.size() == 1 and flight != launched and battle.get_area_impacts().is_empty(),
		"%s：戦闘不能になった刻みも発射済みの一発は飛行を続ける" % label)

	var payload: PackedByteArray = battle.capture_checkpoint()
	var resumed := _battle(drop)
	var restored: bool = not payload.is_empty() and resumed.restore_checkpoint(payload)
	_check(restored and resumed.get_tick() == battle.get_tick() and resumed.get_hp() == health
		and resumed.get_arc_shots() == flight, "%s：術者の戦闘不能と飛行中の弾を再開する" % label)
	if not restored:
		return

	var same := true
	var clear_before_impact := true
	var impacts_at: Array[int] = []
	var impact_health := PackedFloat32Array()
	var aimed := true
	# 命中の後もさらに刻みを進め、二重適用がないことを確かめる。
	for elapsed in range(2, FLIGHT_TICKS + 9):
		_arc_step(battle)
		_arc_step(resumed)
		var hits: PackedFloat32Array = battle.get_area_impacts()
		var hp: PackedFloat32Array = battle.get_hp()
		if elapsed < FLIGHT_TICKS:
			clear_before_impact = clear_before_impact and hits.is_empty() and hp == health
		if not hits.is_empty():
			impacts_at.append(battle.get_tick() - started)
			aimed = aimed and hits.size() == 4 and Vector2(hits[0], hits[1]).is_equal_approx(AIM)
			impact_health = hp
		same = same and resumed.get_tick() == battle.get_tick() and resumed.get_hp() == hp \
			and resumed.get_area_impacts() == hits and resumed.get_arc_shots() == battle.get_arc_shots()
	_check(clear_before_impact, "%s：地面へ到達するまで命中しない" % label)
	_check(impacts_at == [FLIGHT_TICKS] and aimed and battle.get_arc_shots().is_empty(),
		"%s：予定した地点と刻みに一度だけ着弾する" % label)
	_check(impact_health.size() == 4 and impact_health[CAST] == 0.0 \
		and impact_health[TARGET] < 100.0 and impact_health[ALLY] == 100.0 \
		and impact_health[OTHER_ENEMY] == 100.0 and battle.get_hp() == impact_health,
		"%s：範囲内の敵だけが傷つき、その後の刻みに再命中しない" % label)
	_check(same, "%s：途中保存からも飛行・着弾・各部隊の体力が一致する" % label)


func _battle(drop: bool) -> Object:
	var battle: Object = ClassDB.instantiate("BattleNative")
	var board := _ground()
	var bits := PackedInt32Array()
	bits.resize(SIZE.x * SIZE.y)
	battle.set_map(SIZE.x, SIZE.y, board.heights, board.walk, board.cost, bits)
	battle.set_rules({"tick_rate": 30, "damage_random": 0.0})
	var authored := Skill.area_burst("発射後の着弾")
	authored.merge({"reach": 8.0, "radius": 1.0, "windup": 0.4, "arc_height": 12.0, "arc_drop": drop}, true)
	var caster: int = battle.add_unit_type(Skill.apply(
		{"hp": 100, "atk": 20, "speed": 0.0, "radius": 0.1, "cooldown": 0.0}, authored))
	var idle: int = battle.add_unit_type({"hp": 100, "speed": 0.0, "range": 0.0, "radius": 0.1})
	battle.begin(9017)
	battle.add_squad(0, caster, START, Vector2.RIGHT)
	battle.add_squad(1, idle, AIM, Vector2.LEFT)
	battle.add_squad(0, idle, AIM + Vector2(0.5, 0.0), Vector2.LEFT)
	battle.add_squad(1, idle, AIM + Vector2(0.0, 2.0), Vector2.LEFT)
	battle.finish_setup()
	battle.set_auto_team(0, false)
	battle.set_auto_team(1, false)
	return battle
