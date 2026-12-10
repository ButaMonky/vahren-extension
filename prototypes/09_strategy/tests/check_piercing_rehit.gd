# 再命中は同じ相手への直前の接触点からの距離で決める。
extends "res://tests/check_piercing_shot.gd"

const Skill := preload("res://scripts/combat_skill.gd")
const ALL_HITS := [1, 1, 2, 1, 2, 1, 2, 1, 2, 2]


func _initialize() -> void:
	var authored := Skill.piercing_shot("行き渡る光")
	authored.rehit_distance = 0.5
	_check(Skill.valid(authored) and Skill.apply({}, authored).get("piercing_shot", {}).get("rehit_distance") == 0.5,
		"作品の再命中間隔を戦闘へ渡す")
	_check(not Skill.valid(authored.merged({"rehit_distance": 0.04}, true))
		and not Skill.valid(authored.merged({"rehit_distance": "0.50"}, true))
		and not Skill.valid(Skill.homing_shot("追尾").merged({"rehit_distance": 0.5}, true)),
		"貫通弾だけが距離の数値を指定できる")
	var supported := ClassDB.class_has_method("BattleNative", "supports_piercing_rehit")
	_check(supported, "戦闘ライブラリが貫通弾の再命中に対応する")
	if supported:
		_check_paths()
		_check_restart()
	print("貫通弾の再命中 成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed != 0))


func _check_paths() -> void:
	var fast := _repeat_shot(120.0, 32)
	_repeat_step(fast)
	_repeat_step(fast)
	_check(_hit_ids(fast.get_events()) == ALL_HITS,
		"一刻みの中でも距離順と同距離の番号順で再命中する")
	_check(fast.get_hp()[1] == 900.0 and fast.get_hp()[2] == 900.0,
		"両方の敵が体に触れた位置だけで5回ずつ命中する")
	var slow := _repeat_shot(15.0, 32)
	_repeat_step(slow)
	var hits := _collect(slow, 16)
	_check(hits == ALL_HITS and slow.get_hp() == fast.get_hp(),
		"同じ距離を別の速さで飛んでも命中順と回数が同じ")
	var capped := _repeat_shot(120.0, 7)
	_repeat_step(capped)
	_repeat_step(capped)
	_check(_hit_ids(capped.get_events()) == ALL_HITS.slice(0, 7) and capped.get_piercing_shots().is_empty(),
		"初回と再命中を合計して上限に達すると消える")
	var legacy := _repeat_shot(120.0, 32, 0.0)
	_repeat_step(legacy)
	_repeat_step(legacy)
	_check(_hit_ids(legacy.get_events()) == [1, 2] and legacy.capture_checkpoint().decode_u32(4) < 26,
		"設定しない場合は従来どおり一体一回の命中と旧保存")
	var weak := _repeat_shot(120.0, 32, 0.5, 10)
	_repeat_step(weak)
	_repeat_step(weak)
	_check(_hit_ids(weak.get_events()) == [1, 2, 2, 2, 2, 2] and weak.get_hp()[1] == 0.0,
		"同じ刻みに倒れた相手には再命中しない")


func _check_restart() -> void:
	var original := _repeat_shot(15.0, 32)
	_repeat_step(original)
	_check(_collect(original, 3) == [1], "最初の接触だけを終えた刻みで保存する")
	var saved: PackedByteArray = original.capture_checkpoint()
	var reopened := _repeat_shot(15.0, 32)
	_check(saved.size() > 8 and saved.decode_u32(4) == 26 and reopened.restore_checkpoint(saved)
		and reopened.get_piercing_shots() == original.get_piercing_shots(), "途中保存から再命中までの距離を復元する")
	_check(_collect(original, 12) == ALL_HITS.slice(1) and _collect(reopened, 12) == ALL_HITS.slice(1)
		and original.get_hp() == reopened.get_hp(), "開き直した後に最初の命中を重ねず、残りの命中順を再現")


func _collect(battle: Object, count: int) -> Array[int]:
	var hits: Array[int] = []
	for i in count:
		_repeat_step(battle)
		hits.append_array(_hit_ids(battle.get_events()))
	return hits


func _repeat_shot(speed: float, cap: int, gap := 0.5, first_hp := 1000) -> Object:
	var battle: Object = ClassDB.instantiate("BattleNative")
	var ground := _ground()
	battle.set_map(SIZE.x, SIZE.y, ground.heights, ground.walk, ground.cost, ground.heights)
	battle.set_rules({"tick_rate": 30, "damage_random": 0.0})
	var shot := {"speed": speed, "distance": 8, "max_hits": cap}
	if gap > 0.0:
		shot.rehit_distance = gap
	var caster: int = battle.add_unit_type({"hp": 100, "atk": 20, "range": 6, "radius": 0.1,
		"speed": 0.0, "cooldown": 0, "ranged": true, "piercing_shot": shot})
	var first: int = battle.add_unit_type({"hp": first_hp, "range": 0, "radius": 1.0, "speed": 0.0})
	var second: int = battle.add_unit_type({"hp": 1000, "range": 0, "radius": 1.0, "speed": 0.0})
	battle.begin(5507)
	battle.add_squad(0, caster, START, Vector2.RIGHT)
	battle.add_squad(1, first, Vector2(5.0, 5.5), Vector2.LEFT)
	battle.add_squad(1, second, Vector2(5.5, 5.5), Vector2.LEFT)
	battle.add_squad(1, second, Vector2(12.5, 9.5), Vector2.LEFT)
	battle.finish_setup()
	battle.set_unit_flags(1, true, true)
	battle.set_unit_flags(2, true, true)
	battle.set_auto_team(0, false)
	battle.set_auto_team(1, false)
	battle.queue_person_skill_at(0, AIM, -1)
	return battle


func _repeat_step(battle: Object) -> void:
	battle.step_author_lua(PackedByteArray(), Callable(), PackedByteArray([1]), _allow_once)


func _allow_once(_type: int, tick: int, _hp: float, _max_hp: float, _target_hp: Variant, _target_max: Variant) -> bool:
	return tick == 1
