# 同じ刻みに撃つ全弾と、保存再開・下見の一致を確かめる。
extends "res://tests/check_projectile_volley.gd"

const Skill := preload("res://scripts/combat_skill.gd")
const Preview := preload("res://scripts/strategy/projectile_volley_preview.gd")
const BURST := {"windup": 0.2, "shot_count": 4, "shot_interval": 0.0, "recovery": 0.4}


func _initialize() -> void:
	var skill := Skill.piercing_shot("一斉射の矢")
	skill.projectile_volley = BURST.merged({"fan_degrees": 60.0, "launch_step": -2.0})
	_check(Skill.valid(skill), "作品の技に発射間隔0秒を設定できる")
	var invalid := skill.duplicate(true)
	invalid.projectile_volley.shot_interval = -0.01
	_check(not Skill.valid(invalid), "負の発射間隔は拒否する")
	for kind: String in SKILLS:
		var battle := _setup(kind, BURST)
		var started := _wait_for_volley(battle)
		var quiet := started > 0
		for i in 5:
			battle.step()
			quiet = quiet and not _born(battle, kind)
		battle.step()
		_check(quiet and _born_count(battle, kind) == 4 and battle.get_projectile_volleys() ==
			PackedInt32Array([0, 1, started, -1, 0, started + 18]), "%sの全弾が溜め終了と同時に出て硬直へ入る" % kind)
	var malformed := _setup("piercing_shot", BURST.merged({"shot_interval": "0"}, true))
	_check(_wait_for_volley(malformed) == 0, "文字列を直接渡しても一斉射として扱わない")
	var fast := _setup("piercing_shot", BURST.merged({"shot_interval": 0.01}, true))
	_wait_for_volley(fast)
	for i in 6:
		fast.step()
	var first_only := _born_count(fast, "piercing_shot") == 1
	fast.step()
	_check(first_only and _born_count(fast, "piercing_shot") == 4, "0.01秒の間隔は戦闘の目盛りへ切り上げる")
	var battle := _setup("piercing_shot", skill.projectile_volley)
	_wait_for_volley(battle)
	for i in 5:
		battle.step()
	var before: PackedByteArray = battle.capture_checkpoint()
	battle.step()
	var shots: PackedFloat32Array = battle.get_piercing_shots()
	var ordered := shots.size() == 16
	if ordered:
		for i in 4:
			ordered = ordered and Vector2(shots[i * 4], shots[i * 4 + 1]).is_equal_approx(START)
			if i > 0:
				ordered = ordered and shots[i * 4 + 3] > shots[(i - 1) * 4 + 3]
	_check(ordered and battle.get_positions()[0].is_equal_approx(START - Vector2(2, 0)),
		"全弾が同じ発射点から角度順に出て、反動で射程外へ下がるのは最後の一回")
	var ahead := _setup("piercing_shot", skill.projectile_volley)
	var restored: bool = ahead.restore_checkpoint(before)
	ahead.step()
	_check(restored and ahead.get_piercing_shots() == shots and shots.size() == 16, "発射直前の保存から全弾が同じ順で出る")
	var after: PackedByteArray = battle.capture_checkpoint()
	var reopened := _setup("piercing_shot", skill.projectile_volley)
	restored = reopened.restore_checkpoint(after)
	for i in 8:
		battle.step()
		reopened.step()
	_check(restored and battle.get_piercing_shots().size() == 16 and battle.get_piercing_shots() ==
		reopened.get_piercing_shots() and battle.get_positions() == reopened.get_positions(), "発射後の保存では弾も反動も繰り返さない")
	var preview := Preview.new(skill, -1, false, 4)
	var frame := preview.sample(6)
	_check(preview.sample(5).shots.is_empty() and frame.shots.size() == 4 and
		frame.caster.is_equal_approx(preview.origin - Vector2(2, 0)) and preview.sample(6) == frame,
		"下見でも同時に出て巻き戻したコマが一致する")
	var interrupted := Preview.new(skill, 6, true, 0)
	var stopped := interrupted.sample(6)
	_check(stopped.shots.is_empty() and stopped.caster.is_equal_approx(interrupted.origin),
		"発射の刻みに標的を失う下見では全弾と反動が取り消される")
	print("飛び道具の一斉射 成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed > 0))


func _born_count(battle: Object, kind: String) -> int:
	match kind:
		"homing_shot": return battle.get_homing_shots().size()
		"piercing_shot": return battle.get_piercing_shots().size() / 4
		"ricochet_shot": return battle.get_ricochet_shots().size() / 4
		"chain_shot": return battle.get_chain_shots().size() / 6
	return 0
